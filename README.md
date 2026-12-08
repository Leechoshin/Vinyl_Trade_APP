# Vinyl_Trade_APP · LP 시세

[앨범을 검색하면 그 LP의 **시세**와 **지금 파는 곳**을 한 화면에 보여 주는 무료 앱]

앱 안에서 결제나 거래는 하지 않습니다.
## 기능

- **검색**: Discogs 데이터베이스에서 LP 발매반만 검색 (같은 앨범도 국가·연도·레이블별로)
- **해외 시세**: Discogs 현재 최저가, 판매 개수, 등급별 제안가 → 원화로 환산
- **국내 거래가**: 사용자가 남긴 최근 90일 거래가의 등급별 중간값 (3건 이상일 때, 이상치 제외)
- **지금 파는 곳**: Discogs, eBay, 번개장터, 당근, 중고나라, 네이버쇼핑의 검색 결과로 바로가기 (크롤링 없음)
- **중고나라 카페 매물**: 네이버 공식 검색 API로 중고나라 카페에 이 음반 판매글이 있는지 확인하고, 글을 누르면 카페로 이동 (네이버 API 키를 넣었을 때만 보임)
- **최근 본 음반**: 폰에만 저장

등급은 판 기준 8단계: **M / NM / EX+ / EX / VG+ / VG / G / P**.

## 구성

| 폴더 | 내용 |
| --- | --- |
| `supabase/migrations/` | DB: 판매처 목록, 거래가와 신고, 시세 요약 함수, Discogs 캐시, 환율, 권한(RLS) |
| `supabase/functions/discogs/` | Discogs 프록시: 검색·발매반·시세, 캐시, 원화 환산. Discogs 토큰은 여기에만 있음 |
| `supabase/functions/used-market/` | 중고나라 카페 판매글 확인 (네이버 검색 API 카페글). 결과는 저장하지 않음 |
| `supabase/functions/update-fx/` | 하루 한 번 환율 저장 (한국수출입은행 API) |
| `supabase/tests/` | DB 테스트 19개 |
| `supabase/functions/_shared/pricing.test.ts` | 등급 대응·원화 환산 테스트 5개 |
| `app/` | Flutter 앱: 검색, 음반 상세, 거래가 남기기, 로그인 |

## Discogs 약관 (꼭 지킬 것)

