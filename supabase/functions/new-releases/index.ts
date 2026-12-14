// 새로 발매한 LP (국내 발매, 예스24 Developers OpenAPI) 프록시 + 캐시.
// 앱 → (POST {}) → 이 함수 → 예스24 신상품 API (가요 LP, 국악 LP 분류)
//   응답: { items: [...], fetchedAt }  국내 LP 신보 (발매일 새것부터)
//         각 항목에 정가(priceStandard)·예스24 판매가(priceSales)·예스24 상품 링크
//
// 예스24 이용약관 지키기:
//   - 앱 화면에 "예스24" 출처 표시 + 상품 상세페이지 링크 (앱에서 처리)
//   - 캐시는 잠깐만, 가격은 최신으로 → 1시간 캐시
//
// 필요한 비밀 값: YES24_API_KEY (developers.yes24.com 에서 무료·즉시 발급)
// 선택: YES24_LP_CATEGORY_IDS = "분류번호,분류번호"  (자동으로 찾은 분류가 틀렸을 때만)
import { admin, json } from "../_shared/supabase.ts";
import { type Category, domesticLpCategories, mergeReleases, toNewReleases } from "../_shared/yes24.ts";

const API = "https://apis.yes24.com/v1";
const PAGE_SIZE = 100;
const HOUR = 3600;

class HttpError extends Error {
  constructor(public status: number, message: string) {
    super(message);
  }
}

// deno-lint-ignore no-explicit-any
async function yes24(path: string, params: Record<string, string> = {}): Promise<any> {
  const key = Deno.env.get("YES24_API_KEY");
  if (!key) throw new HttpError(502, "예스24 키(YES24_API_KEY)가 없어요. Supabase의 Edge Function Secrets에 넣어 주세요");
  const res = await fetch(`${API}${path}?${new URLSearchParams(params)}`, {
    headers: { "X-Api-Key": key, Accept: "application/json" },
  });
  const body = await res.json().catch(() => null);
  if (res.status === 401) throw new HttpError(502, "예스24 키(YES24_API_KEY)가 틀렸어요. Supabase의 Edge Function Secrets를 확인해 주세요");
  if (res.status === 404 || body?.errorCode === "NEW_001") return null; // 결과 없음
  if (res.status === 429) throw new HttpError(503, "예스24 요청 한도에 걸렸어요. 조금 뒤에 다시 시도해 주세요");
  if (!res.ok || body?.success === false) {
    throw new HttpError(502, `예스24 오류 (${body?.errorCode ?? res.status}${body?.message ? `: ${body.message}` : ""})`);
  }
  return body?.data ?? body;
}

/** data 안의 목록 꺼내기 (items / data / list 중 있는 것) */
// deno-lint-ignore no-explicit-any
const listOf = (d: any): any[] => (Array.isArray(d) ? d : d?.items ?? d?.data ?? d?.list ?? []);

async function cached<T>(key: string, ttlSeconds: number, load: () => Promise<T>): Promise<T> {
  const { data } = await admin.from("release_feed_cache").select("body, expires_at").eq("key", key).maybeSingle();
  if (data && new Date(data.expires_at) > new Date()) return data.body as T;
  const body = await load();
  const now = new Date();
  await admin.from("release_feed_cache").upsert({
    key,
    body,
    fetched_at: now.toISOString(),
    expires_at: new Date(now.getTime() + ttlSeconds * 1000).toISOString(),
  });
  if (Math.random() < 0.05) await admin.rpc("purge_release_feed_cache");
  return body;
}

/** 국내 LP 분류: 비밀 값으로 정해 두었으면 그것, 아니면 예스24 분류 목록에서 찾기 (하루 캐시) */
async function categories(): Promise<Category[]> {
  const fixed = Deno.env.get("YES24_LP_CATEGORY_IDS");
  if (fixed) {
    return fixed.split(",").map((s) => s.trim()).filter(Boolean).map((categoryId) => ({ categoryId }));
  }
  return cached("yes24:lp-categories", 24 * HOUR, async () => {
    const found = domesticLpCategories(listOf(await yes24("/category/list")));
    if (found.length === 0) {
      throw new HttpError(502, "예스24에서 국내 LP 분류를 찾지 못했어요. YES24_LP_CATEGORY_IDS 비밀 값으로 분류 번호를 넣어 주세요");
    }
    return found.map(({ categoryId, categoryName }) => ({ categoryId, categoryName }));
  });
}

async function load() {
  const lists = [];
  for (const c of await categories()) {
    const data = await yes24("/category/newproduct", { categoryId: c.categoryId, pageSize: String(PAGE_SIZE), page: "1" });
    lists.push(toNewReleases(listOf(data), c.categoryName ?? null));
  }
  return { items: mergeReleases(lists), fetchedAt: new Date().toISOString() };
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ error: "POST 만 지원해요" }, 405);
  try {
    return json(await cached("yes24:new-lp:kr", 1 * HOUR, load));
  } catch (e) {
    if (e instanceof HttpError) return json({ error: e.message }, e.status);
    console.error(e);
    return json({ error: "서버 오류가 났어요" }, 500);
  }
});
