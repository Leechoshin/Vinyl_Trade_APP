/// Supabase 접속 정보. app/env.json 에 적고 이렇게 실행합니다:
///   flutter run --dart-define-from-file=env.json
/// (env.example.json 을 복사해서 env.json 을 만드세요. env.json 은 git 에 올라가지 않습니다.)
///
/// 여기에는 앱에 들어가도 되는 공개 키(Publishable key, sb_publishable_... 또는 예전 anon 키)만 넣으세요.
/// Secret 키(service_role)와 Discogs 토큰은 절대 넣지 마세요.
class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: String.fromEnvironment('SUPABASE_ANON_KEY'),
  );

  static bool get isConfigured => supabaseUrl.startsWith('https://') && supabaseKey.isNotEmpty;
}
