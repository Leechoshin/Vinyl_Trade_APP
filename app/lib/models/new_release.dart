/// 새로 발매한 국내 LP 한 장 (new-releases 서버 함수, 예스24)
class NewRelease {
  NewRelease.fromJson(Map<String, dynamic> j)
      : id = '${j['id']}',
        artist = j['artist'] as String? ?? '',
        title = j['title'] as String? ?? '',
        date = DateTime.parse(j['date'] as String),
        label = j['label'] as String?,
        priceStandard = (j['priceStandard'] as num?)?.toInt(),
        priceSales = (j['priceSales'] as num?)?.toInt(),
        cover = j['cover'] as String?,
        link = j['link'] as String? ?? 'https://www.yes24.com/product/goods/${j['id']}';

  final String id;
  final String artist;
  final String title;

  /// 발매일
  final DateTime date;

  /// 발매사
  final String? label;

  /// 정가 (원)
  final int? priceStandard;

  /// 예스24 판매가 (원)
  final int? priceSales;
  final String? cover;

  /// 예스24 상품 페이지
  final String link;
}

/// 하루치 신보
class NewReleaseDay {
  NewReleaseDay(this.date, this.items);

  final DateTime date;
  final List<NewRelease> items;
}

/// 서버 응답 → 발매일별 묶음 (날짜 새것부터, 발매 예정이 맨 위)
List<NewReleaseDay> groupByDay(List<NewRelease> items) {
  final map = <DateTime, List<NewRelease>>{};
  for (final r in items) {
    final d = DateTime(r.date.year, r.date.month, r.date.day);
    map.putIfAbsent(d, () => []).add(r);
  }
  final days = map.keys.toList()..sort((a, b) => b.compareTo(a));
  return [for (final d in days) NewReleaseDay(d, map[d]!)];
}

List<NewRelease> parseNewReleases(Map<String, dynamic> j) =>
    (j['items'] as List? ?? const []).map((e) => NewRelease.fromJson(Map<String, dynamic>.from(e as Map))).toList();

/// 날짜 머리글: "오늘 · 12월 14일 (월)", "어제 · 12월 13일 (일)", "12월 11일 (금)", 해가 다르면 "2025년 12월 31일 (수)"
String dayHeader(DateTime day, DateTime today) {
  const week = ['월', '화', '수', '목', '금', '토', '일'];
  final d = DateTime(day.year, day.month, day.day);
  final t = DateTime(today.year, today.month, today.day);
  final diff = t.difference(d).inDays;
  final base = '${d.year == t.year ? '' : '${d.year}년 '}${d.month}월 ${d.day}일 (${week[d.weekday - 1]})';
  if (diff == 0) return '오늘 · $base';
  if (diff == 1) return '어제 · $base';
  if (diff < 0) return '발매 예정 · $base';
  return base;
}
