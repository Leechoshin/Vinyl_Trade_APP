// 네이버 카페 검색 결과에서 중고나라 카페 판매글만 골라내는 순수 함수들 (테스트: naver_cafe.test.ts)

export type CafeItem = {
  title: string;
  link: string;
  description: string;
  cafename: string;
  cafeurl: string;
};

export type JoongnaPost = {
  title: string;
  link: string;
  snippet: string;
  /** 제목에 판매완료·거래완료 등이 있으면 true */
  done: boolean;
};

const JOONGNA_CAFE = "cafe.naver.com/joonggonara";

/** 검색 API가 붙이는 <b> 태그와 &amp; 같은 문자를 정리 */
export function cleanText(s: string): string {
  return s
    .replace(/<[^>]*>/g, "")
    .replace(/&quot;/g, '"')
    .replace(/&#39;|&apos;/g, "'")
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">")
    .replace(/&amp;/g, "&")
    .replace(/\s+/g, " ")
    .trim();
}

/** 사는 사람 글(삽니다·구해요·매입)인지 */
export function isBuyRequest(title: string): boolean {
  return /삽니다|구합니다|구해요|구매\s*원|구매합니다|매입|\[\s*구매\s*\]/.test(title);
}

export function isDone(title: string): boolean {
  return /(판매|거래)\s*완료|예약\s*완료|\[\s*완료\s*\]/.test(title);
}

/** 중고나라 카페 글만, 사는 글은 빼고, 판매 중인 글을 앞으로 */
export function pickJoongnaPosts(items: CafeItem[]): JoongnaPost[] {
  const posts = items
    .filter((i) => i.cafeurl.toLowerCase().includes(JOONGNA_CAFE) || i.link.toLowerCase().includes(JOONGNA_CAFE))
    .map((i) => {
      const title = cleanText(i.title);
      return { title, link: i.link, snippet: cleanText(i.description).slice(0, 120), done: isDone(title) };
    })
    .filter((p) => p.link.startsWith("https://") && !isBuyRequest(p.title));
  // 판매 중 먼저 (원래 순서는 유지)
  return [...posts.filter((p) => !p.done), ...posts.filter((p) => p.done)];
}
