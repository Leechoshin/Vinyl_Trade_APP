// notifications 테이블에 행이 생기면 FCM 으로 푸시를 보냅니다.
// 설정: Supabase 대시보드 → Database Webhooks → notifications INSERT → 이 함수.
// 환경변수 FCM_SERVICE_ACCOUNT 에 Firebase 서비스 계정 JSON 을 그대로 넣습니다.
// FCM 하나로 안드로이드와 iOS(APNs 연동) 모두 보냅니다.
import { admin } from "../_shared/supabase.ts";
import { GoogleAuth } from "npm:google-auth-library@9";

const sa = JSON.parse(Deno.env.get("FCM_SERVICE_ACCOUNT") ?? "{}");
const auth = new GoogleAuth({
  credentials: sa,
  scopes: ["https://www.googleapis.com/auth/firebase.messaging"],
});

Deno.serve(async (req) => {
  const { record } = await req.json(); // Database Webhook 형식: { type, table, record, ... }
  if (!record?.user_id) return new Response("no record", { status: 400 });

  const { data: tokens } = await admin
    .from("device_tokens").select("token").eq("user_id", record.user_id);
  if (!tokens?.length) return new Response("no device", { status: 200 });

  const accessToken = await auth.getAccessToken();
  const url = `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`;

  for (const { token } of tokens) {
    const res = await fetch(url, {
      method: "POST",
      headers: { Authorization: `Bearer ${accessToken}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        message: {
          token,
          notification: { title: record.title, body: record.body },
          data: Object.fromEntries(
            Object.entries({ kind: record.kind, ...record.data }).map(([k, v]) => [k, String(v)]),
          ),
        },
      }),
    });
    // 지워진 앱의 토큰은 정리
    if (res.status === 404 || res.status === 400) {
      await admin.from("device_tokens").delete().eq("token", token);
    }
  }
  return new Response("sent", { status: 200 });
});
