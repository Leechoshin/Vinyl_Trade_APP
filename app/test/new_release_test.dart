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

  test('서버에 보내는 날짜는 YYYY-MM-DD', () {
    expect(dayKey(DateTime(2026, 1, 5)), '2026-01-05');
  });

  test('서버 응답 읽기와 한 줄 설명', () {
    final day = NewReleaseDay.fromJson({
      'date': '2026-12-11',
      'items': [
        {
          'id': 'abc',
          'artist': 'IU',
          'title': 'Album',
          'date': '2026-12-11',
          'type': 'Album',
          'countries': ['KR'],
          'label': 'EDAM',
          'formats': ['12" Vinyl x2'],
          'cover': 'https://coverartarchive.org/release/abc/front-250',
          'searchQuery': 'IU Album',
        }
      ],
    });
    expect(day.date, DateTime(2026, 12, 11));
    final r = day.items.single;
    expect(r.subtitle, '정규 · 12" Vinyl x2 · KR · EDAM');
    expect(r.searchQuery, 'IU Album');
  });
}
