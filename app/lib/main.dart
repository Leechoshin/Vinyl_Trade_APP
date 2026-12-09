import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'screens/splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!AppConfig.isConfigured) {
    runApp(const _MissingConfigApp());
    return;
  }
  // 서버 준비를 기다리지 않고 바로 시작 애니메이션을 띄웁니다. (준비는 애니메이션 동안 같이 진행)
  final ready = Supabase.initialize(url: AppConfig.supabaseUrl, publishableKey: AppConfig.supabaseKey);
  runApp(VinylPriceApp(ready: ready));
}

/// env.json 없이 실행했을 때 보여 주는 안내 화면
class _MissingConfigApp extends StatelessWidget {
  const _MissingConfigApp();

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              '서버 주소와 키가 없어요.\n\n'
              'app/env.json 파일에 SUPABASE_URL 과 SUPABASE_PUBLISHABLE_KEY 를 적고\n'
              'flutter run --dart-define-from-file=env.json 으로 실행해 주세요.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}

class VinylPriceApp extends StatelessWidget {
  const VinylPriceApp({super.key, required this.ready});

  final Future<void> ready;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '컬렉팅바이닐',
      // 날짜 고르기 창 등을 한국어로
      locale: const Locale('ko', 'KR'),
      supportedLocales: const [Locale('ko', 'KR'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(colorSchemeSeed: const Color(0xFF3E2723), useMaterial3: true),
      darkTheme: ThemeData(
        colorSchemeSeed: const Color(0xFF3E2723),
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      home: SplashScreen(ready: ready),
    );
  }
}
