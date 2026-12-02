/// Supabase 접속 정보. 실행할 때 넣습니다:
/// flutter run --dart-define=SUPABASE_URL=https://xxxx.supabase.co --dart-define=SUPABASE_ANON_KEY=eyJ...
/// anon 키는 앱에 들어가도 되는 공개 키입니다. service_role 키와 Discogs 토큰은 절대 넣지 마세요.
class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
}
