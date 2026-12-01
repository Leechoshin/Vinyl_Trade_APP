-- =============================================================
-- 2. 거래 규칙. 모든 규칙은 서버(DB 함수)에서만 판단합니다.
-- 앱은 이 함수들을 RPC로 부르기만 합니다.
-- =============================================================

-- -------------------------------------------------------------
-- 공용 도우미
-- -------------------------------------------------------------

-- 최소 입찰 단위 (설계서 1장 표)
create function public.bid_increment(price int) returns int
language sql immutable as $$
  select case
    when price < 10000  then 500
    when price < 50000  then 1000
    when price < 100000 then 2000
    when price < 500000 then 5000
    else 10000
  end
$$;

-- 다음 입찰 최소 금액
create function public.min_next_bid(a public.auctions) returns int
language sql stable as $$
  select case when a.bid_count = 0 then a.start_price
              else a.current_price + public.bid_increment(a.current_price) end
$$;

-- 한 번에 입찰할 수 있는 최대 금액 (null = 제한 없음). 금액은 추측값.
create function public.bid_limit(p public.profiles) returns int
language sql stable as $$
  select case
    when p.completed_deals = 0 then 300000
    when p.completed_deals < 5 then 1000000
    else null
  end
$$;

-- 영업일 더하기 (토·일 제외, 한국 시간 기준. 공휴일은 아직 반영 안 함)
create function public.add_business_days(ts timestamptz, n int) returns timestamptz
language plpgsql stable as $$
declare
  d timestamptz := ts;
  added int := 0;
begin
  while added < n loop
    d := d + interval '1 day';
    if extract(isodow from d at time zone 'Asia/Seoul') < 6 then
      added := added + 1;
    end if;
  end loop;
  return d;
end $$;

create function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select is_admin from public.profiles where id = auth.uid()), false)
$$;

create function public.notify(p_user uuid, p_kind text, p_title text, p_body text, p_data jsonb default '{}')
returns void language sql security definer set search_path = public as $$
  insert into public.notifications (user_id, kind, title, body, data)
  values (p_user, p_kind, p_title, p_body, p_data);
$$;

create function public.require_user() returns uuid
language plpgsql stable as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception '로그인이 필요합니다' using errcode = '28000'; end if;
  return uid;
end $$;

-- -------------------------------------------------------------
-- 페널티 (설계서 2장): 최근 90일 같은 종류 횟수로 단계 결정
-- 1회: 7일 입찰 금지 + 신뢰점수 -10 / 2회: 30일 / 3회: 정지(운영자 검토)
-- -------------------------------------------------------------
create function public.apply_penalty(p_user uuid, p_kind public.penalty_kind,
                                     p_auction uuid default null, p_order uuid default null)
returns void language plpgsql security definer set search_path = public as $$
declare
  n int;
  v_until timestamptz;
  v_action text;
begin
  select count(*) + 1 into n from public.penalties
   where user_id = p_user and kind = p_kind and created_at > now() - interval '90 days';

  if n = 1 then
    v_until := now() + interval '7 days';  v_action := '경고, 7일 입찰 금지';
  elsif n = 2 then
    v_until := now() + interval '30 days'; v_action := '30일 입찰 금지';
  else
    v_until := null;                       v_action := '이용 정지 (운영자 검토)';
  end if;

  insert into public.penalties (user_id, kind, auction_id, order_id, action, banned_until)
  values (p_user, p_kind, p_auction, p_order, v_action, v_until);

  update public.profiles
     set trust_score = trust_score - 10,
         bid_banned_until = greatest(coalesce(bid_banned_until, v_until), v_until),
         suspended = suspended or n >= 3
   where id = p_user;

  perform public.notify(p_user, 'penalty', '이용 제한 안내', v_action,
                        jsonb_build_object('kind', p_kind, 'auction_id', p_auction));
end $$;

-- -------------------------------------------------------------
-- 경매 등록
-- p_record: records 컬럼 이름을 키로 하는 JSON
-- 종료 시각: 오늘(한국 시간) + 기간(3/5/7일)의 20~23시 정각
-- -------------------------------------------------------------
create function public.create_auction(p_record jsonb, p_start_price int, p_duration_days int,
                                      p_end_hour int, p_shipping_fee int default 0)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  uid uuid := public.require_user();
  v_record_id uuid;
  v_auction_id uuid;
  v_ends timestamptz;
