# Vinyl_Trade_APP · LP 시세

[앨범을 검색하면 그 LP의 **시세**와 **지금 파는 곳**을 한 화면에 보여 주는 무료 앱]

앱 안에서 결제나 거래는 하지 않습니다.
## 기능

- **검색**: Discogs 데이터베이스에서 LP 발매반만 검색 (같은 앨범도 국가·연도·레이블별로)
- **해외 시세**: Discogs 현재 최저가, 판매 개수, 등급별 제안가 → 원화로 환산
- **국내 거래가**: 사용자가 남긴 최근 90일 거래가의 등급별 중간값 (3건 이상일 때, 이상치 제외)
- **지금 파는 곳**: Discogs, eBay, 번개장터, 당근, 중고나라의 검색 결과로 바로가기 (크롤링 없음). 당근·번개장터·중고나라는 매물 검색용 공개 API가 없어 바로가기만 둡니다.
- **최근 본 음반**: 폰에만 저장

등급은 판 기준 8단계: **M / NM / EX+ / EX / VG+ / VG / G / P**.

## 구성

| 폴더 | 내용 |
| --- | --- |
| `supabase/migrations/` | DB: 판매처 목록, 거래가와 신고, 시세 요약 함수, Discogs 캐시, 환율, 권한(RLS) |
| `supabase/functions/discogs/` | Discogs 프록시: 검색·발매반·시세, 캐시, 원화 환산. Discogs 토큰은 여기에만 있음 |
| `supabase/functions/new-releases/` | 새로 발매한 LP: 예스24 OpenAPI 에서 국내 LP 신보와 정가, 1시간 캐시 |
| `supabase/functions/update-fx/` | 하루 한 번 환율 저장 (한국수출입은행 API) |
| `supabase/tests/` | DB 테스트 19개 |
| `supabase/functions/_shared/pricing.test.ts` | 등급 대응·원화 환산 테스트 5개 |
| `app/` | Flutter 앱: 검색, 음반 상세, 거래가 남기기, 로그인 |

## Discogs 약관 (꼭 지킬 것)

[Discogs API 이용약관](https://support.discogs.com/hc/en-us/articles/360009334593)에서 가격·판매 기록은 "제한 데이터"입니다.

- **비상업적으로만** 쓸 수 있습니다. 광고나 유료 기능을 붙이기 전에 Discogs에 서면 허락을 받으세요.
- 6시간보다 오래된 데이터는 보여 주면 안 됩니다. 캐시는 DB 제약으로 6시간을 넘을 수 없게 막아 두었습니다.
- 앱의 Discogs 데이터 옆에는 "Data provided by Discogs." 링크를, 화면 아래에는 제휴 아님 문구를 넣어 두었습니다. 지우지 마세요.

## 처음 실행하기

### 1. 서버 (Supabase)
1. [supabase.com](https://supabase.com)에서 프로젝트를 만듭니다 (리전: Seoul).
2. **SQL Editor**에 `supabase/migrations/` 안의 파일을 이름 순서대로 하나씩 붙여 넣고 Run.
3. 서버 함수 올리기 ([Supabase CLI](https://supabase.com/docs/guides/cli) 필요):
   ```
   supabase link --project-ref <프로젝트 ID>
   supabase functions deploy discogs --no-verify-jwt
   supabase functions deploy new-releases --no-verify-jwt
   supabase functions deploy update-fx
   supabase secrets set DISCOGS_TOKEN=<Discogs 토큰> KOREAEXIM_API_KEY=<환율 API 키> YES24_API_KEY=<예스24 API 키>
   ```
   - `new-releases` 함수는 홈 화면 '새로 발매한 LP'에 쓰여요. 예스24 OpenAPI(무료)에서 국내 LP 신보와 정가를 가져와요. 비밀 값 `YES24_API_KEY`가 필요해요 ([예스24 Developers](https://developers.yes24.com/docs/apikey)에서 바로 발급). 예스24 약관상 화면에 출처(예스24)와 상품 링크를 꼭 보여 줘야 해요.
   - `discogs` 함수는 로그인 없이 검색해야 하므로 `--no-verify-jwt`로 올립니다. 이게 없으면 새 Publishable 키로는 401이 납니다.
   - 비밀 값은 대시보드의 **Edge Functions → Secrets**에서 넣어도 됩니다.
   - Discogs 토큰: Discogs 계정 → Settings → Developers → Generate token
   - 환율 API 키: 한국수출입은행 오픈 API에서 신청
4. **Integrations → Cron**에서 평일 11:30(한국 시간)에 `update-fx` 함수를 부르도록 예약합니다. 키가 없으면 SQL Editor에서 직접 넣어도 됩니다:
   ```sql
   insert into fx_rates values ('USD', current_date, 1390, 'manual');
   ```
5. **Authentication → Providers → Email**: 테스트 중에는 "Confirm email"을 꺼 두면 편합니다.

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
cd app && flutter test                                                  # 앱
```

## 확인이 필요한 것

- 앱 코드는 작성 환경에 Flutter가 없어 아직 컴파일해 보지 못했습니다. `flutter analyze`로 먼저 확인하세요.
- Discogs 등급별 제안가(`/marketplace/price_suggestions`)는 운영자 Discogs 계정의 판매자 설정이 필요할 수 있습니다. 실패하면 앱은 최저가만 보여 줍니다.
- 판매처 링크 주소와 환율 API 형식은 기억에 근거해 작성했습니다. 출시 전에 하나씩 눌러 보세요. 주소가 바뀌면 `link_sites` 표만 고치면 됩니다.
- 등급 대응(EX+ = NM과 VG+의 중간 등)은 제안이며 검토가 필요합니다. `supabase/functions/_shared/pricing.ts`의 `GRADE_MAP`에서 바꿉니다.

## 다음 단계 후보

카카오·구글 로그인, 가격 알림, 즐겨찾기, 바코드 스캔 검색, 운영자용 신고 확인 화면.
