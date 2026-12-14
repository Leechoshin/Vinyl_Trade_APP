// 예스24 Developers OpenAPI 로 국내 LP 신보 정리 (new-releases 함수에서 사용, 테스트하기 쉽게 분리)
// 이용약관: 앱 화면에 예스24 출처 표시 + 상품 상세페이지 링크 필수, 캐시는 잠깐만(가격은 최신으로 유지).

export type NewRelease = {
  id: string; // 예스24 상품 번호
  artist: string;
  title: string;
  date: string; // 발매일 YYYY-MM-DD
  label: string | null; // 발매사
  category: string | null; // 예: 가요 LP
  priceStandard: number | null; // 정가 (원)
  priceSales: number | null; // 예스24 판매가 (원)
  cover: string | null;
  link: string; // 예스24 상품 페이지
};

export type Category = { categoryId: string; categoryName?: string; categoryFullPath?: string };

// deno-lint-ignore no-explicit-any
type Json = any;

/**
 * 예스24 분류 목록에서 국내 LP 분류 고르기: 경로에 LP 가 있고 가요·국악이 있는 것.
 * (LP 전문관 > 가요 LP, 국악/명상 LP)
 */
export function domesticLpCategories(list: Category[]): Category[] {
  return (list ?? []).filter((c) => {
    const path = `${c.categoryFullPath ?? ""} ${c.categoryName ?? ""}`;
    return /LP/i.test(path) && /가요|국악/.test(c.categoryName ?? path) && !/악세서리|액세서리/.test(path);
  });
}

/** "20261211", "2026-12-11", "2026.12.11", "2026-12-11T..." → "2026-12-11" (일까지 없으면 null) */
export function toDay(s: unknown): string | null {
  if (typeof s !== "string") return null;
  const m = s.match(/^(\d{4})[-./]?(\d{2})[-./]?(\d{2})/);
  if (!m) return null;
  const day = `${m[1]}-${m[2]}-${m[3]}`;
  const d = new Date(`${day}T00:00:00Z`);
  return !isNaN(d.getTime()) && d.toISOString().slice(0, 10) === day ? day : null;
}

const won = (n: unknown) => {
  const v = typeof n === "string" ? Number(n.replace(/,/g, "")) : n;
  return typeof v === "number" && isFinite(v) && v > 0 ? Math.round(v) : null;
};

/** 예스24 신상품 목록(items) → 앱에 보낼 목록 (발매일 새것부터, 중복 제거) */
export function toNewReleases(items: Json[], category: string | null = null): NewRelease[] {
  const seen = new Set<string>();
  const out: NewRelease[] = [];
  for (const it of items ?? []) {
    const id = String(it?.itemId ?? "");
    const title = String(it?.title ?? "").trim();
    const date = toDay(it?.publishDate);
    if (!id || seen.has(id) || !title || !date) continue;
    seen.add(id);
    out.push({
      id,
      artist: String(it.author ?? "").trim(),
      title,
      date,
      label: it.publisher ? String(it.publisher).trim() : null,
      category,
      priceStandard: won(it.shopPrice),
      priceSales: won(it.salePrice),
      cover: typeof it.cover === "string" && it.cover ? it.cover.replace(/^http:/, "https:") : null,
      link: typeof it.link === "string" && it.link
        ? it.link.replace(/^http:/, "https:")
        : `https://www.yes24.com/product/goods/${id}`,
    });
  }
  return out.sort((a, b) => b.date.localeCompare(a.date) || a.artist.localeCompare(b.artist));
}

/** 여러 분류 결과 합치기 (같은 상품은 하나만) */
export function mergeReleases(lists: NewRelease[][]): NewRelease[] {
  const byId = new Map<string, NewRelease>();
  for (const list of lists) for (const r of list) if (!byId.has(r.id)) byId.set(r.id, r);
  return [...byId.values()].sort((a, b) => b.date.localeCompare(a.date) || a.artist.localeCompare(b.artist));
}
