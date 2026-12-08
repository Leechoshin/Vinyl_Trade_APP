-- 2026-12-08: '지금 파는 곳'에서 중고나라 바로가기를 숨깁니다 (운영자 결정).
-- 국내 사이트는 당근·번개장터만 보여 줍니다. 다시 보이게 하려면:
--   update public.link_sites set enabled = true where id = 'joongna';
update public.link_sites set enabled = false where id = 'joongna';
