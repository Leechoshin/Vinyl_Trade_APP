import 'package:flutter_test/flutter_test.dart';
import 'package:vinyl_price/models/new_release.dart';

void main() {
  final today = DateTime(2026, 12, 14); // 월요일

  test('날짜 머리글: 오늘·어제·그 전·다른 해·발매 예정', () {
    expect(dayHeader(DateTime(2026, 12, 14), today), '오늘 · 12월 14일 (월)');
    expect(dayHeader(DateTime(2026, 12, 13), today), '어제 · 12월 13일 (일)');
    expect(dayHeader(DateTime(2026, 12, 11), today), '12월 11일 (금)');
    expect(dayHeader(DateTime(2025, 12, 31), today), '2025년 12월 31일 (수)');
    expect(dayHeader(DateTime(2026, 12, 18), today), '발매 예정 · 12월 18일 (금)');
  });

  test('서버 응답을 읽어 발매일별로 묶는다 (새 날짜부터)', () {
    final items = parseNewReleases({
      'items': [
        {'id': '1', 'artist': 'A', 'title': 'a [LP]', 'date': '2026-12-11', 'priceStandard': 45000, 'priceSales': 40500},
        {'id': '2', 'artist': 'B', 'title': 'b [LP]', 'date': '2026-12-20'},
        {'id': '3', 'artist': 'C', 'title': 'c [LP]', 'date': '2026-12-11'},
      ],
    });
    final days = groupByDay(items);
    expect(days.map((d) => d.date), [DateTime(2026, 12, 20), DateTime(2026, 12, 11)]);
    expect(days[1].items.map((r) => r.id), ['1', '3']);
    expect(items.first.priceStandard, 45000);
    expect(items.first.priceSales, 40500);
    expect(items[1].priceStandard, isNull);
    expect(items[1].link, contains('goods/2'));
  });
}
