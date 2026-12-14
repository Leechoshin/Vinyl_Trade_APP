/// 새로 발매한 LP 한 장 (new-releases 서버 함수, MusicBrainz)
class NewRelease {
  NewRelease.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        artist = j['artist'] as String? ?? '',
        title = j['title'] as String? ?? '',
        date = DateTime.parse(j['date'] as String),
        type = j['type'] as String?,
        countries = List<String>.from(j['countries'] as List? ?? const []),
        label = j['label'] as String?,
        catno = j['catno'] as String?,
        formats = List<String>.from(j['formats'] as List? ?? const []),
        cover = j['cover'] as String?,
        musicbrainzUrl = j['musicbrainzUrl'] as String?,
        searchQuery = j['searchQuery'] as String? ?? '${j['artist'] ?? ''} ${j['title'] ?? ''}'.trim();

  final String id;
  final String artist;
  final String title;
  final DateTime date;
  final String? type;
  final List<String> countries;
  final String? label;
  final String? catno;
  final List<String> formats;
  final String? cover;
  final String? musicbrainzUrl;

  /// 누르면 이 검색어로 Discogs 시세를 찾아요
  final String searchQuery;

  /// "정규 앨범 · 12" Vinyl x2 · KR · 레이블"
  String get subtitle => [
        typeKo(type),
        formats.join(', '),
        countries.join(', '),
        label,
      ].whereType<String>().where((s) => s.trim().isNotEmpty).join(' · ');
}

/// MusicBrainz 앨범 종류를 한국어로
String? typeKo(String? type) => switch (type) {
      'Album' => '정규',
      'EP' => 'EP',
      'Single' => '싱글',
      'Broadcast' => '방송',
      null => null,
      _ => type,
    };

/// 하루치 신보
class NewReleaseDay {
  NewReleaseDay(this.date, this.items);

  NewReleaseDay.fromJson(Map<String, dynamic> j)
      : date = DateTime.parse(j['date'] as String),
        items = (j['items'] as List? ?? const [])
            .map((e) => NewRelease.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();

  final DateTime date;
  final List<NewRelease> items;
}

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

/// 서버에 보내는 날짜 글자 (YYYY-MM-DD)
String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
