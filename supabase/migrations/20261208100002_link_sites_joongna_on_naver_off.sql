-- 2026-12-08: 판매처 바로가기 정리 (운영자 결정)
--   - 중고나라: 다시 보여 줌 (바로 앞 마이그레이션 20261208100001이 숨긴 것을 되돌림)
--   - 네이버쇼핑: 숨김. 다시 보이게 하려면: update public.link_sites set enabled = true where id = 'naver';
update public.link_sites set enabled = true  where id = 'joongna';
update public.link_sites set enabled = false where id = 'naver';
