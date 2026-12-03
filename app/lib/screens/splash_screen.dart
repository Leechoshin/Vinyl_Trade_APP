import 'package:material_ui/material_ui.dart';

import 'search_screen.dart';

/// 앱을 켜면 처음 보이는 화면.
/// LP가 33⅓ 회전 속도로 돌면서 앱 이름이 떠오르고, 잠시 뒤 검색 화면으로 넘어갑니다.
/// 화면을 누르면 바로 넘어갑니다.
/// 나중에 회원가입·로그인 버튼을 넣을 때는 이 화면 아래쪽(앱 이름 밑)에 붙이면 됩니다.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.ready});

  /// 서버 준비(Supabase 초기화). 애니메이션이 도는 동안 같이 진행하고, 둘 다 끝나면 넘어갑니다.
  final Future<void>? ready;

  /// 안드로이드 기본 시작 화면(flutter_native_splash)과 같은 배경색.
  /// 바꿀 때는 pubspec.yaml 의 flutter_native_splash 색도 같이 바꿔 주세요.
  static const background = Color(0xFF000000);
  static const cream = Color(0xFFF4EBDD);
  static const amber = Color(0xFFE89634);

  /// 옛날 명조 느낌의 글씨체 (송명, 무료 OFL 글꼴). assets/fonts/ 에 들어 있습니다.
  static const retroFont = 'SongMyung';

  /// 안드로이드 기본 시작 화면의 LP 크기(dp)와 맞춘 값. 그래야 넘어갈 때 튀지 않습니다.
  static const discSize = 146.0;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  // 33⅓ rpm = 한 바퀴에 1.8초
  late final AnimationController _spin =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat();
  // 휴대폰에서 '애니메이션 끄기'를 켜 두어도 시간이 줄어들지 않게 preserve
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3400),
    animationBehavior: AnimationBehavior.preserve,
  );

  bool _left = false;
  bool _ready = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _prepare();
    // 첫 화면이 실제로 그려지고 LP 그림이 준비된 뒤에 애니메이션을 시작합니다.
    // (그 전에 시작하면 느린 에뮬레이터에서는 글씨가 나오기 전에 이미 끝나 버릴 수 있어요)
    WidgetsBinding.instance.addPostFrameCallback((_) => _startIntro());
  }

  Future<void> _startIntro() async {
    try {
      await precacheImage(const AssetImage('assets/branding/vinyl.png'), context);
    } catch (_) {}
    if (!mounted) return;
    _intro.forward().whenComplete(_goNext);
  }

  Future<void> _prepare() async {
    try {
      await (widget.ready ?? Future<void>.value()).timeout(const Duration(seconds: 15));
      _ready = true;
      if (_intro.isCompleted) _goNext();
    } catch (e) {
      if (mounted) setState(() => _error = '서버에 연결하지 못했어요. 인터넷을 확인하고 앱을 다시 켜 주세요.\n($e)');
    }
  }

  void _goNext() {
    if (_left || !_ready || !mounted) return;
    _left = true;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 500),
        pageBuilder: (context, animation, secondaryAnimation) => const SearchScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) => FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  void dispose() {
    _spin.dispose();
    _intro.dispose();
    super.dispose();
  }

  Animation<double> _phase(double begin, double end, [Curve curve = Curves.easeOutCubic]) =>
      CurvedAnimation(parent: _intro, curve: Interval(begin, end, curve: curve));

  @override
  Widget build(BuildContext context) {
    // 0~0.25: LP가 살짝 커지며 위로 올라감 / 0.1~0.3: 앱 이름 / 0.2~0.4: 부제 / 나머지: 그대로 보여 줌
    final lift = _phase(0.0, 0.25);
    final title = _phase(0.1, 0.3);
    final subtitle = _phase(0.2, 0.4);
    final reduceMotion = MediaQuery.of(context).disableAnimations;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _goNext,
      child: Scaffold(
        backgroundColor: SplashScreen.background,
        body: Center(
          child: AnimatedBuilder(
            animation: _intro,
            builder: (context, _) {
              final t = lift.value;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 기본 시작 화면과 같은 자리에서 시작해서 위로 올라가도록, 아래 글자 높이만큼 비워 둡니다.
                  Transform.translate(
                    offset: Offset(0, 64 * (1 - t)),
                    child: Transform.scale(
                      scale: 1 + 0.25 * t,
                      child: SizedBox.square(
                        dimension: SplashScreen.discSize,
                        child: reduceMotion
                            ? Image.asset('assets/branding/vinyl.png')
                            : RotationTransition(
                                turns: _spin,
                                child: Image.asset('assets/branding/vinyl.png'),
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 48),
                  _FadeUp(
                    animation: title,
                    child: const Text(
                      '컬렉팅바이닐',
                      style: TextStyle(
                        color: SplashScreen.cream,
                        fontFamily: SplashScreen.retroFont,
                        fontSize: 36,
                        letterSpacing: 2,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  _FadeUp(
                    animation: subtitle,
                    child: const Text(
                      'COLLECTING VINYL',
                      style: TextStyle(
                        color: SplashScreen.amber,
                        fontFamily: SplashScreen.retroFont,
                        fontSize: 13,
                        letterSpacing: 5,
                      ),
                    ),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 32, 24, 0),
                      child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: SplashScreen.cream)),
                    ),
                  if (_error == null && !_ready && _intro.isCompleted)
                    const Padding(
                      padding: EdgeInsets.only(top: 32),
                      child: SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: SplashScreen.amber),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// 아래에서 살짝 올라오며 나타나는 글자
class _FadeUp extends StatelessWidget {
  const _FadeUp({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final v = animation.value;
    return Opacity(
      opacity: v,
      child: Transform.translate(offset: Offset(0, 16 * (1 - v)), child: child),
    );
  }
}