begin
  if p_duration_days not in (3, 5, 7) then raise exception '경매 기간은 3, 5, 7일 중 하나입니다'; end if;
  if p_end_hour not between 20 and 23 then raise exception '종료 시각은 20시~23시 정각 중 하나입니다'; end if;
  if p_start_price < 1000 or p_start_price % 100 <> 0 then
    raise exception '시작가는 1,000원 이상, 100원 단위입니다';
  end if;
  if (select suspended from public.profiles where id = uid) then raise exception '이용이 정지된 계정입니다'; end if;

  insert into public.records (
    seller_id, artist, title, label, catalog_no, country, release_year, pressing_note,
    media_grade, sleeve_grade, sealed, play_tested, surface_noise, has_skips, skip_detail,
    warp, scuffs_felt, center_label_note, playback_gear, sleeve_checklist, description,
    photo_paths, video_path)
  select uid, r.artist, r.title, r.label, r.catalog_no, r.country, r.release_year, r.pressing_note,
         r.media_grade, r.sleeve_grade, coalesce(r.sealed, false), r.play_tested, r.surface_noise,
         r.has_skips, r.skip_detail, r.warp, r.scuffs_felt, r.center_label_note, r.playback_gear,
         coalesce(r.sleeve_checklist, '{}'::jsonb), r.description, r.photo_paths, r.video_path
    from jsonb_populate_record(null::public.records, p_record) r
  returning id into v_record_id;

  v_ends := (((now() at time zone 'Asia/Seoul')::date + p_duration_days) + make_time(p_end_hour, 0, 0))
            at time zone 'Asia/Seoul';

  insert into public.auctions (record_id, seller_id, start_price, current_price, shipping_fee,
                               original_ends_at, ends_at)
  values (v_record_id, uid, p_start_price, p_start_price, p_shipping_fee, v_ends, v_ends)
  returning id into v_auction_id;

  return v_auction_id;
end $$;

-- 입찰이 생긴 뒤에는 음반 정보 변경 금지 (additional_notes만 허용)
create function public.lock_record_after_bids() returns trigger
language plpgsql as $$
begin
  if exists (select 1 from public.auctions where record_id = old.id and bid_count > 0)
     and (to_jsonb(new) - 'additional_notes') is distinct from (to_jsonb(old) - 'additional_notes') then
    raise exception '입찰이 있는 경매는 설명 추가만 할 수 있습니다';
  end if;
  return new;
end $$;
create trigger records_lock_after_bids before update on public.records
  for each row execute function public.lock_record_after_bids();

create function public.add_auction_note(p_auction uuid, p_note text) returns void
language plpgsql security definer set search_path = public as $$
declare uid uuid := public.require_user();
begin
  update public.records r
     set additional_notes = concat_ws(E'\n', r.additional_notes,
                              to_char(now() at time zone 'Asia/Seoul', 'MM/DD HH24:MI') || ' ' || p_note)
    from public.auctions a
   where a.id = p_auction and a.record_id = r.id and a.seller_id = uid and a.status = 'active';
  if not found then raise exception '진행 중인 내 경매가 아닙니다'; end if;
end $$;

create function public.cancel_auction(p_auction uuid) returns void
language plpgsql security definer set search_path = public as $$
declare uid uuid := public.require_user();
begin
  update public.auctions set status = 'cancelled'
   where id = p_auction and seller_id = uid and status = 'active' and bid_count = 0;
  if not found then raise exception '입찰이 생긴 경매는 취소할 수 없습니다'; end if;
end $$;

