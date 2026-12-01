-- =============================================================
-- LP 시세 조회 앱 DB (설계서 v2)
-- 표: link_sites(판매처), price_reports(사용자 거래가), price_report_flags(신고),
--     discogs_cache(Discogs 응답 캐시), fx_rates(환율)
-- =============================================================

-- 판과 자켓에 쓰는 8단계 등급 (높은 등급 → 낮은 등급)
create type public.grade as enum ('M', 'NM', 'EX+', 'EX', 'VG+', 'VG', 'G', 'P');

-- -------------------------------------------------------------
-- 판매처 링크 목록. 운영자가 대시보드에서 고치면 앱에 바로 반영됩니다.
-- url_template 안의 {q} = 검색어(아티스트 + 앨범명 + LP), {release_id} = Discogs 발매반 ID
-- -------------------------------------------------------------
create table public.link_sites (
  id           text primary key,
  name         text not null,
  url_template text not null check (url_template like 'https://%'),
  sort_order   int  not null default 100,
  enabled      boolean not null default true
);

-- 주소 모양은 출시 전에 하나씩 눌러 확인할 것 (설계서 3장)
insert into public.link_sites (id, name, url_template, sort_order) values
  ('discogs',  'Discogs',      'https://www.discogs.com/sell/release/{release_id}', 10),
  ('ebay',     'eBay',         'https://www.ebay.com/sch/i.html?_nkw={q}', 20),
  ('bunjang',  '번개장터',      'https://m.bunjang.co.kr/search/products?q={q}', 30),
  ('daangn',   '당근',          'https://www.daangn.com/kr/buy-sell/?search={q}', 40),
  ('joongna',  '중고나라',      'https://web.joongna.com/search/{q}', 50),
  ('naver',    '네이버쇼핑',    'https://search.shopping.naver.com/search/all?query={q}', 60);

-- -------------------------------------------------------------
-- 사용자 거래가
-- -------------------------------------------------------------
create table public.price_reports (
  id          bigint generated always as identity primary key,
  release_id  bigint not null,                    -- Discogs 발매반 ID
  user_id     uuid   not null default auth.uid() references auth.users (id) on delete cascade,
  price_krw   int    not null check (price_krw between 1000 and 50000000),
  grade       public.grade not null,              -- 판 등급
  traded_on   date   not null default current_date,
  source      text   not null check (source in ('bunjang','daangn','joongna','offline','discogs','ebay','other')),
  hidden      boolean not null default false,     -- 신고 3건 이상이면 숨김 (운영자 확인 전까지)
  created_at  timestamptz not null default now(),
  constraint traded_on_not_future check (traded_on <= current_date + 1),
  constraint traded_on_recent check (traded_on >= date '2000-01-01')
);
create index price_reports_release_idx on public.price_reports (release_id, grade, traded_on desc) where not hidden;

-- 같은 음반에는 한 사람이 24시간에 한 번만
create function public.limit_price_reports() returns trigger
language plpgsql as $$
begin
  if exists (select 1 from public.price_reports
              where release_id = new.release_id and user_id = new.user_id
                and created_at > now() - interval '24 hours') then
    raise exception '같은 음반의 거래가는 하루에 한 번만 남길 수 있어요';
  end if;
  return new;
end $$;
create trigger price_reports_limit before insert on public.price_reports
  for each row execute function public.limit_price_reports();

-- 신고
create table public.price_report_flags (
  report_id  bigint not null references public.price_reports (id) on delete cascade,
  user_id    uuid   not null default auth.uid() references auth.users (id) on delete cascade,
  reason     text,
  created_at timestamptz not null default now(),
  primary key (report_id, user_id)
);

create function public.hide_flagged_report() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if (select count(*) from public.price_report_flags where report_id = new.report_id) >= 3 then
    update public.price_reports set hidden = true where id = new.report_id;
  end if;
  return new;
end $$;
create trigger price_report_flags_hide after insert on public.price_report_flags
  for each row execute function public.hide_flagged_report();

