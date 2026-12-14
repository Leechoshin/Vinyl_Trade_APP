// 새로 발매한 LP (MusicBrainz) 프록시 + 캐시.
// 앱 → (POST {date: "YYYY-MM-DD", country?: "KR"}) → 이 함수 → MusicBrainz
//   응답: { date, items: [...] }  그날 나온 바이닐 LP (같은 앨범의 여러 판은 하나로)
//
// MusicBrainz 이용 규칙 지키기:
//   - 1초에 1번까지만 요청 → 페이지 사이 1.1초 쉬고, 결과는 DB 에 캐시
//   - 누가 보내는지 알 수 있는 User-Agent 필수
// 데이터는 CC0 라서 상업적으로 써도 돼요. 가격은 여기서 다루지 않아요 (가격은 discogs 함수).
// 비밀 값 필요 없음.
import { admin, json } from "../_shared/supabase.ts";
import { cacheSeconds, dayQuery, isDay, toNewReleases } from "../_shared/musicbrainz.ts";

const API = "https://musicbrainz.org/ws/2";
const USER_AGENT = "CollectingVinyl/0.1 ( https://github.com/Leechoshin/Vinyl_Trade_APP )";
const PAGE = 100;
const MAX_PAGES = 3; // 하루 최대 300개까지 살펴봄

class HttpError extends Error {
  constructor(public status: number, message: string) {
    super(message);
  }
}

const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));

async function mb(query: string, offset: number) {
  const params = new URLSearchParams({ query, limit: String(PAGE), offset: String(offset), fmt: "json" });
  const res = await fetch(`${API}/release?${params}`, {
    headers: { "User-Agent": USER_AGENT, Accept: "application/json" },
  });
  if (res.status === 503 || res.status === 429) throw new HttpError(503, "잠시 요청이 많아요. 조금 뒤에 다시 시도해 주세요");
  if (!res.ok) throw new HttpError(502, `MusicBrainz 오류 (${res.status})`);
  return await res.json();
}

async function loadDay(day: string, country: string | null) {
  const query = dayQuery(day, country);
  // deno-lint-ignore no-explicit-any
  const all: any[] = [];
  for (let page = 0; page < MAX_PAGES; page++) {
    if (page > 0) await sleep(1100);
    const r = await mb(query, page * PAGE);
    all.push(...(r.releases ?? []));
    if (all.length >= (r.count ?? 0) || (r.releases ?? []).length < PAGE) break;
  }
  return { date: day, country, items: toNewReleases(day, all) };
}

async function cached<T>(key: string, ttlSeconds: number, load: () => Promise<T>): Promise<T> {
  const { data } = await admin.from("musicbrainz_cache").select("body, expires_at").eq("key", key).maybeSingle();
  if (data && new Date(data.expires_at) > new Date()) return data.body as T;

  const body = await load();
  const now = new Date();
  await admin.from("musicbrainz_cache").upsert({
    key,
    body,
    fetched_at: now.toISOString(),
    expires_at: new Date(now.getTime() + ttlSeconds * 1000).toISOString(),
  });
  if (Math.random() < 0.02) await admin.rpc("purge_musicbrainz_cache");
  return body;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ error: "POST 만 지원해요" }, 405);
  try {
    const body = await req.json().catch(() => ({}));
    const day = String(body.date ?? "");
    if (!isDay(day)) return json({ error: "날짜는 YYYY-MM-DD 로 보내 주세요" }, 400);
    const today = new Date().toISOString().slice(0, 10);
    // 너무 먼 날짜는 막음 (오늘+7일 ~ 1년 전)
    const diff = (Date.parse(today) - Date.parse(day)) / 86_400_000;
    if (diff < -7 || diff > 366) return json({ error: "최근 1년 안의 날짜만 볼 수 있어요" }, 400);
    const country = body.country ? String(body.country).toUpperCase() : null;
    if (country && !/^[A-Z]{2}$/.test(country)) return json({ error: "나라 코드는 두 글자(KR 등)로 보내 주세요" }, 400);

    const key = `day:${day}:${country ?? "all"}`;
    return json(await cached(key, cacheSeconds(day, today), () => loadDay(day, country)));
  } catch (e) {
    if (e instanceof HttpError) return json({ error: e.message }, e.status);
    console.error(e);
    return json({ error: "서버 오류가 났어요" }, 500);
  }
});
