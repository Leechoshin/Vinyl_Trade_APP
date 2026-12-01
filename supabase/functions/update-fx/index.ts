// 하루 한 번 환율을 받아 fx_rates 에 저장합니다.
// Supabase 대시보드 → Cron 에서 평일 오전 11시 30분(한국 시간)쯤 이 함수를 부르도록 예약하세요.
//
// 출처: 한국수출입은행 현재환율 오픈 API (키 신청 필요).
// 주소와 응답 필드(cur_unit, deal_bas_r)는 기억에 근거한 것이라 신청 후 문서로 확인할 것.
// 주말·공휴일·발표 전에는 빈 배열이 오며, 그때는 이전 환율을 계속 씁니다.
// 비밀 값: KOREAEXIM_API_KEY
import { admin, json } from "../_shared/supabase.ts";

const WANTED = ["USD", "EUR", "GBP", "JPY", "CAD", "AUD"];

Deno.serve(async () => {
  const kst = new Date(Date.now() + 9 * 3600 * 1000).toISOString().slice(0, 10);
  const url = new URL("https://www.koreaexim.go.kr/site/program/financial/exchangeJSON");
  url.searchParams.set("authkey", Deno.env.get("KOREAEXIM_API_KEY") ?? "");
  url.searchParams.set("searchdate", kst.replaceAll("-", ""));
  url.searchParams.set("data", "AP01");

  const res = await fetch(url);
  if (!res.ok) return json({ error: `환율 API 오류 ${res.status}` }, 502);
  const rows = (await res.json()) as { cur_unit: string; deal_bas_r: string }[];
  if (!Array.isArray(rows) || rows.length === 0) return json({ saved: 0, note: "오늘 환율 없음 (주말·공휴일·발표 전)" });

  const records = [];
  for (const r of rows) {
    // "JPY(100)" 처럼 100단위로 오는 통화는 1단위로 환산
    const m = /^([A-Z]{3})(?:\((\d+)\))?$/.exec(r.cur_unit ?? "");
    if (!m || !WANTED.includes(m[1])) continue;
    const per = Number(m[2] ?? 1);
    const rate = Number(String(r.deal_bas_r).replaceAll(",", "")) / per;
    if (rate > 0) records.push({ currency: m[1], rate_date: kst, krw_per_unit: rate, source: "koreaexim" });
  }
  const { error } = await admin.from("fx_rates").upsert(records);
  if (error) return json({ error: error.message }, 500);
  return json({ saved: records.length, date: kst });
});
