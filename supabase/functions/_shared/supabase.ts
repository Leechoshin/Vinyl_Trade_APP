// 서버 전용 Supabase 클라이언트 (service_role 키 사용: RLS 무시, 앱에 절대 넣지 말 것)
import { createClient } from "npm:@supabase/supabase-js@2";

export const admin = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  { auth: { persistSession: false } },
);

// 포트원 V2 REST API. 엔드포인트와 응답 형식은 포트원 문서로 다시 확인할 것.
const PORTONE_API = "https://api.portone.io";

export async function portone(path: string, init: RequestInit = {}) {
  const res = await fetch(`${PORTONE_API}${path}`, {
    ...init,
    headers: {
      "Content-Type": "application/json",
      Authorization: `PortOne ${Deno.env.get("PORTONE_API_SECRET")}`,
      ...(init.headers ?? {}),
    },
  });
  const body = await res.json().catch(() => ({}));
  if (!res.ok) throw new Error(`PortOne ${res.status}: ${JSON.stringify(body)}`);
  return body;
}
