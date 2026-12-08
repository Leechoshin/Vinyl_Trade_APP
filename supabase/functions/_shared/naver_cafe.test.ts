// 실행: node --experimental-strip-types --test supabase/functions/_shared/naver_cafe.test.ts
import { test } from "node:test";
import assert from "node:assert/strict";
import { cleanText, pickJoongnaPosts, type CafeItem } from "./naver_cafe.ts";

const item = (title: string, cafeurl = "https://cafe.naver.com/joonggonara", n = 1): CafeItem => ({
  title,
  link: `${cafeurl}/${n}`,
  description: "<b>Abbey Road</b> 상태 좋아요 &amp; 직거래",
  cafename: "중고나라",
  cafeurl,
});

test("태그와 특수문자를 정리한다", () => {
  assert.equal(cleanText("<b>Beatles</b> &quot;Abbey Road&quot; &amp; LP"), 'Beatles "Abbey Road" & LP');
});

test("중고나라 카페 글만 남기고, 사는 글은 뺀다", () => {
  const posts = pickJoongnaPosts([
    item("비틀즈 <b>Abbey Road</b> LP 팝니다", undefined, 1),
    item("Abbey Road LP 삽니다", undefined, 2),
    item("Abbey Road LP 판매", "https://cafe.naver.com/vinylcafe", 3),
    item("[매입] LP 고가 매입합니다", undefined, 4),
  ]);
  assert.deepEqual(posts.map((p) => p.link), ["https://cafe.naver.com/joonggonara/1"]);
  assert.equal(posts[0].title, "비틀즈 Abbey Road LP 팝니다");
  assert.equal(posts[0].snippet, "Abbey Road 상태 좋아요 & 직거래");
});

test("판매완료 글은 뒤로 보내고 표시한다", () => {
  const posts = pickJoongnaPosts([
    item("Abbey Road LP (판매완료)", undefined, 1),
    item("Abbey Road LP 판매해요", undefined, 2),
  ]);
  assert.deepEqual(posts.map((p) => [p.link.slice(-1), p.done]), [["2", false], ["1", true]]);
});
