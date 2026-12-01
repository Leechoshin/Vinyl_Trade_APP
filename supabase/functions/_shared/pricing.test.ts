// 실행: node --experimental-strip-types --test supabase/functions/_shared/pricing.test.ts
import { test } from "node:test";
import assert from "node:assert/strict";
import { mapSuggestions, searchQuery, toKrw, toSearchItem } from "./pricing.ts";

const usd = (value: number) => ({ currency: "USD", value });

test("Discogs 가격 제안을 8단계 등급으로 바꾼다", () => {
  const m = mapSuggestions({
    "Mint (M)": usd(40),
    "Near Mint (NM or M-)": usd(30),
    "Very Good Plus (VG+)": usd(20),
    "Very Good (VG)": usd(10),
    "Good Plus (G+)": usd(6),
    "Good (G)": usd(4),
    "Fair (F)": usd(2),
    "Poor (P)": usd(1),
  });
  assert.deepEqual(m, { "M": 40, "NM": 30, "EX+": 25, "EX": 20, "VG+": 15, "VG": 10, "G": 5, "P": 1.5 });
});

test("값이 빠진 등급은 null", () => {
  const m = mapSuggestions({ "Near Mint (NM or M-)": usd(30) });
  assert.equal(m["NM"], 30);
  assert.equal(m["EX+"], null); // VG+ 가 없으니 평균을 낼 수 없음
  assert.equal(m["M"], null);
});

test("원화 환산은 100원 단위", () => {
  assert.equal(toKrw(25.99, 1391.2), 36200);
  assert.equal(toKrw(0, 1391.2), 0);
});

test("검색 결과 제목을 아티스트와 앨범명으로 나눈다", () => {
  const item = toSearchItem({
    id: 1, title: "Miles Davis - Kind Of Blue", year: 1959, country: "US",
    label: ["Columbia", "Columbia"], catno: "CL 1355", format: ["Vinyl", "LP", "Album", "Mono"],
    thumb: "t.jpg", cover_image: "c.jpg",
  });
  assert.equal(item.artist, "Miles Davis");
  assert.equal(item.title, "Kind Of Blue");
  assert.equal(item.year, "1959");
  assert.equal(item.label, "Columbia");
});

test("판매처 검색어에서 Discogs 동명이인 번호를 뗀다", () => {
  assert.equal(searchQuery("Nirvana (2)", "Nevermind"), "Nirvana Nevermind LP");
  assert.equal(searchQuery("아이유", "Love poem"), "아이유 Love poem LP");
});
