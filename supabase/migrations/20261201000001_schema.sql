-- =============================================================
-- 1. 기본 구조: 등급, 회원, 음반, 경매, 입찰, 구매권, 주문, 환불, 페널티
-- 설계서 v1 기준. 금액 단위는 모두 원(KRW, 정수).
-- =============================================================

-- 판과 자켓에 쓰는 8단계 등급. 선언 순서가 곧 높은 등급 → 낮은 등급 순서입니다.
create type public.grade as enum ('M', 'NM', 'EX+', 'EX', 'VG+', 'VG', 'G', 'P');

create type public.play_test     as enum ('full', 'partial', 'none');       -- 전곡 / 일부 / 재생 안 함
create type public.noise_level   as enum ('none', 'light', 'noticeable');   -- 없음 / 약간 / 뚜렷함
create type public.warp_level    as enum ('none', 'slight', 'affects_play');-- 없음 / 약간 / 재생에 영향

create type public.auction_status as enum (
  'active',     -- 진행 중
  'ended',      -- 종료, 구매권 제안 중
  'sold',       -- 결제 완료
  'unsold',     -- 유찰(입찰 없음 또는 3순위까지 실패)
  'cancelled'   -- 판매자가 입찰 전에 취소
);

create type public.offer_status as enum (
  'pending',    -- 결제 대기
  'paid',       -- 결제 완료
  'declined',   -- 본인이 거절
  'expired',    -- 기한 초과
  'cancelled'   -- 판매자가 승계를 멈춤
);

create type public.order_status as enum (
  'paid', 'shipped', 'delivered', 'confirmed',
  'refund_requested', 'refunded', 'cancelled'
);

create type public.refund_reason as enum (
  'condition_mismatch', -- 상태 불일치 (2단계 이상, 미기재 결함)
  'wrong_item',         -- 상품 다름
  'grade_one_step',     -- 등급 1단계 차이
  'shipping_damage',    -- 배송 중 파손
  'changed_mind'        -- 단순 불만족
);

create type public.refund_status as enum (
  'requested',         -- 판매자 응답 대기 (48시간)
  'partial_proposed',  -- 판매자가 부분 환불 제안, 구매자 응답 대기
  'return_shipping',   -- 반품 진행 중
  'in_mediation',      -- 운영자 중재
  'refunded',          -- 전액 환불 완료
  'partial_refunded',  -- 부분 환불 완료
  'closed_no_refund'   -- 환불 없이 종료
);

create type public.penalty_kind as enum ('winner_no_pay', 'seller_no_ship', 'abusive_refund');

-- -------------------------------------------------------------
-- 회원
-- -------------------------------------------------------------
create table public.profiles (
  id                        uuid primary key references auth.users (id) on delete cascade,
  nickname                  text not null unique check (char_length(nickname) between 2 and 20),
  phone_verified            boolean not null default false,  -- 휴대폰 본인인증 (포트원 연동 후 서버가 기록)
  phone_hash                text,                            -- 같은 번호 계정끼리 입찰 막기용
  payment_method_registered boolean not null default false,
  trust_score               int not null default 100,
  completed_deals           int not null default 0,
  bid_banned_until          timestamptz,
  suspended                 boolean not null default false,  -- 3회 파기 등으로 정지 (운영자 검토)
  is_admin                  boolean not null default false,
  created_at                timestamptz not null default now()
);

-- 가입하면 프로필 자동 생성 (닉네임은 가입 시 metadata.nickname)
create function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, nickname)
  values (new.id, coalesce(new.raw_user_meta_data ->> 'nickname', 'user_' || left(new.id::text, 8)));
  return new;
end $$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

create table public.device_tokens (
  user_id    uuid not null references public.profiles (id) on delete cascade,
  token      text not null,
  updated_at timestamptz not null default now(),
  primary key (user_id, token)
);

-- -------------------------------------------------------------
-- 음반 (판매 등록 정보)
-- -------------------------------------------------------------
create table public.records (
  id               uuid primary key default gen_random_uuid(),
  seller_id        uuid not null references public.profiles (id),
  -- 음반 정보
  artist           text not null,
  title            text not null,
  label            text,
  catalog_no       text,
  country          text,
  release_year     int check (release_year between 1900 and 2100),
  pressing_note    text,                       -- 초판/재판 등
  -- 등급
  media_grade      public.grade not null,      -- 판
  sleeve_grade     public.grade not null,      -- 자켓
  sealed           boolean not null default false,
  -- 재생 상태 체크리스트
  play_tested      public.play_test not null,
  surface_noise    public.noise_level not null,
  has_skips        boolean not null,
  skip_detail      text,                       -- 예: "B면 2번 트랙"
  warp             public.warp_level not null,
  scuffs_felt      boolean not null,           -- 손톱에 걸리는 흠집
  center_label_note text,
  playback_gear    text,
  -- 자켓·구성품 체크리스트: {"ringwear":true,"seam_split":false,"inner_sleeve":true,"obi":false,...}
  sleeve_checklist jsonb not null default '{}'::jsonb,
  description      text,
  additional_notes text,                       -- 입찰 후에는 이것만 추가 가능
  photo_paths      text[] not null,            -- Storage 경로, 최소 6장
  video_path       text,                       -- 30초 재생 영상 (선택)
  created_at       timestamptz not null default now(),

  constraint mint_only_if_sealed check (
    (media_grade <> 'M' and sleeve_grade <> 'M') or sealed
  ),
  constraint skip_detail_required check (not has_skips or skip_detail is not null),
  constraint min_six_photos check (cardinality(photo_paths) >= 6)
);

