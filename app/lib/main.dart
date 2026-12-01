import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    anonKey: AppConfig.supabaseAnonKey,
  );
  runApp(const VinylAuctionApp());
}

class VinylAuctionApp extends StatelessWidget {
  const VinylAuctionApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '바이닐 경매',
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF3E2723),
        useMaterial3: true,
      ),
      home: const AuthGate(),
    );
  }
}

/// 로그인 상태에 따라 로그인 화면 또는 홈 화면을 보여줍니다.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = Supabase.instance.client.auth;
    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      builder: (context, _) {
        return auth.currentSession == null ? const LoginScreen() : const HomeScreen();
      },
    );
  }
}
