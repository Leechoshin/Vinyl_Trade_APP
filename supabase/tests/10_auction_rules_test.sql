-- 경매 규칙 테스트. run_tests.sh 가 빈 DB 에 스텁 + 마이그레이션(1~3)을 적용한 뒤 실행합니다.
\set ON_ERROR_STOP on
set client_min_messages = warning;

create schema t;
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
  begin
    execute stmt;
  exception when others then
    if sqlerrm ilike '%' || pattern || '%' then
      raise notice 'PASS: % (%)', label, sqlerrm; return;
    end if;
    raise exception 'FAIL: % - 다른 오류: %', label, sqlerrm;
  end;
  raise exception 'FAIL: % - 오류가 나야 하는데 성공함', label;
end $$;
create function t.record(extra jsonb default '{}') returns jsonb language sql as $$
  select jsonb_build_object(
    'artist','Miles Davis','title','Kind of Blue','media_grade','EX+','sleeve_grade','VG+',
    'play_tested','full','surface_noise','light','has_skips',false,'warp','none','scuffs_felt',false,
    'photo_paths', '["s/1.jpg","s/2.jpg","s/3.jpg","s/4.jpg","s/5.jpg","s/6.jpg"]'::jsonb) || extra
$$;
-- 사람 이름 → id
create function t.u(name text) returns uuid language sql immutable as $$
  select (case name
    when 'S' then '11111111-1111-1111-1111-111111111111'
    when 'A' then 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
    when 'B' then 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'
    when 'C' then 'cccccccc-cccc-cccc-cccc-cccccccccccc'
    when 'D' then 'dddddddd-dddd-dddd-dddd-dddddddddddd'
    when 'X' then 'eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee' end)::uuid
$$;
create table t.ctx (k text primary key, v uuid);
grant usage on schema t to authenticated;
grant select on t.ctx to authenticated;

set client_min_messages = notice;

-- -------------------------------------------------------------
-- 준비: S 판매자, A·B·C 입찰자, D 미인증, X 운영자
-- -------------------------------------------------------------
insert into auth.users (id, raw_user_meta_data)
select t.u(n), jsonb_build_object('nickname', 'user' || n || '_nick') from unnest(array['S','A','B','C','D','X']) n;
update public.profiles set phone_verified = true, payment_method_registered = true
 where id in (t.u('S'), t.u('A'), t.u('B'), t.u('C'), t.u('X'));
update public.profiles set is_admin = true where id = t.u('X');
select t.ok((select count(*) from public.profiles) = 6, '가입하면 프로필이 자동으로 생긴다');

-- -------------------------------------------------------------
-- 경매 등록
-- -------------------------------------------------------------
select t.as_user(t.u('S'));
select t.fails($$select public.create_auction(t.record('{"media_grade":"M"}'), 10000, 3, 21)$$,
               'mint_only_if_sealed', 'M 등급은 미개봉일 때만');
select t.fails($$select public.create_auction(t.record('{"photo_paths":["a.jpg"]}'), 10000, 3, 21)$$,
               'min_six_photos', '사진은 6장 이상');
select t.fails($$select public.create_auction(t.record(), 10000, 4, 21)$$, '3, 5, 7일', '기간은 3/5/7일');
select t.fails($$select public.create_auction(t.record(), 10000, 3, 15)$$, '20시~23시', '종료 시각은 20~23시');
select t.fails($$select public.create_auction(t.record(), 500, 3, 21)$$, '1,000원 이상', '시작가 1,000원 이상');

insert into t.ctx values ('a1', public.create_auction(t.record(), 10000, 3, 21, 3000));
select t.ok((select extract(hour from ends_at at time zone 'Asia/Seoul') = 21
                and (ends_at at time zone 'Asia/Seoul')::date = (now() at time zone 'Asia/Seoul')::date + 3
               from public.auctions where id = (select v from t.ctx where k = 'a1')),
            '종료 시각은 3일 뒤 21시(한국 시간)');

-- -------------------------------------------------------------
-- 입찰 자격
-- -------------------------------------------------------------
select t.as_user(t.u('D'));
select t.fails($$select public.place_bid((select v from t.ctx where k='a1'), 10000)$$, '본인인증', '미인증 계정은 입찰 불가');
select t.as_user(t.u('S'));
select t.fails($$select public.place_bid((select v from t.ctx where k='a1'), 10000)$$, '내 경매', '판매자 본인 입찰 불가');
select t.as_user(t.u('A'));
select t.fails($$select public.place_bid((select v from t.ctx where k='a1'), 9500)$$, '10000원 이상', '시작가 미만 불가');
select t.fails($$select public.place_bid((select v from t.ctx where k='a1'), 400000)$$, '300000원까지', '신규 계정 30만원 한도');

