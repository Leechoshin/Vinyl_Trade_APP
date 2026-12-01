// 환불 대기열(payment_refunds)을 꺼내 포트원 결제 취소 API를 호출합니다.
// Supabase 대시보드에서 5분마다 실행되도록 예약하세요 (Cron → Edge Function).
import { admin, portone } from "../_shared/supabase.ts";

Deno.serve(async () => {
  const { data: jobs, error } = await admin
    .from("payment_refunds")
    .select("*")
    .eq("status", "pending")
    .order("id")
    .limit(20);
  if (error) return new Response(error.message, { status: 500 });

  const results = [];
  for (const job of jobs ?? []) {
    try {
      await portone(`/payments/${encodeURIComponent(job.payment_id)}/cancel`, {
        method: "POST",
        body: JSON.stringify({ amount: job.amount, reason: job.reason }),
      });
      await admin.from("payment_refunds")
        .update({ status: "done", done_at: new Date().toISOString() }).eq("id", job.id);
      results.push({ id: job.id, ok: true });
    } catch (e) {
      // 실패하면 failed 로 두고 운영자가 관리자 화면에서 확인
      await admin.from("payment_refunds")
        .update({ status: "failed", last_error: String(e) }).eq("id", job.id);
      results.push({ id: job.id, ok: false, error: String(e) });
    }
  }
  return Response.json(results);
});
