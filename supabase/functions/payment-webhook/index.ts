// 결제 완료 웹훅.
// 앱은 결제창을 띄울 때 paymentId 와 customData = { offerId } 를 넘깁니다.
// 포트원이 이 함수로 웹훅을 보내면, 웹훅 내용을 믿지 않고 포트원 API로 결제를 다시 조회해
// 실제 결제 금액과 상태를 확인한 뒤에만 confirm_payment 를 호출합니다.
//
// TODO(출시 전): 포트원 웹훅 서명 검증(Webhook Secret) 추가.
import { admin, portone } from "../_shared/supabase.ts";

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("method not allowed", { status: 405 });

  const event = await req.json().catch(() => null);
  const paymentId: string | undefined = event?.data?.paymentId ?? event?.paymentId;
  if (!paymentId) return new Response("no paymentId", { status: 400 });

  const payment = await portone(`/payments/${encodeURIComponent(paymentId)}`);
  if (payment.status !== "PAID") {
    return new Response(`ignored: status ${payment.status}`, { status: 200 });
  }

  let offerId: string | undefined;
  try {
    offerId = JSON.parse(payment.customData ?? "{}").offerId;
  } catch { /* 아래에서 처리 */ }
  if (!offerId) return new Response("no offerId in customData", { status: 400 });

  const { data: orderId, error } = await admin.rpc("confirm_payment", {
    p_offer: offerId,
    p_payment_id: paymentId,
    p_amount: payment.amount?.total,
  });

  if (error) {
    // 기한 초과·금액 불일치 등: 받은 돈을 바로 돌려줌
    console.error("confirm_payment failed", paymentId, error.message);
    await portone(`/payments/${encodeURIComponent(paymentId)}/cancel`, {
      method: "POST",
      body: JSON.stringify({ reason: `자동 취소: ${error.message}`.slice(0, 200) }),
    });
    return new Response("payment cancelled: " + error.message, { status: 200 });
  }

  return Response.json({ orderId });
});
