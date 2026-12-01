import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/api.dart';

/// 이메일 로그인/가입. 휴대폰 본인인증(PASS)은 포트원 연동 후 별도 화면으로 추가합니다.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _nickname = TextEditingController();
  bool _signUp = false;
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final auth = Supabase.instance.client.auth;
    try {
      if (_signUp) {
        await auth.signUp(
          email: _email.text.trim(),
          password: _password.text,
          data: {'nickname': _nickname.text.trim()},
        );
      } else {
        await auth.signInWithPassword(email: _email.text.trim(), password: _password.text);
      }
    } catch (e) {
      setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 48),
            Text('바이닐 경매', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 8),
            const Text('LP를 경매로 사고팔아요'),
            const SizedBox(height: 32),
            TextField(
              controller: _email,
              decoration: const InputDecoration(labelText: '이메일'),
              keyboardType: TextInputType.emailAddress,
            ),
            TextField(
              controller: _password,
              decoration: const InputDecoration(labelText: '비밀번호'),
              obscureText: true,
            ),
            if (_signUp)
              TextField(
                controller: _nickname,
                decoration: const InputDecoration(labelText: '닉네임 (2~20자)'),
              ),
            const SizedBox(height: 16),
            if (_error != null) Text(_error!, style: const TextStyle(color: Colors.red)),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: Text(_signUp ? '가입하기' : '로그인'),
            ),
            TextButton(
              onPressed: () => setState(() => _signUp = !_signUp),
              child: Text(_signUp ? '이미 계정이 있어요' : '처음이에요, 가입할게요'),
            ),
          ],
        ),
      ),
    );
  }
}