-- -------------------------------------------------------------
-- 자동 입찰
-- -------------------------------------------------------------
-- A: 최대 20,000 → 현재가는 시작가 10,000
select public.place_bid((select v from t.ctx where k='a1'), 20000);
select t.ok((select current_price = 10000 and leading_bidder = t.u('A') from public.auctions where id = (select v from t.ctx where k='a1')),
            '첫 입찰은 시작가로, A가 1등');

-- B: 최대 15,000 → A가 대신 16,000으로 막음
select t.as_user(t.u('B'));
select public.place_bid((select v from t.ctx where k='a1'), 15000);
select t.ok((select current_price = 16000 and leading_bidder = t.u('A') from public.auctions where id = (select v from t.ctx where k='a1')),
            'B 15,000 → A 자동 입찰로 16,000, A 유지');

-- C: 최대 30,000 → A 최대 20,000을 넘김, 현재가 21,000
select t.as_user(t.u('C'));
select public.place_bid((select v from t.ctx where k='a1'), 30000);
select t.ok((select current_price = 21000 and leading_bidder = t.u('C') from public.auctions where id = (select v from t.ctx where k='a1')),
            'C 30,000 → 현재가 21,000, C가 1등');

select t.as_user(t.u('A'));
select t.fails($$select public.place_bid((select v from t.ctx where k='a1'), 21500)$$, '22000원 이상', '최소 입찰 단위(1,000원) 미만 불가');

-- C가 1등일 때 최대 금액만 올리면 현재가는 그대로
select t.as_user(t.u('C'));
select public.place_bid((select v from t.ctx where k='a1'), 32000);
select t.ok((select current_price = 21000 from public.auctions where id = (select v from t.ctx where k='a1')),
            '1등이 최대 금액을 올려도 현재가는 그대로');

-- -------------------------------------------------------------
-- 소프트 클로즈 + 동점
-- -------------------------------------------------------------
update public.auctions set ends_at = now() + interval '2 minutes' where id = (select v from t.ctx where k='a1');
select t.as_user(t.u('B'));
select public.place_bid((select v from t.ctx where k='a1'), 40000);
select t.ok((select current_price = 33000 and leading_bidder = t.u('B')
                and ends_at >= now() + interval '4 minutes 59 seconds'
               from public.auctions where id = (select v from t.ctx where k='a1')),
            '마감 2분 전 입찰 → 5분 연장, B 40,000이 C 32,000을 넘어 33,000');

select t.as_user(t.u('A'));
select public.place_bid((select v from t.ctx where k='a1'), 40000);
select t.ok((select current_price = 40000 and leading_bidder = t.u('B') from public.auctions where id = (select v from t.ctx where k='a1')),
            '같은 최대 금액이면 먼저 건 B가 이김, 현재가 40,000');

select t.ok((select count(*) = 1 from public.notifications where user_id = t.u('A') and kind = 'outbid'),
            '밀려난 사람에게 알림');

-- 입찰 후 음반 정보 잠금
select t.fails($$update public.records set title = '바뀐 제목' where id = (select record_id from public.auctions where id = (select v from t.ctx where k='a1'))$$,
               '설명 추가만', '입찰 후 음반 정보 변경 불가');
select t.as_user(t.u('S'));
select public.add_auction_note((select v from t.ctx where k='a1'), 'B면 끝부분 약한 잡음 있어요');
select t.ok((select additional_notes like '%약한 잡음%' from public.records r join public.auctions a on a.record_id = r.id
              where a.id = (select v from t.ctx where k='a1')), '설명 추가는 가능');
select t.fails($$select public.cancel_auction((select v from t.ctx where k='a1'))$$, '취소할 수 없습니다', '입찰 후 경매 취소 불가');

