// 국내 중고 매물 확인.
// 앱 → (POST { q }) → 이 함수 → 네이버 검색 API(카페글) → 중고나라 카페 글만 골라 돌려줌
//
// 왜 중고나라만? (2026-12 조사)
//   - 중고나라 카페는 네이버 카페라서, 네이버가 공식으로 허락한 "검색 API(카페글)"로 확인할 수 있어요.
//   - 당근·번개장터는 매물을 검색할 수 있는 공개 API가 없고, 자동 수집(크롤링)은 약관 위반 위험이 있어요.
//     그래서 앱에서는 그 사이트의 검색 결과 화면으로 바로 보내는 링크만 둡니다.
//
// 네이버 약관 지키기:
//   - 결과를 DB에 저장하지 않음 (요청할 때마다 그대로 전달만)
//   - 결과를 AI 학습·분석에 쓰지 않음, 제3자에게 넘기지 않음
//   - 글 제목을 누르면 원래 카페 글로 이동 (출처 = 중고나라 카페)
//   - 하루 호출 한도 25,000회
//
// 필요한 비밀 값: NAVER_API_CLIENT_ID, NAVER_API_CLIENT_SECRET
//   (네이버 클라우드 플랫폼 → NAVER API HUB → Application → 인증 정보)
// 비밀 값이 없으면 { configured: false } 를 돌려주고, 앱은 이 칸을 조용히 숨깁니다.
import { json } from "../_shared/supabase.ts";
import { pickJoongnaPosts, type CafeItem } from "../_shared/naver_cafe.ts";

const API = "https://naverapihub.apigw.ntruss.com/search/v1/cafearticle";

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ error: "POST 만 지원해요" }, 405);

  const id = Deno.env.get("NAVER_API_CLIENT_ID");
  const secret = Deno.env.get("NAVER_API_CLIENT_SECRET");
  if (!id || !secret) return json({ configured: false });

  const body = await req.json().catch(() => ({}));
  const q = String(body.q ?? "").trim();
  if (q.length < 2 || q.length > 100) return json({ error: "검색어는 2~100자로 입력해 주세요" }, 400);

  try {
    const url = `${API}?${new URLSearchParams({ query: q, display: "100", sort: "sim", format: "json" })}`;
    const res = await fetch(url, {
      headers: { "X-NCP-APIGW-API-KEY-ID": id, "X-NCP-APIGW-API-KEY": secret },
    });
    if (res.status === 401 || res.status === 403) {
      console.error("naver", res.status, await res.text());
      return json({ error: "네이버 API 키가 틀렸거나, 검색 API를 아직 신청하지 않았어요" }, 502);
    }
    if (res.status === 429) return json({ error: "오늘 네이버 검색 한도를 다 썼어요. 내일 다시 시도해 주세요" }, 503);
    if (!res.ok) {
      console.error("naver", res.status, await res.text());
      return json({ error: `네이버 검색 오류 (${res.status})` }, 502);
    }
    const data = await res.json();
    const posts = pickJoongnaPosts((data.items ?? []) as CafeItem[]);
    return json({
      configured: true,
      query: q,
      count: posts.length,
      onSale: posts.filter((p) => !p.done).length,
      posts: posts.slice(0, 10),
      source: "네이버 검색 API · 중고나라 카페",
    });
  } catch (e) {
    console.error(e);
    return json({ error: "서버 오류가 났어요" }, 500);
  }
});
