-- =============================================================
-- 3. 권한(RLS). 앱(authenticated)은 읽기만 하고, 쓰기는 RPC 함수로만 합니다.
-- =============================================================

alter table public.profiles        enable row level security;
alter table public.device_tokens   enable row level security;
alter table public.records         enable row level security;
alter table public.auctions        enable row level security;
alter table public.bids            enable row level security;
alter table public.proxy_bids      enable row level security;
alter table public.purchase_offers enable row level security;
alter table public.orders          enable row level security;
alter table public.messages        enable row level security;
alter table public.refund_requests enable row level security;
alter table public.payment_refunds enable row level security;
alter table public.penalties       enable row level security;
alter table public.notifications   enable row level security;

-- 앱에서 직접 쓰기 금지 (함수는 security definer 라서 영향 없음)
revoke insert, update, delete on all tables in schema public from anon, authenticated;

-- 프로필: 공개 컬럼만 누구나 조회
revoke select on public.profiles from anon, authenticated;
grant select (id, nickname, trust_score, completed_deals, created_at) on public.profiles to anon, authenticated;
create policy profiles_read on public.profiles for select using (true);
-- 본인 정보 전체는 함수로
create function public.my_profile() returns public.profiles
language sql stable security definer set search_path = public as $$
  select * from public.profiles where id = auth.uid()
$$;
create function public.update_nickname(p_nickname text) returns void
language sql security definer set search_path = public as $$
  update public.profiles set nickname = p_nickname where id = auth.uid();
$$;

-- 푸시 토큰: 본인만
grant insert, delete on public.device_tokens to authenticated;
create policy device_tokens_own on public.device_tokens for all
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- 음반, 경매: 누구나 조회
create policy records_read  on public.records  for select using (true);
create policy auctions_read on public.auctions for select using (true);

-- 입찰 기록: 테이블 직접 조회는 막고, 닉네임을 가린 뷰로 공개
revoke select on public.bids from anon, authenticated;
create view public.bid_history as
  select b.id, b.auction_id, b.amount, b.is_auto, b.created_at,
         left(p.nickname, 3) || '***' as bidder_masked,
         (b.bidder_id = auth.uid()) as is_mine
    from public.bids b join public.profiles p on p.id = b.bidder_id;
grant select on public.bid_history to anon, authenticated;

-- 자동 입찰 최대 금액: 본인만
create policy proxy_bids_own on public.proxy_bids for select using (bidder_id = auth.uid());

-- 구매권: 받은 사람, 판매자, 운영자
create policy offers_read on public.purchase_offers for select using (
  user_id = auth.uid()
  or exists (select 1 from public.auctions a where a.id = auction_id and a.seller_id = auth.uid())
  or public.is_admin()
);

-- 주문, 환불: 구매자, 판매자, 운영자
create policy orders_read on public.orders for select
  using (buyer_id = auth.uid() or seller_id = auth.uid() or public.is_admin());
create policy refunds_read on public.refund_requests for select
  using (buyer_id = auth.uid() or seller_id = auth.uid() or public.is_admin());

-- 채팅: 거래 당사자만 읽고 쓰기
grant insert on public.messages to authenticated;
create policy messages_read on public.messages for select using (
  exists (select 1 from public.orders o where o.id = order_id
           and (o.buyer_id = auth.uid() or o.seller_id = auth.uid()))
  or public.is_admin()
);
create policy messages_write on public.messages for insert with check (
  sender_id = auth.uid()
  and exists (select 1 from public.orders o where o.id = order_id
               and (o.buyer_id = auth.uid() or o.seller_id = auth.uid()))
);

-- 환불 대기열: 운영자만 조회
create policy payment_refunds_admin on public.payment_refunds for select using (public.is_admin());

-- 페널티: 본인, 운영자
create policy penalties_read on public.penalties for select using (user_id = auth.uid() or public.is_admin());

-- 알림: 본인만, 읽음 표시만 허용
grant update (read_at) on public.notifications to authenticated;
create policy notifications_read   on public.notifications for select using (user_id = auth.uid());
create policy notifications_update on public.notifications for update
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- -------------------------------------------------------------
-- 함수 실행 권한
-- 기본으로 모두 막고, 앱이 부를 함수만 authenticated 에 엽니다.
-- -------------------------------------------------------------
revoke execute on all functions in schema public from public, anon, authenticated;

grant execute on function
  public.my_profile(),
  public.update_nickname(text),
  public.create_auction(jsonb, int, int, int, int),
  public.add_auction_note(uuid, text),
  public.cancel_auction(uuid),
  public.place_bid(uuid, int),
  public.decline_offer(uuid),
  public.stop_succession(uuid),
  public.ship_order(uuid, text, text),
  public.confirm_order(uuid),
  public.request_refund(uuid, public.refund_reason, text, text[]),
  public.respond_refund(uuid, text, int),
  public.answer_partial_refund(uuid, boolean),
  public.submit_return(uuid, text),
  public.confirm_return_received(uuid),
  public.admin_decide_refund(uuid, text, text, int, boolean),
  public.bid_increment(int),
  public.min_next_bid(public.auctions),
  public.is_admin()
to authenticated;

grant execute on function public.bid_increment(int), public.min_next_bid(public.auctions), public.is_admin() to anon;

-- 결제 확인, 배송 완료, 정기 작업은 서버(service_role)만
grant execute on function
  public.confirm_payment(uuid, text, int),
  public.mark_delivered(uuid),
  public.run_scheduled_jobs()
to service_role;