-- -------------------------------------------------------------
-- 마감 → 낙찰자 미결제 → 차순위 승계
-- -------------------------------------------------------------
update public.auctions set ends_at = now() - interval '1 second' where id = (select v from t.ctx where k='a1');
select public.run_scheduled_jobs();
select t.ok((select status = 'ended' from public.auctions where id = (select v from t.ctx where k='a1')), '마감되면 ended');
select t.ok((select user_id = t.u('B') and price = 40000 and rank = 1 from public.purchase_offers
              where auction_id = (select v from t.ctx where k='a1') and status = 'pending'), '1순위 B에게 40,000원 구매권');

-- B가 24시간 안에 결제 안 함
update public.purchase_offers set expires_at = now() - interval '1 second'
 where auction_id = (select v from t.ctx where k='a1') and rank = 1;
select public.run_scheduled_jobs();
select t.ok((select bid_banned_until > now() + interval '6 days' and trust_score = 90 from public.profiles where id = t.u('B')),
            '낙찰자 미결제 → 7일 입찰 금지, 신뢰점수 -10');
select t.ok((select user_id = t.u('A') and price = 40000 and rank = 2 from public.purchase_offers
              where auction_id = (select v from t.ctx where k='a1') and status = 'pending'),
            '2순위 A에게 A가 실제 부른 40,000원으로 승계');

-- A는 거절 (페널티 없음)
select t.as_user(t.u('A'));
select public.decline_offer((select id from public.purchase_offers where auction_id = (select v from t.ctx where k='a1') and rank = 2));
select t.ok((select count(*) = 0 from public.penalties where user_id = t.u('A')), '차순위 거절은 페널티 없음');
select t.ok((select user_id = t.u('C') and price = 32000 and rank = 3 from public.purchase_offers
              where auction_id = (select v from t.ctx where k='a1') and status = 'pending'),
            '3순위 C에게 C의 최고 입찰 32,000원으로 승계');

-- -------------------------------------------------------------
-- 결제 → 발송 → 배송 완료
-- -------------------------------------------------------------
select t.fails($$select public.confirm_payment((select id from public.purchase_offers where rank = 3 and auction_id = (select v from t.ctx where k='a1')), 'pay_1', 32000)$$,
               '결제 금액이 맞지 않습니다', '배송비 빠진 금액은 거부');
insert into t.ctx values ('o1', public.confirm_payment(
  (select id from public.purchase_offers where rank = 3 and auction_id = (select v from t.ctx where k='a1')), 'pay_1', 35000));
select t.ok((select status = 'sold' from public.auctions where id = (select v from t.ctx where k='a1')), '결제되면 sold');
select t.ok((select total = 35000 and ship_by > paid_at + interval '2 days' from public.orders where id = (select v from t.ctx where k='o1')),
            '주문 생성, 발송 기한은 3영업일 뒤');

select t.as_user(t.u('C'));
select t.fails($$select public.ship_order((select v from t.ctx where k='o1'), 'CJ', '123')$$, '발송 처리할 수 있는', '구매자는 발송 처리 불가');
select t.as_user(t.u('S'));
select public.ship_order((select v from t.ctx where k='o1'), 'CJ대한통운', '1234567890');
select public.mark_delivered((select v from t.ctx where k='o1'));

-- -------------------------------------------------------------
-- 환불: 요청 → 부분 환불 제안 → 구매자 거절 → 운영자 부분 환불 결정
-- -------------------------------------------------------------
select t.as_user(t.u('C'));
select t.fails($$select public.request_refund((select v from t.ctx where k='o1'), 'condition_mismatch', '튐 있음', '{}')$$,
               '사진 증빙', '증빙 없으면 환불 요청 불가');
insert into t.ctx values ('r1', public.request_refund((select v from t.ctx where k='o1'), 'condition_mismatch',
                                                      'A면 3번 트랙에서 튀어요', array['c/evidence1.jpg']));
select t.as_user(t.u('S'));
select public.respond_refund((select v from t.ctx where k='r1'), 'partial', 5000);
select t.as_user(t.u('C'));
select public.answer_partial_refund((select v from t.ctx where k='r1'), false);
select t.ok((select status = 'in_mediation' from public.refund_requests where id = (select v from t.ctx where k='r1')),
            '부분 환불 거절 → 운영자 중재');
select t.as_user(t.u('S'));
select t.fails($$select public.admin_decide_refund((select v from t.ctx where k='r1'), 'partial', '판매자 결정', 5000)$$,
               '운영자만', '운영자가 아니면 결정 불가');