[Discogs API 이용약관](https://support.discogs.com/hc/en-us/articles/360009334593)에서 가격·판매 기록은 "제한 데이터"입니다.

- **비상업적으로만** 쓸 수 있습니다. 광고나 유료 기능을 붙이기 전에 Discogs에 서면 허락을 받으세요.
- 6시간보다 오래된 데이터는 보여 주면 안 됩니다. 캐시는 DB 제약으로 6시간을 넘을 수 없게 막아 두었습니다.
- 앱의 Discogs 데이터 옆에는 "Data provided by Discogs." 링크를, 화면 아래에는 제휴 아님 문구를 넣어 두었습니다. 지우지 마세요.

## 당근·번개장터·중고나라 (왜 일부만 매물 확인이 되나요?)

| 사이트 | 앱에서 하는 일 | 이유 |
| --- | --- | --- |
| 중고나라 카페 (네이버 카페) | 판매글 개수와 제목을 보여 주고, 누르면 카페 글로 이동 | 네이버가 공식 검색 API(카페글)를 제공함 |
| 중고나라 앱/웹 (web.joongna.com) | 검색 결과 화면으로 바로가기 | 공개 검색 API 없음 |
| 당근 | 검색 결과 화면으로 바로가기 | 공개 검색 API 없음. 자동 수집(크롤링)은 약관 위반·법적 위험 |
| 번개장터 | 검색 결과 화면으로 바로가기 | 판매자용 API만 있고 검색 API는 공개되지 않음. 크롤링은 위와 같은 위험 |

네이버 검색 API 약관상 결과를 **저장하거나 AI에 쓰거나 남에게 넘기면 안 됩니다**. `used-market` 함수는 요청할 때마다 받아서 그대로 전달만 합니다. 하루 25,000회까지 부를 수 있습니다.

## 처음 실행하기

### 1. 서버 (Supabase)
1. [supabase.com](https://supabase.com)에서 프로젝트를 만듭니다 (리전: Seoul).
2. **SQL Editor**에 `supabase/migrations/20261201100001_price_app.sql`을 붙여 넣고 Run.
3. 서버 함수 올리기 ([Supabase CLI](https://supabase.com/docs/guides/cli) 필요):
   ```
   supabase link --project-ref <프로젝트 ID>
   supabase functions deploy discogs --no-verify-jwt
   supabase functions deploy update-fx
   supabase secrets set DISCOGS_TOKEN=<Discogs 토큰> KOREAEXIM_API_KEY=<환율 API 키>
   ```
   - `discogs` 함수는 로그인 없이 검색해야 하므로 `--no-verify-jwt`로 올립니다. 이게 없으면 새 Publishable 키로는 401이 납니다.
   - 비밀 값은 대시보드의 **Edge Functions → Secrets**에서 넣어도 됩니다.
   - Discogs 토큰: Discogs 계정 → Settings → Developers → Generate token
   - 환율 API 키: 한국수출입은행 오픈 API에서 신청
4. (선택) 중고나라 카페 매물 확인 켜기. 안 하면 앱에서 이 칸만 안 보입니다.
   1. [네이버 클라우드 플랫폼](https://www.ncloud.com)에 가입합니다. 무료로 쓰더라도 결제 카드 등록이 필요합니다.
   2. 콘솔 → 메뉴 → All Services → Application Services → **NAVER API HUB** → Subscription에서 이용 신청·약관 동의.
   3. **Application** → 앱 등록 → API에서 **검색**을 고릅니다.
   4. 앱의 **인증 정보** 버튼에서 Client ID와 Client Secret을 복사합니다.
   5. 함수를 올리고 비밀 값을 넣습니다:
      ```
      supabase functions deploy used-market --no-verify-jwt
      supabase secrets set NAVER_API_CLIENT_ID=<Client ID> NAVER_API_CLIENT_SECRET=<Client Secret>
      ```
   - 예전 developers.naver.com 키는 여기에 쓸 수 없습니다 (NAVER API HUB 키가 따로 있음).
   - 2026년 12월 기준 한시적 무료이며, 유료로 바뀌면 미리 공지된다고 합니다.
5. **Integrations → Cron**에서 평일 11:30(한국 시간)에 `update-fx` 함수를 부르도록 예약합니다. 키가 없으면 SQL Editor에서 직접 넣어도 됩니다:
   ```sql
   insert into fx_rates values ('USD', current_date, 1390, 'manual');
   ```
6. **Authentication → Providers → Email**: 테스트 중에는 "Confirm email"을 꺼 두면 편합니다.

### 2. 앱 (Flutter)
Flutter 3.47 이상이 필요합니다 (`material_ui` 패키지 사용).
```
cd app
flutter create . --platforms=android,ios --project-name vinyl_price   # 처음 한 번
flutter pub get
dart run tool/set_app_name.dart        # 처음 한 번. 앱 이름을 '컬렉팅바이닐'로 + 인터넷 권한
dart run flutter_launcher_icons        # 처음 한 번. LP 모양 앱 아이콘
dart run flutter_native_splash:create  # 처음 한 번. 앱을 누르자마자 보이는 시작 화면
copy env.example.json env.json    # 처음 한 번. env.json 에 프로젝트 URL 과 Publishable 키를 적습니다
flutter run --dart-define-from-file=env.json
```
앱 아이콘과 시작 화면 그림은 `app/assets/branding/`에 있습니다. 그림을 바꾼 뒤 위의 아이콘·시작 화면 명령을 다시 실행하세요. 시작 애니메이션은 `app/lib/screens/splash_screen.dart`입니다.

URL과 키는 Supabase 대시보드의 **Project Settings → API Keys**(Publishable key)와 **Data API**(Project URL)에 있습니다. `env.json`은 git에 올라가지 않습니다.
출시(release) 빌드에는 `android/app/src/main/AndroidManifest.xml`에 아래가 있어야 합니다. `dart run tool/set_app_name.dart`가 자동으로 넣어 줍니다.
```xml
<uses-permission android:name="android.permission.INTERNET"/>
<queries>
  <intent>
    <action android:name="android.intent.action.VIEW" />
    <data android:scheme="https" />
  </intent>
</queries>
```

## 테스트

```
PGHOST=localhost PGUSER=postgres ./supabase/tests/run_tests.sh          # DB (PostgreSQL 16)
node --experimental-strip-types --test supabase/functions/_shared/pricing.test.ts   # 가격 계산 (Node 22)
node --experimental-strip-types --test supabase/functions/_shared/naver_cafe.test.ts  # 중고나라 글 고르기
cd app && flutter test                                                  # 앱
```

## 확인이 필요한 것

- 앱 코드는 작성 환경에 Flutter가 없어 아직 컴파일해 보지 못했습니다. `flutter analyze`로 먼저 확인하세요.
- Discogs 등급별 제안가(`/marketplace/price_suggestions`)는 운영자 Discogs 계정의 판매자 설정이 필요할 수 있습니다. 실패하면 앱은 최저가만 보여 줍니다.
- 판매처 링크 주소와 환율 API 형식은 기억에 근거해 작성했습니다. 출시 전에 하나씩 눌러 보세요. 주소가 바뀌면 `link_sites` 표만 고치면 됩니다.
- 등급 대응(EX+ = NM과 VG+의 중간 등)은 제안이며 검토가 필요합니다. `supabase/functions/_shared/pricing.ts`의 `GRADE_MAP`에서 바꿉니다.

## 다음 단계 후보

카카오·구글 로그인, 가격 알림, 즐겨찾기, 바코드 스캔 검색, 운영자용 신고 확인 화면.
