-- 2026-12-08: 중고나라 바로가기를 다시 보여 줍니다 (운영자가 마음을 바꿈).
-- 바로 앞 마이그레이션(20261208100001)이 숨긴 것을 되돌립니다.
update public.link_sites set enabled = true where id = 'joongna';