select t.as_user(t.u('X'));
select public.admin_decide_refund((select v from t.ctx where k='r1'), 'partial', '튐 확인, 5,000원 부분 환불', 5000);
select t.ok((select status = 'confirmed' and settled_amount = 28650 from public.orders where id = (select v from t.ctx where k='o1')),
            '부분 환불 후 정산: (32,000-5,000)×95% + 배송비 3,000 = 28,650');
select t.ok((select amount = 5000 from public.payment_refunds where order_id = (select v from t.ctx where k='o1')),
            'PG 환불 대기열에 5,000원');

-- -------------------------------------------------------------
-- 입찰 없는 경매는 유찰, 미발송은 자동 취소 + 판매자 페널티
-- -------------------------------------------------------------
select t.as_user(t.u('S'));
insert into t.ctx values ('a2', public.create_auction(t.record('{"title":"Blue Train"}'), 20000, 5, 22));
update public.auctions set ends_at = now() - interval '1 second' where id = (select v from t.ctx where k='a2');
select public.run_scheduled_jobs();
select t.ok((select status = 'unsold' from public.auctions where id = (select v from t.ctx where k='a2')), '입찰 없으면 유찰');

insert into t.ctx values ('a3', public.create_auction(t.record('{"title":"Giant Steps"}'), 10000, 7, 20));
select t.as_user(t.u('C'));
select public.place_bid((select v from t.ctx where k='a3'), 10000);
update public.auctions set ends_at = now() - interval '1 second' where id = (select v from t.ctx where k='a3');
select public.run_scheduled_jobs();
insert into t.ctx values ('o3', public.confirm_payment(
  (select id from public.purchase_offers where auction_id = (select v from t.ctx where k='a3')), 'pay_3', 10000));
update public.orders set ship_by = now() - interval '1 second' where id = (select v from t.ctx where k='o3');
select public.run_scheduled_jobs();
select t.ok((select status = 'cancelled' from public.orders where id = (select v from t.ctx where k='o3')), '3영업일 미발송 → 자동 취소');
select t.ok((select count(*) = 1 from public.penalties where user_id = t.u('S') and kind = 'seller_no_ship'), '판매자 페널티');
select t.ok((select amount = 10000 from public.payment_refunds where order_id = (select v from t.ctx where k='o3')), '구매자 전액 환불 대기열');

-- 입찰 금지 중인 B는 입찰 불가
select t.as_user(t.u('S'));
insert into t.ctx values ('a4', public.create_auction(t.record('{"title":"Somethin Else"}'), 10000, 3, 23));
select t.as_user(t.u('B'));
select t.fails($$select public.place_bid((select v from t.ctx where k='a4'), 10000)$$, '입찰할 수 없습니다', '입찰 금지 기간에는 입찰 불가');

-- 페널티 3회 → 정지
select public.apply_penalty(t.u('B'), 'winner_no_pay');
select public.apply_penalty(t.u('B'), 'winner_no_pay');
select t.ok((select suspended from public.profiles where id = t.u('B')), '90일 안에 파기 3회 → 정지');

-- -------------------------------------------------------------
-- 권한(RLS): 앱 사용자로 접속했을 때
-- -------------------------------------------------------------
select t.as_user(t.u('A'));
set role authenticated;
select t.ok((select count(*) = 0 from public.proxy_bids where bidder_id <> t.u('A')), '남의 자동 입찰 최대 금액은 안 보임');
select t.ok((select count(*) > 0 from public.bid_history where bidder_masked like 'use***'), '입찰 기록은 닉네임을 가려서 공개');
select t.fails($$select phone_hash from public.profiles$$, 'permission denied', '전화번호 해시는 조회 불가');
select t.fails($$insert into public.bids (auction_id, bidder_id, amount) values ((select v from t.ctx where k='a4'), t.u('A'), 999999)$$,
               'permission denied', '입찰 테이블에 직접 쓰기 불가');
select t.fails($$update public.auctions set current_price = 1$$, 'permission denied', '경매 직접 수정 불가');
select t.fails($$select public.confirm_payment(gen_random_uuid(), 'x', 1)$$, 'permission denied', '앱에서 결제 확인 함수 호출 불가');
select t.ok((select count(*) = 0 from public.orders), 'A는 남의 주문을 볼 수 없음');
reset role;

select t.as_user(t.u('C'));
set role authenticated;
select t.ok((select count(*) = 2 from public.orders), 'C는 자기 주문 2건을 봄');
reset role;

\echo '모든 테스트 통과'
