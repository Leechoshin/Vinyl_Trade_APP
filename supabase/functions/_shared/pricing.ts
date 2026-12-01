// Discogs 응답을 앱이 쓰기 좋은 모양으로 바꾸는 순수 함수들 (Deno/Node 어디서나 실행 가능, 테스트 대상)

export type Grade = "M" | "NM" | "EX+" | "EX" | "VG+" | "VG" | "G" | "P";
export const GRADES: Grade[] = ["M", "NM", "EX+", "EX", "VG+", "VG", "G", "P"];

// Discogs 가격 제안의 등급 이름
const D = {
  M: "Mint (M)",
  NM: "Near Mint (NM or M-)",
  VGP: "Very Good Plus (VG+)",
  VG: "Very Good (VG)",
  GP: "Good Plus (G+)",
  G: "Good (G)",
  F: "Fair (F)",
  P: "Poor (P)",
} as const;

// 우리 등급 → 평균 낼 Discogs 등급들 (설계서 2장 대응표, 검토 필요)
export const GRADE_MAP: Record<Grade, string[]> = {
  "M": [D.M],
  "NM": [D.NM],
  "EX+": [D.NM, D.VGP],
  "EX": [D.VGP],
  "VG+": [D.VGP, D.VG],
  "VG": [D.VG],
  "G": [D.GP, D.G],
  "P": [D.F, D.P],
};

export type Money = { currency: string; value: number };
export type Suggestions = Record<string, Money | undefined>;

/** 달러 등 외화를 원화로 (100원 단위 반올림) */
export function toKrw(amount: number, krwPerUnit: number): number {
  return Math.round((amount * krwPerUnit) / 100) * 100;
}

/** Discogs 가격 제안을 우리 8단계 등급으로. 값이 없는 등급은 null. */
export function mapSuggestions(s: Suggestions): Record<Grade, number | null> {
  const out = {} as Record<Grade, number | null>;
  for (const g of GRADES) {
    const vals = GRADE_MAP[g].map((k) => s[k]?.value).filter((v): v is number => typeof v === "number" && v > 0);
    out[g] = vals.length === GRADE_MAP[g].length ? round2(vals.reduce((a, b) => a + b, 0) / vals.length) : null;
  }
  return out;
}

/** Discogs 검색 결과 한 줄을 앱용으로 */
export type SearchItem = {
  id: number;
  artist: string;
  title: string;
  year: string | null;
  country: string | null;
  label: string | null;
  catno: string | null;
  formats: string[];
  thumb: string | null;
  cover: string | null;
};

// deno-lint-ignore no-explicit-any
export function toSearchItem(r: any): SearchItem {
  // Discogs 검색 결과 title 은 "아티스트 - 앨범명" 형태
  const full: string = r.title ?? "";
  const idx = full.indexOf(" - ");
  return {
    id: r.id,
    artist: idx >= 0 ? full.slice(0, idx) : "",
    title: idx >= 0 ? full.slice(idx + 3) : full,
    year: r.year ? String(r.year) : null,
    country: r.country ?? null,
    label: Array.isArray(r.label) && r.label.length ? r.label[0] : null,
    catno: r.catno && r.catno !== "none" ? r.catno : null,
    formats: Array.isArray(r.format) ? r.format : [],
    thumb: r.thumb || null,
    cover: r.cover_image || null,
  };
}

/** 판매처 검색어: "아티스트 앨범명 LP" (Discogs 의 "Artist (2)" 같은 번호 제거) */
export function searchQuery(artist: string, title: string): string {
  const clean = (s: string) => s.replace(/\s*\(\d+\)$/, "").replace(/\*$/, "").trim();
  return `${clean(artist)} ${clean(title)} LP`.replace(/\s+/g, " ").trim();
}

function round2(n: number) {
  return Math.round(n * 100) / 100;
}