-- -------------------------------------------------------------
-- 입찰 (자동 입찰 포함)
-- p_max_amount: 이번에 걸 최대 금액. 서버가 경쟁 상황에 맞춰 필요한 만큼만 올립니다.
-- 같은 최대 금액이면 먼저 건 사람이 이깁니다.
-- -------------------------------------------------------------
create function public.place_bid(p_auction uuid, p_max_amount int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  uid uuid := public.require_user();
  me public.profiles;
  seller public.profiles;
  a public.auctions;
  existing int;
  v_limit int;
  top1 record;
  top2 record;
  new_price int;
  r record;
  recorded int;
begin
  select * into me from public.profiles where id = uid;
  if not me.phone_verified or not me.payment_method_registered then
    raise exception '본인인증과 결제수단 등록 후 입찰할 수 있습니다';
  end if;
  if me.suspended then raise exception '이용이 정지된 계정입니다'; end if;
  if me.bid_banned_until is not null and me.bid_banned_until > now() then
    raise exception '% 까지 입찰할 수 없습니다', to_char(me.bid_banned_until at time zone 'Asia/Seoul', 'YYYY-MM-DD HH24:MI');
  end if;

  -- 같은 경매에 동시에 들어온 입찰은 여기서 한 줄로 세워집니다
  select * into a from public.auctions where id = p_auction for update;
  if not found then raise exception '경매를 찾을 수 없습니다'; end if;
  if a.status <> 'active' or now() >= a.ends_at then raise exception '이미 끝난 경매입니다'; end if;
  if a.seller_id = uid then raise exception '내 경매에는 입찰할 수 없습니다'; end if;

  select * into seller from public.profiles where id = a.seller_id;
  if me.phone_hash is not null and me.phone_hash = seller.phone_hash then
    raise exception '판매자와 같은 번호의 계정은 입찰할 수 없습니다';
  end if;

  v_limit := public.bid_limit(me);
  if v_limit is not null and p_max_amount > v_limit then
    raise exception '현재 계정은 한 번에 %원까지 입찰할 수 있습니다', v_limit;
  end if;

  select max_amount into existing from public.proxy_bids where auction_id = p_auction and bidder_id = uid;

  if a.leading_bidder = uid then
    -- 이미 1등: 최대 금액만 올림
    if p_max_amount <= coalesce(existing, 0) then
      raise exception '최대 금액은 기존(%원)보다 높아야 합니다', existing;
    end if;
    update public.proxy_bids set max_amount = p_max_amount
     where auction_id = p_auction and bidder_id = uid;
    return jsonb_build_object('current_price', a.current_price, 'leading', true,
                              'ends_at', a.ends_at, 'raised_max_only', true);
  end if;

  if p_max_amount < public.min_next_bid(a) then
    raise exception '%원 이상 입찰해야 합니다', public.min_next_bid(a);
  end if;
  if p_max_amount % 100 <> 0 then
    raise exception '입찰 금액은 100원 단위입니다';
  end if;

  insert into public.proxy_bids (auction_id, bidder_id, max_amount, updated_at)
  values (p_auction, uid, p_max_amount, clock_timestamp())
  on conflict (auction_id, bidder_id)
  do update set max_amount = excluded.max_amount, updated_at = excluded.updated_at;

  -- 최대 금액 기준 1, 2등 (동점이면 먼저 건 사람)
  select bidder_id, max_amount into top1 from public.proxy_bids
   where auction_id = p_auction order by max_amount desc, updated_at asc limit 1;
  select bidder_id, max_amount into top2 from public.proxy_bids
   where auction_id = p_auction and bidder_id <> top1.bidder_id
   order by max_amount desc, updated_at asc limit 1;

  if top2 is null or top2.bidder_id is null then
    new_price := a.start_price;
  else
    new_price := least(top1.max_amount, top2.max_amount + public.bid_increment(top2.max_amount));
    new_price := greatest(new_price, a.current_price);
  end if;

  -- 진 사람은 자기 최대 금액까지 입찰한 것으로 기록 (차순위 가격의 근거)
  for r in select bidder_id, max_amount from public.proxy_bids
            where auction_id = p_auction and bidder_id <> top1.bidder_id loop
    select coalesce(max(amount), 0) into recorded from public.bids
     where auction_id = p_auction and bidder_id = r.bidder_id;
    if recorded < r.max_amount then
      insert into public.bids (auction_id, bidder_id, amount, is_auto)
      values (p_auction, r.bidder_id, r.max_amount, r.bidder_id <> uid);
    end if;
  end loop;

  -- 1등은 현재가로 기록
  select coalesce(max(amount), 0) into recorded from public.bids
   where auction_id = p_auction and bidder_id = top1.bidder_id;
  if recorded < new_price then
    insert into public.bids (auction_id, bidder_id, amount, is_auto)
    values (p_auction, top1.bidder_id, new_price, top1.bidder_id <> uid);
  end if;

  -- 앞서던 사람이 밀려났으면 알림
  if a.leading_bidder is not null and a.leading_bidder <> top1.bidder_id then
    perform public.notify(a.leading_bidder, 'outbid', '상위 입찰이 들어왔어요',
                          format('현재가 %s원', new_price), jsonb_build_object('auction_id', p_auction));
  end if;

  update public.auctions
     set current_price  = new_price,
         leading_bidder = top1.bidder_id,
         bid_count      = (select count(*) from public.bids where auction_id = p_auction),
         -- 소프트 클로즈: 마감 5분 안 입찰이면 5분 연장
         ends_at        = case when ends_at - now() < interval '5 minutes'
                               then now() + interval '5 minutes' else ends_at end
   where id = p_auction
  returning * into a;

  return jsonb_build_object('current_price', a.current_price,
                            'leading', a.leading_bidder = uid,
                            'ends_at', a.ends_at);
end $$;

-- -------------------------------------------------------------
-- 구매권 제안: 1순위 = 낙찰자, 이후 아직 제안받지 않은 입찰자 중
-- 기록된 최고 입찰가가 높은 순 (동점이면 먼저 그 금액에 도달한 사람). 최대 3순위.
-- -------------------------------------------------------------
create function public.offer_next(p_auction uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  a public.auctions;
  n int;
  cand record;
begin
  select * into a from public.auctions where id = p_auction for update;
  if a.status <> 'ended' then return; end if;
  if exists (select 1 from public.purchase_offers where auction_id = p_auction and status = 'pending') then
    return;
  end if;

  select count(*) into n from public.purchase_offers where auction_id = p_auction;

  if n = 0 then
    -- 1순위는 언제나 낙찰자, 가격은 현재가
    select a.leading_bidder as bidder_id, a.current_price as amount into cand;
  elsif n < 3 then
    -- 각 입찰자의 최고 입찰 1건만 보고, 금액이 같으면 먼저 그 금액을 부른 사람
    select x.bidder_id, x.amount into cand
      from (select distinct on (b.bidder_id) b.bidder_id, b.amount, b.id
              from public.bids b
             where b.auction_id = p_auction
               and not exists (select 1 from public.purchase_offers o
                                where o.auction_id = p_auction and o.user_id = b.bidder_id)
               and not exists (select 1 from public.profiles p where p.id = b.bidder_id and p.suspended)
             order by b.bidder_id, b.amount desc, b.id asc) x
     order by x.amount desc, x.id asc
     limit 1;
  end if;

  if n >= 3 or cand is null or cand.bidder_id is null then
    update public.auctions set status = 'unsold' where id = p_auction;
    perform public.notify(a.seller_id, 'unsold', '경매가 유찰되었어요',
                          '구매할 사람이 없어 경매가 끝났어요. 다시 등록할 수 있어요.',
                          jsonb_build_object('auction_id', p_auction));
    return;
  end if;

  insert into public.purchase_offers (auction_id, user_id, rank, price, expires_at)
  values (p_auction, cand.bidder_id, n + 1, cand.amount, now() + interval '24 hours');

  perform public.notify(cand.bidder_id, 'offer',
                        case when n = 0 then '낙찰되었어요' else '구매권이 넘어왔어요' end,
                        format('%s원에 구매할 수 있어요. 24시간 안에 결제해 주세요.', cand.amount),
                        jsonb_build_object('auction_id', p_auction));
  if n > 0 then
    perform public.notify(a.seller_id, 'succession', '차순위에게 구매권을 넘겼어요',
                          format('%s순위, %s원. 원하지 않으면 승계를 멈출 수 있어요.', n + 1, cand.amount),
                          jsonb_build_object('auction_id', p_auction));
  end if;
end $$;

-- 마감된 경매 처리 (1분마다 실행)
create function public.close_due_auctions() returns int
language plpgsql security definer set search_path = public as $$
declare
  a record;
  n int := 0;
begin
  for a in select id, bid_count, seller_id from public.auctions
            where status = 'active' and ends_at <= now()
            for update skip locked loop
    if a.bid_count = 0 then
      update public.auctions set status = 'unsold' where id = a.id;
      perform public.notify(a.seller_id, 'unsold', '입찰 없이 경매가 끝났어요',
                            '시작가를 바꿔 다시 등록할 수 있어요.', jsonb_build_object('auction_id', a.id));
    else
      update public.auctions set status = 'ended' where id = a.id;
      perform public.offer_next(a.id);
    end if;
    n := n + 1;
  end loop;
  return n;
end $$;

-- 구매권 거절 (1순위 거절 = 파기, 페널티)
create function public.decline_offer(p_offer uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := public.require_user();
  o public.purchase_offers;
begin
  update public.purchase_offers set status = 'declined', responded_at = now()
   where id = p_offer and user_id = uid and status = 'pending'
  returning * into o;
  if not found then raise exception '처리할 수 있는 구매권이 아닙니다'; end if;

  if o.rank = 1 then
    perform public.apply_penalty(uid, 'winner_no_pay', o.auction_id);
  end if;
  perform public.offer_next(o.auction_id);
end $$;

-- 판매자가 차순위 승계를 멈춤 (2·3순위 제안 중일 때)
create function public.stop_succession(p_auction uuid) returns void
language plpgsql security definer set search_path = public as $$
declare uid uuid := public.require_user();
begin
  if not exists (select 1 from public.auctions where id = p_auction and seller_id = uid and status = 'ended') then
    raise exception '내 경매가 아니거나 승계 중이 아닙니다';
  end if;
  update public.purchase_offers set status = 'cancelled', responded_at = now()
   where auction_id = p_auction and status = 'pending' and rank >= 2;
  if not found then raise exception '진행 중인 차순위 제안이 없습니다'; end if;
  update public.auctions set status = 'unsold' where id = p_auction;
end $$;

-- 결제 확인: PG 웹훅을 검증한 Edge Function(service_role)만 호출
create function public.confirm_payment(p_offer uuid, p_payment_id text, p_amount int)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  o public.purchase_offers;
  a public.auctions;
  v_order uuid;
begin
  select * into o from public.purchase_offers where id = p_offer for update;
  if not found or o.status <> 'pending' then raise exception '결제할 수 없는 구매권입니다'; end if;
  if o.expires_at < now() then raise exception '결제 기한이 지났습니다'; end if;

  select * into a from public.auctions where id = o.auction_id for update;
  if p_amount <> o.price + a.shipping_fee then
    raise exception '결제 금액이 맞지 않습니다 (기대 %원, 실제 %원)', o.price + a.shipping_fee, p_amount;
  end if;

  update public.purchase_offers set status = 'paid', responded_at = now() where id = p_offer;
  update public.auctions set status = 'sold' where id = a.id;

  insert into public.orders (auction_id, offer_id, buyer_id, seller_id, item_price, shipping_fee,
                             payment_id, ship_by)
  values (a.id, o.id, o.user_id, a.seller_id, o.price, a.shipping_fee, p_payment_id,
          public.add_business_days(now(), 3))
  returning id into v_order;

  perform public.notify(a.seller_id, 'paid', '결제가 완료되었어요',
                        '3영업일 안에 발송하고 송장을 입력해 주세요.', jsonb_build_object('order_id', v_order));
  return v_order;
end $$;

-- 결제 기한 지난 구매권 처리 (1분마다)
create function public.expire_offers() returns int
language plpgsql security definer set search_path = public as $$
declare
  o record;
  n int := 0;
begin
  for o in select * from public.purchase_offers
            where status = 'pending' and expires_at <= now()
            for update skip locked loop
    update public.purchase_offers set status = 'expired' where id = o.id;
    if o.rank = 1 then
      perform public.apply_penalty(o.user_id, 'winner_no_pay', o.auction_id);
    end if;
    perform public.offer_next(o.auction_id);
    n := n + 1;
  end loop;
  return n;
end $$;

-- -------------------------------------------------------------
-- 배송·구매확정·정산
-- -------------------------------------------------------------
create function public.ship_order(p_order uuid, p_carrier text, p_tracking text) returns void
language plpgsql security definer set search_path = public as $$
declare uid uuid := public.require_user(); v_buyer uuid;
begin
  update public.orders
     set status = 'shipped', tracking_carrier = p_carrier, tracking_no = p_tracking, shipped_at = now()
   where id = p_order and seller_id = uid and status = 'paid'
  returning buyer_id into v_buyer;
  if not found then raise exception '발송 처리할 수 있는 주문이 아닙니다'; end if;
  perform public.notify(v_buyer, 'shipped', '상품이 발송되었어요', p_carrier || ' ' || p_tracking,
                        jsonb_build_object('order_id', p_order));
end $$;

-- 배송 완료: 배송 조회 연동(service_role)이 호출
create function public.mark_delivered(p_order uuid) returns void
language plpgsql security definer set search_path = public as $$
declare v_buyer uuid;
begin
  update public.orders
     set status = 'delivered', delivered_at = now(), confirm_by = now() + interval '72 hours'
   where id = p_order and status = 'shipped'
  returning buyer_id into v_buyer;
  if not found then raise exception '배송 중인 주문이 아닙니다'; end if;
  perform public.notify(v_buyer, 'delivered', '상품이 도착했어요',
                        '72시간 안에 상태를 확인하고 구매확정 또는 환불 요청을 해 주세요.',
                        jsonb_build_object('order_id', p_order));
end $$;

create function public.settle_order(p_order uuid, p_refunded int default 0) returns void
language plpgsql security definer set search_path = public as $$
declare o public.orders;
begin
  update public.orders
     set status = 'confirmed', confirmed_at = now(),
         settled_amount = floor((item_price - p_refunded) * (1 - fee_rate)) + shipping_fee
   where id = p_order
  returning * into o;
  update public.profiles set completed_deals = completed_deals + 1 where id in (o.buyer_id, o.seller_id);
  perform public.notify(o.seller_id, 'settled', '구매가 확정되었어요',
                        format('정산 예정 금액 %s원', o.settled_amount), jsonb_build_object('order_id', p_order));
end $$;

create function public.confirm_order(p_order uuid) returns void
language plpgsql security definer set search_path = public as $$
declare uid uuid := public.require_user();
begin
  if not exists (select 1 from public.orders
                  where id = p_order and buyer_id = uid and status in ('shipped', 'delivered')) then
    raise exception '구매확정할 수 있는 주문이 아닙니다';
  end if;
  perform public.settle_order(p_order);
end $$;

-- -------------------------------------------------------------
-- 환불·분쟁 (설계서 5장)
-- -------------------------------------------------------------
create function public.request_refund(p_order uuid, p_reason public.refund_reason,
                                      p_detail text, p_evidence text[]) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := public.require_user();
  o public.orders;
  v_id uuid;
begin
  select * into o from public.orders where id = p_order and buyer_id = uid for update;
  if not found or o.status <> 'delivered' then raise exception '환불을 요청할 수 있는 주문이 아닙니다'; end if;
  if now() > o.confirm_by then raise exception '환불 요청 기간(배송 완료 후 72시간)이 지났습니다'; end if;
  if coalesce(cardinality(p_evidence), 0) < 1 then raise exception '사진 증빙이 필요합니다'; end if;

  insert into public.refund_requests (order_id, buyer_id, seller_id, reason, detail, evidence_paths,
                                      seller_response_by)
  values (p_order, uid, o.seller_id, p_reason, p_detail, p_evidence, now() + interval '48 hours')
  returning id into v_id;

  update public.orders set status = 'refund_requested' where id = p_order;
  perform public.notify(o.seller_id, 'refund_requested', '환불 요청이 들어왔어요',
                        '48시간 안에 응답하지 않으면 자동으로 수락됩니다.', jsonb_build_object('refund_id', v_id));
  return v_id;
end $$;

-- 판매자 응답: 'accept' | 'reject' | 'partial'
create function public.respond_refund(p_refund uuid, p_action text, p_partial_amount int default null)
returns void language plpgsql security definer set search_path = public as $$
declare
  uid uuid := public.require_user();
  r public.refund_requests;
  v_price int;
begin
  select * into r from public.refund_requests where id = p_refund and seller_id = uid for update;
  if not found or r.status <> 'requested' then raise exception '응답할 수 있는 환불 요청이 아닙니다'; end if;

  if p_action = 'accept' then
    update public.refund_requests set status = 'return_shipping' where id = p_refund;
    perform public.notify(r.buyer_id, 'refund_accepted', '환불이 수락되었어요',
                          '5일 안에 반품을 보내고 송장을 입력해 주세요.', jsonb_build_object('refund_id', p_refund));
  elsif p_action = 'partial' then
    select item_price into v_price from public.orders where id = r.order_id;
    if p_partial_amount is null or p_partial_amount <= 0 or p_partial_amount >= v_price then
      raise exception '부분 환불 금액이 올바르지 않습니다';
    end if;
    update public.refund_requests set status = 'partial_proposed', partial_amount = p_partial_amount
     where id = p_refund;
    perform public.notify(r.buyer_id, 'refund_partial', '부분 환불 제안이 왔어요',
                          format('%s원 환불 제안', p_partial_amount), jsonb_build_object('refund_id', p_refund));
  elsif p_action = 'reject' then
    update public.refund_requests set status = 'in_mediation' where id = p_refund;
    perform public.notify(r.buyer_id, 'refund_mediation', '운영자가 확인할게요',
                          '판매자가 환불을 거절해 운영자 중재로 넘어갔어요.', jsonb_build_object('refund_id', p_refund));
  else
    raise exception 'action은 accept, reject, partial 중 하나입니다';
  end if;
end $$;

-- 구매자가 부분 환불 제안에 응답
create function public.answer_partial_refund(p_refund uuid, p_accept boolean) returns void
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := public.require_user();
  r public.refund_requests;
  o public.orders;
begin
  select * into r from public.refund_requests where id = p_refund and buyer_id = uid for update;
  if not found or r.status <> 'partial_proposed' then raise exception '응답할 수 있는 제안이 아닙니다'; end if;

  if p_accept then
    select * into o from public.orders where id = r.order_id;
    update public.refund_requests set status = 'partial_refunded', resolved_at = now() where id = p_refund;
    insert into public.payment_refunds (order_id, payment_id, amount, reason)
    values (o.id, o.payment_id, r.partial_amount, '부분 환불 합의');
    perform public.settle_order(o.id, r.partial_amount);
  else
    update public.refund_requests set status = 'in_mediation' where id = p_refund;
  end if;
end $$;

create function public.submit_return(p_refund uuid, p_tracking text) returns void
language plpgsql security definer set search_path = public as $$
declare uid uuid := public.require_user();
begin
  update public.refund_requests set return_tracking_no = p_tracking, return_shipped_at = now()
   where id = p_refund and buyer_id = uid and status = 'return_shipping' and return_shipped_at is null;
  if not found then raise exception '반품 송장을 입력할 수 있는 상태가 아닙니다'; end if;
end $$;

-- 전액 환불 실행 (내부용)
create function public.execute_full_refund(p_refund uuid, p_reason text) returns void
language plpgsql security definer set search_path = public as $$
declare r public.refund_requests; o public.orders;
begin
  select * into r from public.refund_requests where id = p_refund;
  select * into o from public.orders where id = r.order_id;
  update public.refund_requests set status = 'refunded', resolved_at = now() where id = p_refund;
  update public.orders set status = 'refunded' where id = o.id;
  insert into public.payment_refunds (order_id, payment_id, amount, reason)
  values (o.id, o.payment_id, o.total, p_reason);
  -- 판매자 책임 사유면 신뢰점수 감점
  if r.reason in ('condition_mismatch', 'wrong_item') then
    update public.profiles set trust_score = trust_score - 5 where id = o.seller_id;
  end if;
  perform public.notify(r.buyer_id, 'refunded', '환불이 진행돼요', format('%s원', o.total),
                        jsonb_build_object('refund_id', p_refund));
end $$;

-- 판매자가 반품 수령 확인
create function public.confirm_return_received(p_refund uuid) returns void
language plpgsql security definer set search_path = public as $$
declare uid uuid := public.require_user();
begin
  if not exists (select 1 from public.refund_requests
                  where id = p_refund and seller_id = uid and status = 'return_shipping'
                    and return_shipped_at is not null) then
    raise exception '반품 수령을 확인할 수 있는 상태가 아닙니다';
  end if;
  perform public.execute_full_refund(p_refund, '반품 수령 확인');
end $$;

-- 운영자 결정: 'full' | 'partial' | 'none'
create function public.admin_decide_refund(p_refund uuid, p_decision text, p_note text,
                                           p_partial_amount int default null, p_penalize_buyer boolean default false)
returns void language plpgsql security definer set search_path = public as $$
declare r public.refund_requests; o public.orders;
begin
  if not public.is_admin() then raise exception '운영자만 할 수 있습니다'; end if;
  select * into r from public.refund_requests where id = p_refund for update;
  if not found or r.status <> 'in_mediation' then raise exception '중재 중인 요청이 아닙니다'; end if;
  select * into o from public.orders where id = r.order_id;
  update public.refund_requests set admin_note = p_note where id = p_refund;

  if p_decision = 'full' then
    -- 반품 받은 뒤 환불
    update public.refund_requests set status = 'return_shipping' where id = p_refund;
  elsif p_decision = 'partial' then
    update public.refund_requests set status = 'partial_refunded', partial_amount = p_partial_amount,
           resolved_at = now() where id = p_refund;
    insert into public.payment_refunds (order_id, payment_id, amount, reason)
    values (o.id, o.payment_id, p_partial_amount, '운영자 결정: 부분 환불');
    perform public.settle_order(o.id, p_partial_amount);
  elsif p_decision = 'none' then
    update public.refund_requests set status = 'closed_no_refund', resolved_at = now() where id = p_refund;
    perform public.settle_order(o.id);
    if p_penalize_buyer then perform public.apply_penalty(r.buyer_id, 'abusive_refund', null, o.id); end if;
  else
    raise exception 'decision은 full, partial, none 중 하나입니다';
  end if;
  perform public.notify(r.buyer_id, 'refund_decided', '운영자 결정이 나왔어요', p_note, jsonb_build_object('refund_id', p_refund));
  perform public.notify(r.seller_id, 'refund_decided', '운영자 결정이 나왔어요', p_note, jsonb_build_object('refund_id', p_refund));
end $$;

-- -------------------------------------------------------------
-- 기한 처리 (1분마다): 미발송, 자동 구매확정, 판매자 무응답, 반품 자동 환불
-- -------------------------------------------------------------
create function public.process_deadlines() returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  o record;
  r record;
  n_unshipped int := 0; n_confirmed int := 0; n_auto_accept int := 0; n_auto_refund int := 0;
begin
  -- 1) 3영업일 안에 발송하지 않음 → 자동 취소, 전액 환불, 판매자 페널티
  for o in select * from public.orders where status = 'paid' and ship_by < now() for update skip locked loop
    update public.orders set status = 'cancelled' where id = o.id;
    insert into public.payment_refunds (order_id, payment_id, amount, reason)
    values (o.id, o.payment_id, o.total, '판매자 미발송');
    perform public.apply_penalty(o.seller_id, 'seller_no_ship', o.auction_id, o.id);
    perform public.notify(o.buyer_id, 'cancelled', '판매자가 발송하지 않아 취소되었어요',
                          '전액 환불됩니다.', jsonb_build_object('order_id', o.id));
    n_unshipped := n_unshipped + 1;
  end loop;

  -- 2) 배송 완료 72시간 경과, 환불 요청 없음 → 자동 구매확정
  for o in select id from public.orders where status = 'delivered' and confirm_by < now() for update skip locked loop
    perform public.settle_order(o.id);
    n_confirmed := n_confirmed + 1;
  end loop;

  -- 3) 판매자 48시간 무응답 → 수락으로 처리
  for r in select * from public.refund_requests
            where status = 'requested' and seller_response_by < now() for update skip locked loop
    update public.refund_requests set status = 'return_shipping' where id = r.id;
    perform public.notify(r.buyer_id, 'refund_accepted', '환불이 수락되었어요',
                          '판매자가 응답하지 않아 자동 수락되었어요. 반품을 보내 주세요.',
                          jsonb_build_object('refund_id', r.id));
    n_auto_accept := n_auto_accept + 1;
  end loop;

  -- 4) 반품 발송 후 7일 동안 판매자가 수령 확인을 안 함 → 자동 환불 (기간은 추측값)
  for r in select id from public.refund_requests
            where status = 'return_shipping' and return_shipped_at < now() - interval '7 days'
            for update skip locked loop
    perform public.execute_full_refund(r.id, '반품 발송 7일 경과 자동 환불');
    n_auto_refund := n_auto_refund + 1;
  end loop;

  return jsonb_build_object('unshipped', n_unshipped, 'auto_confirmed', n_confirmed,
                            'auto_accepted', n_auto_accept, 'auto_refunded', n_auto_refund);
end $$;

-- 1분마다 한 번에 돌리는 작업
create function public.run_scheduled_jobs() returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  return jsonb_build_object('closed', public.close_due_auctions(),
                            'expired_offers', public.expire_offers(),
                            'deadlines', public.process_deadlines());
end $$;
