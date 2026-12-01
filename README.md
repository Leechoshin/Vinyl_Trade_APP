# 바이닐 경매 (LP 중고 경매 앱)

설계서 v1을 바탕으로 만든 첫 코드입니다. 안드로이드를 먼저 내고 같은 코드로 iOS도 냅니다.

## 구성

| 폴더 | 내용 |
| --- | --- |
| `supabase/migrations/` | 데이터베이스 구조와 거래 규칙 전부 (경매, 자동 입찰, 차순위 승계, 페널티, 결제 후 흐름, 환불·중재, 권한) |
| `supabase/functions/` | 서버 함수: 결제 확인 웹훅, 환불 실행, 푸시 발송 |
| `supabase/tests/` | 거래 규칙 자동 테스트 (51개) |
| `app/` | Flutter 앱: 로그인, 경매 목록, 경매 상세·입찰(실시간), 판매 등록, 내 거래(결제 대기·구매·판매), 환불 요청 |

규칙은 모두 서버(DB 함수)가 판단합니다. 앱은 보여주고 요청만 하므로, 앱을 고쳐도 규칙을 우회할 수 없습니다.

## 등급

판과 자켓에 각각 8단계: **M / NM / EX+ / EX / VG+ / VG / G / P**. M은 미개봉일 때만 고를 수 있습니다.

## 처음 실행하기

1. [Supabase](https://supabase.com)에서 프로젝트를 만듭니다 (리전: 서울).
2. Supabase CLI로 연결하고 DB를 만듭니다.
   ```
   supabase link --project-ref <프로젝트 ID>
   supabase db push
   ```
3. 서버 함수를 올리고 비밀 값을 넣습니다.
   ```
   supabase functions deploy payment-webhook --no-verify-jwt
   supabase functions deploy process-refunds
   supabase functions deploy send-push
   supabase secrets set PORTONE_API_SECRET=... FCM_SERVICE_ACCOUNT="$(cat service-account.json)"
   ```
4. 대시보드에서 설정합니다.
   - Database Webhooks: `notifications` INSERT → `send-push`
   - Cron: 5분마다 `process-refunds` 호출
   - 내 계정을 운영자로: `update profiles set is_admin = true where nickname = '내닉네임';`
5. 앱을 실행합니다 ([Flutter 설치](https://docs.flutter.dev/get-started/install) 필요).
   ```
   cd app
   flutter create . --platforms=android,ios --project-name vinyl_auction   # 처음 한 번 (android/ios 폴더 생성)
   flutter pub get
   flutter run --dart-define=SUPABASE_URL=https://xxxx.supabase.co --dart-define=SUPABASE_ANON_KEY=eyJ...
   ```

## 테스트

거래 규칙 테스트는 PostgreSQL 16만 있으면 돌릴 수 있습니다.
```
PGHOST=localhost PGUSER=postgres ./supabase/tests/run_tests.sh
```
앱 쪽 규칙 테스트: `cd app && flutter test`

## 아직 안 된 것 (다음 단계)

- **결제창**: 포트원 결제 SDK 연동. 서버 쪽 웹훅(`payment-webhook`)은 준비되어 있고, 앱의 "결제하기" 버튼은 아직 안내만 띄웁니다.
- **본인인증(PASS)**: 지금은 이메일 가입이며, 입찰하려면 `profiles.phone_verified`, `payment_method_registered`가 true여야 합니다. 개발 중에는 대시보드에서 직접 켜세요.
- **배송 완료 자동 확인**: 택배 조회 API 연동 전까지는 구매자가 "구매확정"을 누르거나, 운영자가 `mark_delivered`를 호출합니다.
- **관리자 웹 페이지**: 중재(`admin_decide_refund`)와 환불 실패 확인은 당분간 Supabase 대시보드에서 합니다.
- 공휴일 반영(발송 기한), 앱 안 채팅 화면, 거래 후기, 푸시 토큰 등록 코드.
- 포트원 API 경로와 응답 필드는 기억에 근거해 작성했으니 연동할 때 포트원 문서와 맞춰 보세요.

## 바꾸기 쉬운 값

| 값 | 위치 |
| --- | --- |
| 입찰 단위 표 | `bid_increment` (SQL), `app/lib/util/bid_rules.dart` |
| 신규 계정 입찰 한도 30만 원 | `bid_limit` |
| 결제 기한 24시간, 최대 3순위 | `offer_next` |
| 페널티 단계 | `apply_penalty` |
| 판매 수수료 5% | `orders.fee_rate` 기본값 |
| 검수 72시간, 판매자 응답 48시간 | `mark_delivered`, `request_refund` |