-- -------------------------------------------------------------
-- 경매
-- -------------------------------------------------------------
create table public.auctions (
  id               uuid primary key default gen_random_uuid(),
  record_id        uuid not null unique references public.records (id),
  seller_id        uuid not null references public.profiles (id),
  start_price      int  not null check (start_price >= 1000),
  current_price    int  not null,
  leading_bidder   uuid references public.profiles (id),
  bid_count        int  not null default 0,
  shipping_fee     int  not null default 0 check (shipping_fee >= 0),
  starts_at        timestamptz not null default now(),
  original_ends_at timestamptz not null,
  ends_at          timestamptz not null,       -- 자동 연장되면 늘어남
  status           public.auction_status not null default 'active',
  created_at       timestamptz not null default now()
);
create index auctions_active_ends_idx on public.auctions (ends_at) where status = 'active';

create table public.bids (
  id         bigint generated always as identity primary key,
  auction_id uuid not null references public.auctions (id),
  bidder_id  uuid not null references public.profiles (id),
  amount     int  not null,
  is_auto    boolean not null default false,   -- 자동 입찰이 대신 올린 입찰
  created_at timestamptz not null default now()
);
create index bids_auction_idx on public.bids (auction_id, amount desc, id);

-- 자동 입찰 최대 금액 (본인만 볼 수 있음)
create table public.proxy_bids (
  auction_id uuid not null references public.auctions (id),
  bidder_id  uuid not null references public.profiles (id),
  max_amount int  not null,
  updated_at timestamptz not null default clock_timestamp(),
  primary key (auction_id, bidder_id)
);

-- -------------------------------------------------------------
-- 구매권 (낙찰자 = 1순위, 이후 차순위 승계)
-- -------------------------------------------------------------
create table public.purchase_offers (
  id           uuid primary key default gen_random_uuid(),
  auction_id   uuid not null references public.auctions (id),
  user_id      uuid not null references public.profiles (id),
  rank         int  not null check (rank between 1 and 3),
  price        int  not null,
  status       public.offer_status not null default 'pending',
  offered_at   timestamptz not null default now(),
  expires_at   timestamptz not null,
  responded_at timestamptz,
  unique (auction_id, rank),
  unique (auction_id, user_id)
);
create unique index one_pending_offer_per_auction
  on public.purchase_offers (auction_id) where status = 'pending';

-- -------------------------------------------------------------
-- 주문 (결제 이후)
-- -------------------------------------------------------------
create table public.orders (
  id               uuid primary key default gen_random_uuid(),
  auction_id       uuid not null unique references public.auctions (id),
  offer_id         uuid not null unique references public.purchase_offers (id),
  buyer_id         uuid not null references public.profiles (id),
  seller_id        uuid not null references public.profiles (id),
  item_price       int  not null,
  shipping_fee     int  not null,
  total            int  generated always as (item_price + shipping_fee) stored,
  fee_rate         numeric(4,3) not null default 0.050,   -- 판매 수수료 5% (결정 필요)
  payment_id       text not null unique,                  -- PG 결제 ID
  status           public.order_status not null default 'paid',
  paid_at          timestamptz not null default now(),
  ship_by          timestamptz not null,
  tracking_carrier text,
  tracking_no      text,
  shipped_at       timestamptz,
  delivered_at     timestamptz,
  confirm_by       timestamptz,                           -- 배송 완료 + 72시간
  confirmed_at     timestamptz,
  settled_amount   int,                                   -- 판매자에게 정산할 금액
  settled_at       timestamptz
);

-- 앱 안 채팅 (분쟁 시 증거)
create table public.messages (
  id         bigint generated always as identity primary key,
  order_id   uuid not null references public.orders (id),
  sender_id  uuid not null references public.profiles (id),
  body       text not null check (char_length(body) between 1 and 2000),
  created_at timestamptz not null default now()
);

-- -------------------------------------------------------------
-- 환불·분쟁
-- -------------------------------------------------------------
create table public.refund_requests (
  id                 uuid primary key default gen_random_uuid(),
  order_id           uuid not null unique references public.orders (id),
  buyer_id           uuid not null references public.profiles (id),
  seller_id          uuid not null references public.profiles (id),
  reason             public.refund_reason not null,
  detail             text not null,
  evidence_paths     text[] not null check (cardinality(evidence_paths) >= 1),
  status             public.refund_status not null default 'requested',
  seller_response_by timestamptz not null,
  partial_amount     int,
  return_tracking_no text,
  return_shipped_at  timestamptz,
  admin_note         text,
  created_at         timestamptz not null default now(),
  resolved_at        timestamptz
);

-- PG 환불 작업 대기열 (Edge Function이 꺼내서 실제 환불 API 호출)
create table public.payment_refunds (
  id          bigint generated always as identity primary key,
  order_id    uuid not null references public.orders (id),
  payment_id  text not null,
  amount      int  not null check (amount > 0),
  reason      text not null,
  status      text not null default 'pending' check (status in ('pending', 'done', 'failed')),
  last_error  text,
  created_at  timestamptz not null default now(),
  done_at     timestamptz
);

-- -------------------------------------------------------------
-- 페널티, 알림
-- -------------------------------------------------------------
create table public.penalties (
  id           bigint generated always as identity primary key,
  user_id      uuid not null references public.profiles (id),
  kind         public.penalty_kind not null,
  auction_id   uuid references public.auctions (id),
  order_id     uuid references public.orders (id),
  action       text not null,
  banned_until timestamptz,
  created_at   timestamptz not null default now()
);

create table public.notifications (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references public.profiles (id),
  kind       text not null,
  title      text not null,
  body       text not null,
  data       jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  read_at    timestamptz
);
create index notifications_user_idx on public.notifications (user_id, created_at desc);
