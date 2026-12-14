// 실행: node --experimental-strip-types --test supabase/functions/_shared/yes24.test.ts
import { test } from "node:test";
import assert from "node:assert/strict";
import { domesticLpCategories, mergeReleases, toDay, toNewReleases } from "./yes24.ts";

const item = (o: Record<string, unknown>) => ({
  itemId: 1,
  title: "아이유 - 정규 6집 [LP]",
  author: "아이유 (IU)",
  publisher: "EDAM",
  publishDate: "20261211",
  shopPrice: 45000,
  salePrice: 40500,
  cover: "https://image.yes24.com/goods/1/L",
  link: "https://www.yes24.com/product/goods/1",
  ...o,
});

test("국내 LP 분류 고르기", () => {
  const got = domesticLpCategories([
    { categoryId: "003001033001", categoryName: "가요 LP", categoryFullPath: "음반>LP(Vinyl) 전문관>가요 LP" },
    { categoryId: "003001033002", categoryName: "POP LP", categoryFullPath: "음반>LP(Vinyl) 전문관>POP LP" },
    { categoryId: "003001033007", categoryName: "국악/명상 LP", categoryFullPath: "음반>LP(Vinyl) 전문관>국악/명상 LP" },
    { categoryId: "003001001", categoryName: "가요", categoryFullPath: "음반>가요" },
    { categoryId: "003001033012", categoryName: "LP 악세서리", categoryFullPath: "음반>LP(Vinyl) 전문관>LP 악세서리" },
  ]);
  assert.deepEqual(got.map((c) => c.categoryId), ["003001033001", "003001033007"]);
});

test("발매일 읽기", () => {
  assert.equal(toDay("20261211"), "2026-12-11");
  assert.equal(toDay("2026-12-11"), "2026-12-11");
  assert.equal(toDay("2026.12.11"), "2026-12-11");
  assert.equal(toDay("2026-12-11T00:00:00"), "2026-12-11");
  assert.equal(toDay("202612"), null);
  assert.equal(toDay("20260230"), null);
  assert.equal(toDay(null), null);
});

test("정리: 정가·판매가·링크", () => {
  const [a] = toNewReleases([item({})], "가요 LP");
  assert.equal(a.id, "1");
  assert.equal(a.artist, "아이유 (IU)");
  assert.equal(a.date, "2026-12-11");
  assert.equal(a.priceStandard, 45000);
  assert.equal(a.priceSales, 40500);
  assert.equal(a.category, "가요 LP");
  assert.equal(a.link, "https://www.yes24.com/product/goods/1");
});

test("정리: 날짜 없는 것·중복은 빼고 새 발매일부터, 가격 0·글자 처리", () => {
  const out = toNewReleases([
    item({ itemId: 2, publishDate: "" }),
    item({ itemId: 3, publishDate: "20261201", shopPrice: "38,000", salePrice: 0 }),
    item({ itemId: 4, publishDate: "20261220" }),
    item({ itemId: 4, publishDate: "20261220" }),
  ]);
  assert.deepEqual(out.map((r) => r.id), ["4", "3"]);
  assert.equal(out[1].priceStandard, 38000);
  assert.equal(out[1].priceSales, null);
});

test("여러 분류 합치기", () => {
  const a = toNewReleases([item({ itemId: 1 }), item({ itemId: 2, publishDate: "20261212" })]);
  const b = toNewReleases([item({ itemId: 2, publishDate: "20261212" }), item({ itemId: 3, publishDate: "20261213" })]);
  assert.deepEqual(mergeReleases([a, b]).map((r) => r.id), ["3", "2", "1"]);
});
