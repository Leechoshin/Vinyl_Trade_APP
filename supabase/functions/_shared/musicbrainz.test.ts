// 실행: node --experimental-strip-types --test supabase/functions/_shared/musicbrainz.test.ts
import { test } from "node:test";
import assert from "node:assert/strict";
import { cacheSeconds, dayQuery, isDay, toNewReleases } from "./musicbrainz.ts";

const rel = (o: Record<string, unknown>) => ({
  id: "r1",
  title: "Album",
  status: "Official",
  date: "2026-12-11",
  country: "US",
  "artist-credit": [{ name: "Artist", artist: { name: "Artist" } }],
  "release-group": { id: "g1", "primary-type": "Album" },
  "label-info": [{ "catalog-number": "ABC-1", label: { name: "Label" } }],
  media: [{ format: '12" Vinyl' }],
  ...o,
});

test("날짜 확인", () => {
  assert.equal(isDay("2026-12-11"), true);
  assert.equal(isDay("2026-02-30"), false);
  assert.equal(isDay("2026-12"), false);
  assert.equal(isDay("2026-12-11 OR x"), false);
});

test("검색 질의", () => {
  assert.equal(dayQuery("2026-12-11"), "date:2026-12-11 AND format:vinyl");
  assert.equal(dayQuery("2026-12-11", "KR"), "date:2026-12-11 AND format:vinyl AND country:KR");
});

test("정리: 기본 정보", () => {
  const [a] = toNewReleases("2026-12-11", [rel({})]);
  assert.equal(a.artist, "Artist");
  assert.equal(a.title, "Album");
  assert.equal(a.type, "Album");
  assert.deepEqual(a.countries, ["US"]);
  assert.equal(a.label, "Label");
  assert.equal(a.catno, "ABC-1");
  assert.deepEqual(a.formats, ['12" Vinyl']);
  assert.equal(a.cover, "https://coverartarchive.org/release/r1/front-250");
  assert.equal(a.searchQuery, "Artist Album");
});

test("정리: 여러 아티스트 이름 잇기", () => {
  const [a] = toNewReleases("2026-12-11", [
    rel({ "artist-credit": [{ name: "A", joinphrase: " & " }, { name: "B" }] }),
  ]);
  assert.equal(a.artist, "A & B");
});

test("정리: 날짜 다름·해적판·7인치만·CD는 뺌", () => {
  const out = toNewReleases("2026-12-11", [
    rel({ id: "x1", date: "2026-12" }),
    rel({ id: "x2", status: "Bootleg", "release-group": { id: "g2" } }),
    rel({ id: "x3", media: [{ format: '7" Vinyl' }], "release-group": { id: "g3" } }),
    rel({ id: "x4", media: [{ format: "CD" }], "release-group": { id: "g4" } }),
    rel({ id: "ok", media: [{ format: '7" Vinyl' }, { format: '12" Vinyl' }], "release-group": { id: "g5" } }),
  ]);
  assert.deepEqual(out.map((r) => r.id), ["ok"]);
});

test("정리: 같은 앨범 여러 판은 하나로, 나라·형식은 합침", () => {
  const out = toNewReleases("2026-12-11", [
    rel({ id: "a", country: "US", media: [{ format: '12" Vinyl' }, { format: '12" Vinyl' }] }),
    rel({ id: "b", country: "GB" }),
  ]);
  assert.equal(out.length, 1);
  assert.equal(out[0].id, "a");
  assert.deepEqual(out[0].countries, ["US", "GB"]);
  assert.deepEqual(out[0].formats, ['12" Vinyl x2', '12" Vinyl']);
});

test("정리: 아티스트 이름 순", () => {
  const out = toNewReleases("2026-12-11", [
    rel({ id: "z", "artist-credit": [{ name: "zeta" }], "release-group": { id: "gz" } }),
    rel({ id: "a", "artist-credit": [{ name: "Alpha" }], "release-group": { id: "ga" } }),
  ]);
  assert.deepEqual(out.map((r) => r.id), ["a", "z"]);
});

test("캐시 시간", () => {
  assert.equal(cacheSeconds("2026-12-14", "2026-12-14"), 3 * 3600);
  assert.equal(cacheSeconds("2026-12-13", "2026-12-14"), 3 * 3600);
  assert.equal(cacheSeconds("2026-12-01", "2026-12-14"), 24 * 3600);
});
