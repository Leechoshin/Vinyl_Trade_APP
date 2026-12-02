// Discogs 프록시 + 캐시.
// 앱 → (POST {action, ...}) → 이 함수 → Discogs API
//   action "search":  { q, page? }  음반 검색 (LP 만)
//   action "release": { id }        발매반 정보
//   action "prices":  { id }        최저가·판매 개수·등급별 제안가 (원화 환산 포함)
//
// Discogs 약관(2025-05-27) 지키기:
//   - 6시간보다 오래된 데이터는 보여주지 않음 → 캐시 최대 6시간 (가격은 1시간)
//   - 가격 데이터는 비상업적 용도로만 → 광고·유료 기능과 함께 쓰지 말 것
//   - 앱 화면에 "Data provided by Discogs." 링크 표시 (응답의 discogsUrl 사용)
//
// 필요한 비밀 값: DISCOGS_TOKEN (운영자 Discogs 계정 → Settings → Developers)
import { admin, json } from "../_shared/supabase.ts";
import { mapSuggestions, searchQuery, toKrw, toSearchItem, type Suggestions } from "../_shared/pricing.ts";

const API = "https://api.discogs.com";
const USER_AGENT = "VinylPriceApp/0.1 +https://github.com/Leechoshin/Vinyl_Trade_APP";
const HOUR = 3600;

class HttpError extends Error {
  constructor(public status: number, message: string) {
    super(message);
  }
}

async function discogs(path: string) {
  const res = await fetch(`${API}${path}`, {
    headers: {
      "User-Agent": USER_AGENT,
      Authorization: `Discogs token=${Deno.env.get("DISCOGS_TOKEN")}`,
    },
  });
  if (res.status === 401) throw new HttpError(502, "Discogs 토큰(DISCOGS_TOKEN)이 없거나 틀렸어요. Supabase의 Edge Function Secrets를 확인해 주세요");
  if (res.status === 404) throw new HttpError(404, "Discogs 에서 찾을 수 없어요");
  if (res.status === 429) throw new HttpError(503, "잠시 요청이 많아요. 조금 뒤에 다시 시도해 주세요");
  if (!res.ok) throw new HttpError(502, `Discogs 오류 (${res.status})`);
  return await res.json();
}

/** 캐시에 있으면 그대로, 없거나 만료면 새로 받아 저장 */
async function cached<T>(key: string, ttlSeconds: number, load: () => Promise<T>): Promise<T> {
  const { data } = await admin.from("discogs_cache").select("body, expires_at").eq("key", key).maybeSingle();
  if (data && new Date(data.expires_at) > new Date()) return data.body as T;

  const body = await load();
  const now = new Date();
  await admin.from("discogs_cache").upsert({
    key,
    body,
    fetched_at: now.toISOString(),
    expires_at: new Date(now.getTime() + Math.min(ttlSeconds, 6 * HOUR) * 1000).toISOString(),
  });
  // 가끔 오래된 캐시 정리
  if (Math.random() < 0.02) await admin.rpc("purge_discogs_cache");
  return body;
}

async function fxRate(currency: string): Promise<{ rate: number; date: string } | null> {
  const { data } = await admin.rpc("latest_fx", { p_currency: currency });
  const row = Array.isArray(data) ? data[0] : null;
  return row ? { rate: Number(row.krw_per_unit), date: row.rate_date } : null;
}

const cleanName = (s: string) => s.replace(/\s*\(\d+\)$/, "").replace(/\*$/, "").trim();

async function search(q: string, page: number) {
  return cached(`search:${q.toLowerCase()}:${page}`, 6 * HOUR, async () => {
    const params = new URLSearchParams({ q, type: "release", format: "Vinyl", per_page: "20", page: String(page) });
    const r = await discogs(`/database/search?${params}`);
    return {
      page: r.pagination?.page ?? page,
      pages: r.pagination?.pages ?? 1,
      items: (r.results ?? []).map(toSearchItem),
    };
  });
}

