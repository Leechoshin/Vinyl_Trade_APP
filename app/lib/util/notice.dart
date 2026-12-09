import 'package:material_ui/material_ui.dart';

/// 화면 아래 알림(SnackBar)이 떠 있는 시간. 모든 알림은 이 시간이 지나면 저절로 사라져요.
const noticeDuration = Duration(seconds: 5);

/// 앱의 모든 알림은 이것으로 만들어요.
///
/// "되돌리기" 같은 버튼이 있는 알림은 기본값이 '누를 때까지 계속 떠 있기'라서
/// persist: false 로 꺼 둡니다.
SnackBar notice(String text, {SnackBarAction? action}) => SnackBar(
      content: Text(text),
      action: action,
      duration: noticeDuration,
      persist: false,
    );
