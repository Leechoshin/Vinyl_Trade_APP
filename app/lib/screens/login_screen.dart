import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/api.dart';

/// 거래가를 남길 때만 필요한 로그인. 성공하면 true 를 돌려주며 닫힙니다.
/// (카카오·구글 로그인은 다음 단계에서 Supabase Auth 소셜 로그인으로 추가)
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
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
        final res = await auth.signUp(email: _email.text.trim(), password: _password.text);
        if (res.session == null) {
          setState(() => _error = '확인 메일을 보냈어요. 메일의 링크를 누른 뒤 로그인해 주세요.');
          return;
        }
      } else {
        await auth.signInWithPassword(email: _email.text.trim(), password: _password.text);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_signUp ? '가입하기' : '로그인')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text('거래가를 남기거나 신고할 때만 로그인이 필요해요.\n남긴 기록에는 이름이 표시되지 않아요.'),
          const SizedBox(height: 24),
          TextField(
            controller: _email,
            decoration: const InputDecoration(labelText: '이메일'),
            keyboardType: TextInputType.emailAddress,
          ),
          TextField(
            controller: _password,
            decoration: const InputDecoration(labelText: '비밀번호 (6자 이상)'),
            obscureText: true,
          ),
          const SizedBox(height: 16),
          if (_error != null) Text(_error!, style: const TextStyle(color: Colors.red)),
          const SizedBox(height: 8),
          FilledButton(onPressed: _busy ? null : _submit, child: Text(_signUp ? '가입하기' : '로그인')),
          TextButton(
            onPressed: () => setState(() => _signUp = !_signUp),
            child: Text(_signUp ? '이미 계정이 있어요' : '처음이에요, 가입할게요'),
          ),
        ],
      ),
    );
  }
}
