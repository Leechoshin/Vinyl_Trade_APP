import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vinyl_price/models/grade.dart';
import 'package:vinyl_price/models/ledger.dart';
import 'package:vinyl_price/screens/ledger_entry_screen.dart';
import 'package:vinyl_price/screens/ledger_screen.dart';
import 'package:vinyl_price/screens/watchlist_screen.dart';
import 'package:vinyl_price/services/ledger_store.dart';
import 'package:vinyl_price/services/watchlist_store.dart';
import 'package:vinyl_price/util/format.dart';

var _n = 0;

LedgerEntry _e(LedgerKind kind, DateTime date, int price, {String title = 'Album', String? boughtId, String? id}) =>
    LedgerEntry(
      id: id ?? 'e${_n++}',
      kind: kind,
      date: date,
      artist: 'Artist',
      title: title,
      price: price,
      createdAt: DateTime.now().add(Duration(microseconds: _n)),
      boughtId: boughtId,
    );

void main() {
  final store = LedgerStore.instance;

  setUp(() {
    // 사용 방법 팝업은 따로 테스트하고, 나머지 테스트에서는 안 뜨게
    SharedPreferences.setMockInitialValues({LedgerHelpDialog.prefKey: true});
    store.resetForTest();
    WatchlistStore.instance.resetForTest();
  });

  test('연도별 합계: 구매·판매·순지출·평균·손익', () async {
    await store.ensureLoaded();
    await store.save(_e(LedgerKind.buy, DateTime(2026, 3, 1), 30000, id: 'b1'));
    await store.save(_e(LedgerKind.buy, DateTime(2026, 3, 9), 50000, id: 'b2'));
    await store.save(_e(LedgerKind.buy, DateTime(2025, 12, 31), 100000));
    await store.save(_e(LedgerKind.sell, DateTime(2026, 6, 2), 45000, boughtId: 'b1'));
    await store.save(_e(LedgerKind.sell, DateTime(2026, 7, 2), 10000)); // 구매 기록과 안 이어짐

    final t = store.totalsFor(2026);
    expect(t.buyTotal, 80000);
    expect(t.buyCount, 2);
    expect(t.sellTotal, 55000);
    expect(t.sellCount, 2);
    expect(t.net, 25000);
    expect(t.avgBuy, 40000);
    expect(t.profit, 15000); // 45,000 - 30,000
    expect(t.linkedSellCount, 1);

    expect(store.totalsFor(2025).buyTotal, 100000);
    expect(store.allTimeTotals().net, 125000);
    expect(store.years(now: DateTime(2026, 12, 9)), [2026, 2025]);
    expect(store.years(now: DateTime(2027, 1, 1)), [2027, 2026, 2025]);

    // 판 음반은 다시 고를 수 없음
    final unsold = store.unsoldPurchases().map((e) => e.id).toList();
    expect(unsold.first, 'b2');
    expect(unsold, isNot(contains('b1')));
    expect(unsold.length, 2);
    expect(store.saleOf('b1')!.price, 45000);
  });

  test('월별 → 날짜별로 묶고, 최근 것이 앞. 필터해도 월 합계는 그대로', () async {
    await store.ensureLoaded();
    await store.save(_e(LedgerKind.buy, DateTime(2026, 3, 1), 1000, title: 'a'));
    await store.save(_e(LedgerKind.buy, DateTime(2026, 3, 9), 2000, title: 'b'));
    await store.save(_e(LedgerKind.buy, DateTime(2026, 3, 9), 3000, title: 'c'));
    await store.save(_e(LedgerKind.sell, DateTime(2026, 11, 20), 4000, title: 'd'));

    final months = store.monthsFor(2026);
    expect(months.map((m) => m.month), [11, 3]);
    final march = months[1];
    expect(march.days.map((d) => d.date.day), [9, 1]);
    expect(march.days.first.entries.map((e) => e.title), ['c', 'b']); // 같은 날이면 나중에 적은 것이 앞
    expect(march.totals.buyTotal, 6000);

    final buysOnly = store.monthsFor(2026, kind: LedgerKind.buy);
    expect(buysOnly.map((m) => m.month), [3]);
    final sellsOnly = store.monthsFor(2026, kind: LedgerKind.sell);
    expect(sellsOnly.single.totals.sellTotal, 4000);
  });

  test('고치기·지우기, 그리고 앱을 다시 켜도 남아 있다', () async {
    await store.ensureLoaded();
    final e = _e(LedgerKind.buy, DateTime(2026, 12, 9), 25000, id: 'x');
    await store.save(e);
    await store.save(LedgerEntry(
      id: 'x',
      kind: LedgerKind.buy,
      date: e.date,
      artist: '김광석',
      title: '다시 부르기',
      price: 27000,
      createdAt: e.createdAt,
      grade: Grade.nm,
      source: 'bunjang',
      memo: '초판',
    ));
    await store.save(_e(LedgerKind.buy, DateTime(2026, 12, 1), 1, id: 'y'));
    await store.delete('y');

    store.resetForTest();
    await store.ensureLoaded();
    expect(store.entries.length, 1);
    final back = store.entries.single;
    expect(back.price, 27000);
    expect(back.grade, Grade.nm);
    expect(back.source, 'bunjang');
    expect(back.memo, '초판');
    expect(back.date, DateTime(2026, 12, 9));
  });

  test('가격 입력은 숫자만, 쉼표 자동', () {
    final f = ThousandsFormatter();
    TextEditingValue type(String s) => f.formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: s));
    expect(type('35000').text, '35,000');
    expect(type('1,2a3 4').text, '1,234');
    expect(type('007').text, '7');
    expect(type('').text, '');
    expect(signedWon(1500), '+1,500원');
    expect(signedWon(-1500), '-1,500원');
    expect(signedWon(0), '0원');
  });

  testWidgets('+ 화면의 "나의 음반 기록부"에서 구매를 적으면 합계에 보인다', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(
      locale: Locale('ko', 'KR'),
      supportedLocales: [Locale('ko', 'KR'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: WatchlistScreen(),
    ));
    await tester.pumpAndSettle();

    expect(find.text('나의 음반 기록부'), findsOneWidget);
    await tester.tap(find.text('나의 음반 기록부'));
    await tester.pumpAndSettle();
    expect(find.byType(LedgerScreen), findsOneWidget);

    await tester.tap(find.text('기록하기'));
    await tester.pumpAndSettle();

    // 빈 칸으로 저장하면 안내
    await tester.tap(find.text('기록부에 저장'));
    await tester.pumpAndSettle();
    expect(find.text('앨범명을 적어 주세요'), findsOneWidget);
    expect(find.text('가격을 적어 주세요'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, '아티스트'), '김광석');
    await tester.enterText(find.widgetWithText(TextFormField, '앨범명 *'), '다시 부르기');
    await tester.enterText(find.widgetWithText(TextFormField, '구매 가격 *'), '35000');
    await tester.tap(find.text('NM'));
    await tester.tap(find.text('기록부에 저장'));
    await tester.pumpAndSettle();

    expect(find.byType(LedgerEntryScreen), findsNothing);
    expect(find.text('김광석 - 다시 부르기'), findsOneWidget);
    expect(find.text('35,000원'), findsWidgets); // 총 구매·월 합계·기록 줄
    expect(store.entries.single.grade, Grade.nm);

    // 날짜 고르기 창이 한국어로 열림
    await tester.tap(find.text('김광석 - 다시 부르기'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.calendar_today_outlined));
    await tester.pumpAndSettle();
    expect(find.text('취소'), findsOneWidget);
  });

  testWidgets('판매할 때 구매 기록에서 고르면 손익이 보인다', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await store.ensureLoaded();
    await store.save(_e(LedgerKind.buy, DateTime(2026, 5, 5), 30000, title: 'Kind of Blue', id: 'kb'));
    await tester.pumpWidget(const MaterialApp(home: LedgerEntryScreen(kind: LedgerKind.sell)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('내 구매 기록에서 고르기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Artist - Kind of Blue'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, '판매 가격 *'), '42000');
    await tester.pumpAndSettle();
    expect(find.text('손익 +12,000원'), findsOneWidget);
    await tester.tap(find.text('기록부에 저장'));
    await tester.pumpAndSettle();

    final sale = store.entries.firstWhere((e) => !e.isBuy);
    expect(sale.boughtId, 'kb');
    expect(sale.title, 'Kind of Blue');
    expect(store.totalsFor(sale.date.year).profit, 12000);
  });

  test('기록부 검색: 모든 연도에서, 대소문자·띄어쓰기 무시', () async {
    await store.ensureLoaded();
    await store.save(LedgerEntry(
      id: 'k1',
      kind: LedgerKind.buy,
      date: DateTime(2024, 4, 1),
      artist: '김광석',
      title: '다시 부르기',
      price: 35000,
      createdAt: DateTime.now(),
    ));
    await store.save(_e(LedgerKind.buy, DateTime(2026, 1, 2), 30000, title: 'Kind of Blue', id: 'kb'));
    await store.save(_e(LedgerKind.sell, DateTime(2026, 6, 2), 42000, title: 'Kind of Blue', boughtId: 'kb'));

    expect(store.search('다시부르기').single.id, 'k1');
    expect(store.search('kind OF blue').map((e) => e.kind), [LedgerKind.sell, LedgerKind.buy]);
    expect(store.search('광석').single.price, 35000);
    expect(store.search('없는음반'), isEmpty);
    expect(store.search('  '), isEmpty);
  });

  testWidgets('기록부 화면의 돋보기로 찾으면 날짜와 가격이 바로 보인다', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await store.ensureLoaded();
    await store.save(LedgerEntry(
      id: 'k1',
      kind: LedgerKind.buy,
      date: DateTime(2024, 4, 1),
      artist: '김광석',
      title: '다시 부르기',
      price: 35000,
      createdAt: DateTime.now(),
    ));
    await tester.pumpWidget(const MaterialApp(home: LedgerScreen()));
    await tester.pumpAndSettle();
    expect(find.text('김광석 - 다시 부르기'), findsNothing); // 올해 목록에는 없음 (2024년 기록)

    await tester.tap(find.byTooltip('기록부에서 찾기'));
    await tester.pumpAndSettle();
    expect(find.text('기록하기'), findsNothing);
    await tester.enterText(find.byType(TextField), '다시');
    await tester.pumpAndSettle();
    expect(find.text('김광석 - 다시 부르기'), findsOneWidget);
    expect(find.textContaining('2024년 4월 1일'), findsOneWidget);
    expect(find.text('35,000원'), findsOneWidget);
    expect(find.text('1건 · 구매 1건 35,000원'), findsOneWidget);

    await tester.tap(find.byTooltip('검색 닫기'));
    await tester.pumpAndSettle();
    expect(find.text('기록하기'), findsOneWidget);
  });

  testWidgets('+ 화면에는 관심 목록 → 음반 기록부만, 폴더는 관심 목록 안에서 만든다', (tester) async {
    await WatchlistStore.instance.createFolder('재즈');
    await tester.pumpWidget(const MaterialApp(home: WatchlistScreen()));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('관심 목록')).dy < tester.getTopLeft(find.text('나의 음반 기록부')).dy, isTrue);
    expect(find.text('재즈'), findsNothing);
    expect(find.text('새 폴더'), findsNothing);
    expect(find.text('0장 · 폴더 1개'), findsOneWidget);

    await tester.tap(find.text('관심 목록'));
    await tester.pumpAndSettle();
    expect(find.text('재즈'), findsOneWidget);
    await tester.tap(find.text('새 폴더'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '시티팝');
    await tester.tap(find.text('만들기'));
    await tester.pumpAndSettle();
    expect(find.text('시티팝'), findsOneWidget);

    // 내가 만든 폴더 안에서는 새 폴더를 만들 수 없음
    await tester.tap(find.text('재즈'));
    await tester.pumpAndSettle();
    expect(find.text('새 폴더'), findsNothing);
  });

  testWidgets('기록부를 열면 사용 방법이 뜨고, 다시 보지 않기를 체크하면 다음부터 안 뜬다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(home: LedgerScreen()));
    await tester.pumpAndSettle();
    expect(find.text('나의 음반 기록부 사용 방법'), findsOneWidget);
    await tester.tap(find.text('확인')); // 체크 안 하고 닫기
    await tester.pumpAndSettle();
    expect(find.text('나의 음반 기록부 사용 방법'), findsNothing);

    // 다시 열면 또 뜸 → 이번엔 체크하고 닫기
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const MaterialApp(home: LedgerScreen()));
    await tester.pumpAndSettle();
    expect(find.text('나의 음반 기록부 사용 방법'), findsOneWidget);
    await tester.tap(find.text('다시 보지 않기'));
    await tester.tap(find.text('확인'));
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const MaterialApp(home: LedgerScreen()));
    await tester.pumpAndSettle();
    expect(find.text('나의 음반 기록부 사용 방법'), findsNothing);

    // ? 버튼으로는 언제든 다시 볼 수 있음
    await tester.tap(find.byTooltip('사용 방법'));
    await tester.pumpAndSettle();
    expect(find.text('나의 음반 기록부 사용 방법'), findsOneWidget);
  });
}
