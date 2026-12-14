-- =============================================================
-- 새로 발매한 LP 를 MusicBrainz → 예스24로 바꾸면서 캐시 이름을 바꿉니다.
-- (20261214100001 을 아직 실행하지 않았다면 그 파일부터 실행하세요)
-- =============================================================
delete from public.musicbrainz_cache;
alter table public.musicbrainz_cache rename to release_feed_cache;
alter function public.purge_musicbrainz_cache() rename to purge_release_feed_cache;
create or replace function public.purge_release_feed_cache() returns int
language sql as $$
  with d as (delete from public.release_feed_cache where expires_at < now() returning 1)
  select count(*)::int from d
$$;
revoke execute on function public.purge_release_feed_cache() from public, anon, authenticated;
