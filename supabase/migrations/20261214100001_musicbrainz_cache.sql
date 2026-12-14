-- =============================================================
-- 새로 발매한 LP: MusicBrainz 응답 캐시
-- new-releases 서버 함수만 읽고 씁니다 (앱은 직접 못 봄).
-- =============================================================
create table public.musicbrainz_cache (
  key        text primary key,          -- 예: 'day:2026-12-11:all', 'day:2026-12-11:KR'
  body       jsonb not null,
  fetched_at timestamptz not null default now(),
  expires_at timestamptz not null
);

create function public.purge_musicbrainz_cache() returns int
language sql as $$
  with d as (delete from public.musicbrainz_cache where expires_at < now() returning 1)
  select count(*)::int from d
$$;

alter table public.musicbrainz_cache enable row level security;
revoke all on public.musicbrainz_cache from anon, authenticated;
revoke execute on function public.purge_musicbrainz_cache() from public, anon, authenticated;
