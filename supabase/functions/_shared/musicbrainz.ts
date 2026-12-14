// MusicBrainz 신보 목록 정리 (new-releases 함수에서 사용, 테스트하기 쉽게 분리)
// MusicBrainz 데이터는 CC0 (상업적으로 써도 됨). 커버 사진은 Cover Art Archive.

export type NewRelease = {
  id: string; // MusicBrainz 발매반 ID
  groupId: string | null; // 같은 앨범의 여러 판을 하나로 묶는 ID
  artist: string;
  title: string;
  date: string; // YYYY-MM-DD
  type: string | null; // Album, EP, Single ...
  countries: string[];
  label: string | null;
  catno: string | null;
  formats: string[]; // 예: ['12" Vinyl x2']
  cover: string; // Cover Art Archive 앞면 사진 (없으면 앱에서 기본 그림)
  musicbrainzUrl: string;
  searchQuery: string; // Discogs 시세 검색에 쓸 검색어
};

const SKIP_STATUS = new Set(["Bootleg", "Pseudo-Release", "Withdrawn", "Cancelled"]);

/** YYYY-MM-DD 이면서 실제 있는 날짜인지 */
export function isDay(s: string): boolean {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(s)) return false;
  const d = new Date(`${s}T00:00:00Z`);
  return !isNaN(d.getTime()) && d.toISOString().slice(0, 10) === s;
}

/** MusicBrainz 검색 질의: 그 날짜에 나온 바이닐 (국가 고르면 그 나라 발매만) */
export function dayQuery(day: string, country?: string | null): string {
  const parts = [`date:${day}`, "format:vinyl"];
  if (country) parts.push(`country:${country}`);
  return parts.join(" AND ");
}

// deno-lint-ignore no-explicit-any
type Json = any;

function artistName(credit: Json[] | undefined): string {
  return (credit ?? []).map((c) => `${c.name ?? c.artist?.name ?? ""}${c.joinphrase ?? ""}`).join("").trim();
}

/** "12\" Vinyl" 두 장이면 '12" Vinyl x2' */
function formatList(media: Json[] | undefined): string[] {
  const count = new Map<string, number>();
  for (const m of media ?? []) {
    const f = String(m?.format ?? "").trim();
    if (f) count.set(f, (count.get(f) ?? 0) + 1);
  }
  return [...count].map(([f, n]) => (n > 1 ? `${f} x${n}` : f));
}

/** 7인치 싱글만 있는 판은 LP 가 아니라서 뺌 */
function isLp(media: Json[] | undefined): boolean {
  const vinyl = (media ?? []).map((m) => String(m?.format ?? "")).filter((f) => /vinyl/i.test(f));
  if (vinyl.length === 0) return false;
  return vinyl.some((f) => !/^7"/.test(f));
}

/**
 * MusicBrainz 검색 결과(releases)를 앱에 보낼 목록으로.
 * - 그 날짜에 정확히 나온 것만, 바이닐(7인치만 있는 것 제외)만, 해적판 등 제외
 * - 같은 앨범의 여러 판(색깔 판, 나라별 판)은 하나로 합침
 */
export function toNewReleases(day: string, releases: Json[]): NewRelease[] {
  const byGroup = new Map<string, NewRelease>();
  for (const r of releases ?? []) {
    if (!r?.id || r.date !== day) continue;
    if (r.status && SKIP_STATUS.has(r.status)) continue;
    if (!isLp(r.media)) continue;

    const artist = artistName(r["artist-credit"]);
    const title = String(r.title ?? "").trim();
    const groupId: string | null = r["release-group"]?.id ?? null;
    const key = groupId ?? `${artist}|${title}`.toLowerCase();
    const countries = [
      ...new Set(
        [r.country, ...(r["release-events"] ?? []).map((e: Json) => e?.area?.["iso-3166-1-codes"]?.[0])]
          .filter((c): c is string => typeof c === "string" && c.length > 0),
      ),
    ];
    const formats = formatList(r.media);

    const prev = byGroup.get(key);
    if (prev) {
      prev.countries = [...new Set([...prev.countries, ...countries])];
      prev.formats = [...new Set([...prev.formats, ...formats])];
      continue;
    }
    const li = (r["label-info"] ?? [])[0];
    byGroup.set(key, {
      id: r.id,
      groupId,
      artist,
      title,
      date: day,
      type: r["release-group"]?.["primary-type"] ?? null,
      countries,
      label: li?.label?.name ?? null,
      catno: li?.["catalog-number"] ?? null,
      formats,
      cover: `https://coverartarchive.org/release/${r.id}/front-250`,
      musicbrainzUrl: `https://musicbrainz.org/release/${r.id}`,
      searchQuery: `${artist} ${title}`.replace(/\s+/g, " ").trim(),
    });
  }
  return [...byGroup.values()].sort((a, b) =>
    a.artist.localeCompare(b.artist, "en", { sensitivity: "base" }) || a.title.localeCompare(b.title)
  );
}

/** 캐시 시간: 최근 이틀은 새로 등록되는 게 많아 3시간, 그 전은 하루 */
export function cacheSeconds(day: string, today: string): number {
  const diffDays = (Date.parse(today) - Date.parse(day)) / 86_400_000;
  return diffDays <= 1 ? 3 * 3600 : 24 * 3600;
}
