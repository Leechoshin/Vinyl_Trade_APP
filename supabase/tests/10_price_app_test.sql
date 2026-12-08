-- 시세 조회 앱 DB 테스트. run_tests.sh 가 스텁 + 마이그레이션 적용 후 실행.
\set ON_ERROR_STOP on
set client_min_messages = warning;
create schema t;
grant usage on schema t to anon, authenticated;
create function t.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), false)
$$;
create function t.ok(cond boolean, label text) returns void language plpgsql as $$
begin
  if cond is not true then raise exception 'FAIL: %', label; end if;
  raise notice 'PASS: %', label;
end $$;
create function t.fails(stmt text, pattern text, label text) returns void language plpgsql as $$
begin
  begin execute stmt;
  exception when others then
    if sqlerrm ilike '%' || pattern || '%' then raise notice 'PASS: % (%)', label, sqlerrm; return; end if;
    raise exception 'FAIL: % - 다른 오류: %', label, sqlerrm;
  end;
  raise exception 'FAIL: % - 오류가 나야 하는데 성공함', label;
end $$;
create function t.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid
$$;
set client_min_messages = notice;

insert into auth.users (id) select t.u(n) from generate_series(1, 8) n;

-- 관리자 권한으로 테스트 데이터: 음반 1000, NM 5건 (하나는 터무니없이 비쌈), VG+ 2건
insert into public.price_reports (release_id, user_id, price_krw, grade, source, traded_on) values
  (1000, t.u(1), 50000, 'NM', 'bunjang', current_date - 3),
  (1000, t.u(2), 55000, 'NM', 'daangn',  current_date - 10),
  (1000, t.u(3), 60000, 'NM', 'offline', current_date - 20),
  (1000, t.u(4), 52000, 'NM', 'joongna', current_date - 30),
  (1000, t.u(5), 900000, 'NM', 'other',  current_date - 1),   -- 이상치
  (1000, t.u(6), 30000, 'VG+', 'bunjang', current_date - 5),
  (1000, t.u(7), 32000, 'VG+', 'bunjang', current_date - 6),
  (1000, t.u(8), 40000, 'NM', 'bunjang', current_date - 200); -- 90일 지난 기록

-- -------------------------------------------------------------
-- 시세 요약
-- -------------------------------------------------------------
select t.as_user(null);
set role anon;
select t.ok((select median_krw = 53500 and report_count = 4 from public.price_summary(1000) where grade = 'NM'),
            'NM 중간값: 이상치(90만 원)와 90일 지난 기록을 빼고 53,500원 (4건)');
select t.ok((select median_krw is null and report_count = 2 from public.price_summary(1000) where grade = 'VG+'),
            '3건 미만이면 중간값을 숨김');
select t.ok((select count(*) = 0 from public.price_summary(9999)), '기록 없는 음반은 빈 결과');
select t.ok((select count(*) = 8 from public.recent_reports(1000)), '최근 거래가 목록은 로그인 없이 볼 수 있음');
select t.ok((select count(*) = 5 from public.link_sites), '판매처 5곳 공개 (네이버쇼핑은 숨김)');
select t.fails($$select * from public.price_reports$$, 'permission denied', '로그인 안 하면 거래가 원본 조회 불가');
select t.fails($$select * from public.discogs_cache$$, 'permission denied', 'Discogs 캐시는 앱에서 접근 불가');
reset role;

-- -------------------------------------------------------------
-- 거래가 남기기
-- -------------------------------------------------------------
select t.as_user(t.u(1));
set role authenticated;
select t.ok((select count(*) = 1 from public.price_reports), '로그인하면 내 거래가만 보임');
insert into public.price_reports (release_id, price_krw, grade, source) values (2000, 45000, 'EX+', 'bunjang');
select t.fails($$insert into public.price_reports (release_id, price_krw, grade, source) values (2000, 46000, 'EX', 'bunjang')$$,
               '하루에 한 번', '같은 음반은 하루에 한 번만');
select t.fails($$insert into public.price_reports (release_id, user_id, price_krw, grade, source) values (3000, t.u(2), 45000, 'EX', 'bunjang')$$,
               'row-level security', '다른 사람 이름으로는 못 남김');
select t.fails($$insert into public.price_reports (release_id, price_krw, grade, source) values (3000, 500, 'EX', 'bunjang')$$,
               'price_krw', '1,000원 미만 금액은 거부');
select t.fails($$insert into public.price_reports (release_id, price_krw, grade, source) values (3000, 5000, 'EX+', 'nowhere')$$,
               'source', '정해진 구매처만 선택 가능');
select t.fails($$insert into public.price_reports (release_id, price_krw, grade, source, traded_on) values (3000, 5000, 'EX', 'bunjang', current_date + 10)$$,
               'traded_on_not_future', '미래 날짜는 거부');
select t.ok((select is_mine from public.recent_reports(2000) limit 1), '내가 남긴 기록은 내 것으로 표시');
reset role;

-- -------------------------------------------------------------
-- 신고 3건이면 숨김
-- -------------------------------------------------------------
do $$
declare rid bigint := (select id from public.price_reports where price_krw = 900000);
begin
  for i in 2..4 loop
    perform t.as_user(t.u(i));
    set local role authenticated;
    insert into public.price_report_flags (report_id, reason) values (rid, '말도 안 되는 가격');
    reset role;
  end loop;
end $$;
select t.ok((select hidden from public.price_reports where price_krw = 900000), '신고 3건이면 자동으로 숨김');
select t.ok((select count(*) = 7 from public.recent_reports(1000)), '숨긴 기록은 목록에서 빠짐');

select t.as_user(t.u(5));
set role authenticated;
select t.fails($$insert into public.price_report_flags (report_id, user_id) values (1, t.u(6))$$,
               'row-level security', '다른 사람 이름으로 신고 불가');
reset role;

-- -------------------------------------------------------------
-- 캐시는 6시간을 넘길 수 없음, 환율
-- -------------------------------------------------------------
select t.fails($$insert into public.discogs_cache (key, body, expires_at) values ('x', '{}', now() + interval '7 hours')$$,
               'max_six_hours', 'Discogs 데이터는 6시간보다 오래 보관 불가');
insert into public.fx_rates values ('USD', current_date - 1, 1380.5, 'test'), ('USD', current_date, 1391.2, 'test');
set role anon;
select t.ok((select krw_per_unit = 1391.2 from public.latest_fx('usd')), '가장 최근 환율을 돌려줌');
reset role;

\echo '모든 테스트 통과'