-- -------------------------------------------------------------
-- 시세 요약: 최근 90일, 등급별 중간값과 건수.
-- 중간값의 1/3 미만, 3배 초과 값은 빼고 다시 계산. 3건 미만이면 median 은 null.
-- -------------------------------------------------------------
create function public.price_summary(p_release_id bigint)
returns table (grade public.grade, median_krw int, report_count int, latest_traded_on date)
language sql stable security definer set search_path = public as $$
  with recent as (
    select r.grade, r.price_krw, r.traded_on
      from public.price_reports r
     where r.release_id = p_release_id and not r.hidden
       and r.traded_on >= current_date - 90
  ),
  raw_median as (
    select recent.grade, percentile_cont(0.5) within group (order by price_krw) as m
      from recent group by recent.grade
  ),
  cleaned as (
    select r.* from recent r join raw_median rm using (grade)
     where r.price_krw between rm.m / 3 and rm.m * 3
  )
  select c.grade,
         case when count(*) >= 3
              then round(percentile_cont(0.5) within group (order by c.price_krw))::int end,
         count(*)::int,
         max(c.traded_on)
    from cleaned c
   group by c.grade
   order by c.grade
$$;

-- 최근 거래가 목록 (누가 남겼는지는 숨김). 신고 버튼용 id 포함.
create function public.recent_reports(p_release_id bigint)
returns table (id bigint, grade public.grade, price_krw int, traded_on date, source text, is_mine boolean)
language sql stable security definer set search_path = public as $$
  select r.id, r.grade, r.price_krw, r.traded_on, r.source, r.user_id = auth.uid()
    from public.price_reports r
   where r.release_id = p_release_id and not r.hidden
   order by r.traded_on desc, r.id desc
   limit 30
$$;

-- -------------------------------------------------------------
-- Discogs 응답 캐시 (서버 함수만 사용). 약관상 6시간보다 오래된 데이터는 보여주지 않음.
-- -------------------------------------------------------------
create table public.discogs_cache (
  key        text primary key,          -- 예: 'release:249504', 'prices:249504', 'search:miles davis:1'
  body       jsonb not null,
  fetched_at timestamptz not null default now(),
  expires_at timestamptz not null,
  constraint max_six_hours check (expires_at <= fetched_at + interval '6 hours')
);

-- 환율 (원/1단위 외화). 하루 한 번 update-fx 함수가 채움.
create table public.fx_rates (
  currency   text not null,
  rate_date  date not null,
  krw_per_unit numeric(12,4) not null check (krw_per_unit > 0),
  source     text not null,
  primary key (currency, rate_date)
);

create function public.latest_fx(p_currency text)
returns table (krw_per_unit numeric, rate_date date)
language sql stable as $$
  select krw_per_unit, rate_date from public.fx_rates
   where currency = upper(p_currency) order by rate_date desc limit 1
$$;

-- 오래된 캐시 지우기 (서버 함수가 가끔 호출)
create function public.purge_discogs_cache() returns int
language sql as $$
  with d as (delete from public.discogs_cache where expires_at < now() returning 1)
  select count(*)::int from d
$$;

-- =============================================================
-- 권한 (RLS)
-- =============================================================
alter table public.link_sites         enable row level security;
alter table public.price_reports      enable row level security;
alter table public.price_report_flags enable row level security;
alter table public.discogs_cache      enable row level security;
alter table public.fx_rates           enable row level security;

revoke all on public.link_sites, public.price_reports, public.price_report_flags,
              public.discogs_cache, public.fx_rates from anon, authenticated;

-- 판매처 목록: 누구나 읽기 (켜진 것만)
grant select on public.link_sites to anon, authenticated;
create policy link_sites_read on public.link_sites for select using (enabled);

-- 거래가: 개별 기록은 본인 것만 보이고, 남들 것은 price_summary 로 요약만 공개
grant select, insert, delete on public.price_reports to authenticated;
grant usage on sequence public.price_reports_id_seq to authenticated;
create policy price_reports_own_read   on public.price_reports for select using (user_id = auth.uid());
create policy price_reports_own_insert on public.price_reports for insert with check (user_id = auth.uid());
create policy price_reports_own_delete on public.price_reports for delete using (user_id = auth.uid());

-- 신고: 로그인한 사람, 본인 신고만
grant insert on public.price_report_flags to authenticated;
create policy flags_insert on public.price_report_flags for insert with check (user_id = auth.uid());

-- 환율: 누구나 읽기
grant select on public.fx_rates to anon, authenticated;
create policy fx_read on public.fx_rates for select using (true);

-- discogs_cache: 정책 없음 = 앱에서 접근 불가 (서버 함수는 service_role 로 접근)

revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on function public.price_summary(bigint), public.recent_reports(bigint), public.latest_fx(text) to anon, authenticated;