async function release(id: number) {
  return cached(`release:${id}`, 6 * HOUR, async () => {
    // deno-lint-ignore no-explicit-any
    const r: any = await discogs(`/releases/${id}`);
    const artist = (r.artists ?? []).map((a: { name: string }) => cleanName(a.name)).join(", ");
    const images = (r.images ?? []) as { type: string; uri: string }[];
    images.sort((a, b) => (a.type === "primary" ? -1 : 0) - (b.type === "primary" ? -1 : 0));
    return {
      id: r.id,
      artist,
      title: r.title,
      year: r.year || null,
      country: r.country ?? null,
      labels: (r.labels ?? []).map((l: { name: string; catno: string }) => ({ name: cleanName(l.name), catno: l.catno })),
      formats: (r.formats ?? []).map((f: { name: string; descriptions?: string[] }) =>
        [f.name, ...(f.descriptions ?? [])].join(", ")
      ),
      tracklist: (r.tracklist ?? [])
        .filter((t: { type_?: string }) => (t.type_ ?? "track") === "track")
        .map((t: { position: string; title: string; duration: string }) => ({
          position: t.position, title: t.title, duration: t.duration || null,
        })),
      images: images.map((i) => i.uri).filter(Boolean),
      discogsUrl: r.uri ?? `https://www.discogs.com/release/${id}`,
      searchQuery: searchQuery(artist, r.title ?? ""),
    };
  });
}

async function prices(id: number) {
  return cached(`prices:${id}`, 1 * HOUR, async () => {
    const [stats, suggestions] = await Promise.all([
      discogs(`/marketplace/stats/${id}?curr_abbr=USD`),
      // 등급별 제안가는 운영자 계정의 판매자 설정이 필요할 수 있어 실패해도 넘어감
      discogs(`/marketplace/price_suggestions/${id}`).catch(() => null) as Promise<Suggestions | null>,
    ]);

    const krw = async (m?: { currency: string; value: number } | null) => {
      if (!m || typeof m.value !== "number") return null;
      const fx = await fxRate(m.currency);
      return { amount: m.value, currency: m.currency, krw: fx ? toKrw(m.value, fx.rate) : null };
    };

    const byGrade: Record<string, unknown> = {};
    if (suggestions) {
      const currency = Object.values(suggestions).find((v) => v?.currency)?.currency ?? "USD";
      const fx = await fxRate(currency);
      for (const [grade, amount] of Object.entries(mapSuggestions(suggestions))) {
        byGrade[grade] = amount == null ? null : { amount, currency, krw: fx ? toKrw(amount, fx.rate) : null };
      }
    }
    const usdFx = await fxRate("USD");

    return {
      lowest: await krw(stats.lowest_price),
      numForSale: stats.num_for_sale ?? 0,
      blockedFromSale: stats.blocked_from_sale ?? false,
      byGrade: suggestions ? byGrade : null,
      fx: usdFx ? { currency: "USD", krwPerUnit: usdFx.rate, date: usdFx.date } : null,
      fetchedAt: new Date().toISOString(),
      discogsUrl: `https://www.discogs.com/sell/release/${id}`,
    };
  });
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ error: "POST 만 지원해요" }, 405);
  try {
    const body = await req.json().catch(() => ({}));
    const id = Number(body.id);
    switch (body.action) {
      case "search": {
        const q = String(body.q ?? "").trim();
        if (q.length < 2 || q.length > 100) return json({ error: "검색어는 2~100자로 입력해 주세요" }, 400);
        const page = Math.min(Math.max(Number(body.page) || 1, 1), 10);
        return json(await search(q, page));
      }
      case "release":
        if (!Number.isInteger(id) || id <= 0) return json({ error: "잘못된 음반 ID" }, 400);
        return json(await release(id));
      case "prices":
        if (!Number.isInteger(id) || id <= 0) return json({ error: "잘못된 음반 ID" }, 400);
        return json(await prices(id));
      default:
        return json({ error: "action 은 search, release, prices 중 하나예요" }, 400);
    }
  } catch (e) {
    if (e instanceof HttpError) return json({ error: e.message }, e.status);
    console.error(e);
    return json({ error: "서버 오류가 났어요" }, 500);
  }
});
