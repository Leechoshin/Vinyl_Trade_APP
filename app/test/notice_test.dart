import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vinyl_price/util/notice.dart';

void main() {
  testWidgets('되돌리기 버튼이 있는 알림도 5초가 지나면 저절로 사라진다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => ScaffoldMessenger.of(context)
                .showSnackBar(notice('기록을 지웠어요', action: SnackBarAction(label: '되돌리기', onPressed: () {}))),
            child: const Text('보이기'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('보이기'));
    await tester.pumpAndSettle();
    expect(find.text('기록을 지웠어요'), findsOneWidget);

    await tester.pump(const Duration(seconds: 4));
    expect(find.text('기록을 지웠어요'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pumpAndSettle();
    expect(find.text('기록을 지웠어요'), findsNothing);
  });
}
