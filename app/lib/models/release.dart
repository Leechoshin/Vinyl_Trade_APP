import 'grade.dart';

/// 검색 결과 한 줄 (discogs 서버 함수 action=search)
class SearchItem {
  SearchItem.fromJson(Map<String, dynamic> j)
      : id = j['id'] as int,
        artist = j['artist'] as String? ?? '',
        title = j['title'] as String? ?? '',
        year = j['year'] as String?,
        country = j['country'] as String?,
        label = j['label'] as String?,
        catno = j['catno'] as String?,
        formats = List<String>.from(j['formats'] as List? ?? const []),
        thumb = j['thumb'] as String?;

  final int id;
  final String artist;
  final String title;
  final String? year;
  final String? country;
  final String? label;
  final String? catno;
  final List<String> formats;
  final String? thumb;

  /// "US · 1959 · Columbia CL 1355"
  String get subtitle => [
        country,
        year,
        [label, catno].whereType<String>().join(' '),
      ].whereType<String>().where((s) => s.trim().isNotEmpty).join(' · ');

  Map<String, dynamic> toJson() => {
        'id': id,
        'artist': artist,
        'title': title,
        'year': year,
        'country': country,
        'label': label,
        'catno': catno,
        'formats': formats,
        'thumb': thumb,
      };
}

class SearchPage {
  SearchPage.fromJson(Map<String, dynamic> j)
      : page = j['page'] as int? ?? 1,
        pages = j['pages'] as int? ?? 1,
        items = (j['items'] as List).map((e) => SearchItem.fromJson(Map<String, dynamic>.from(e as Map))).toList();

  final int page;
  final int pages;
  final List<SearchItem> items;
}

/// 발매반 상세 (action=release)
class ReleaseDetail {
  ReleaseDetail.fromJson(Map<String, dynamic> j)
      : id = j['id'] as int,
        artist = j['artist'] as String? ?? '',
        title = j['title'] as String? ?? '',
        year = j['year'] as int?,
        country = j['country'] as String?,
        labels = (j['labels'] as List? ?? const [])
            .map((l) => '${(l as Map)['name']} ${l['catno'] ?? ''}'.trim())
            .toList(),
        formats = List<String>.from(j['formats'] as List? ?? const []),
        tracks = (j['tracklist'] as List? ?? const [])
            .map((t) => Track.fromJson(Map<String, dynamic>.from(t as Map)))
            .toList(),
        images = List<String>.from(j['images'] as List? ?? const []),
        discogsUrl = j['discogsUrl'] as String,
        searchQuery = j['searchQuery'] as String;

  final int id;
  final String artist;
  final String title;
  final int? year;
  final String? country;
  final List<String> labels;
  final List<String> formats;
  final List<Track> tracks;
  final List<String> images;
  final String discogsUrl;
  final String searchQuery;
}

class Track {
  Track.fromJson(Map<String, dynamic> j)
      : position = j['position'] as String? ?? '',
        title = j['title'] as String? ?? '',
        duration = j['duration'] as String?;

  final String position;
  final String title;
  final String? duration;
}

/// 외화 금액 + 원화 환산
class Money {
  Money.fromJson(Map<String, dynamic> j)
      : amount = (j['amount'] as num).toDouble(),
        currency = j['currency'] as String,
        krw = j['krw'] as int?;

  final double amount;
  final String currency;
  final int? krw;
}

/// Discogs 시세 (action=prices)
class DiscogsPrices {
  DiscogsPrices.fromJson(Map<String, dynamic> j)
      : lowest = j['lowest'] == null ? null : Money.fromJson(Map<String, dynamic>.from(j['lowest'] as Map)),
        numForSale = j['numForSale'] as int? ?? 0,
        byGrade = j['byGrade'] == null
            ? null
            : {
                for (final e in (j['byGrade'] as Map).entries)
                  Grade.fromCode(e.key as String):
                      e.value == null ? null : Money.fromJson(Map<String, dynamic>.from(e.value as Map)),
              },
        fxDate = (j['fx'] as Map?)?['date'] as String?,
        krwPerUsd = ((j['fx'] as Map?)?['krwPerUnit'] as num?)?.toDouble(),
        fetchedAt = DateTime.parse(j['fetchedAt'] as String),
        discogsUrl = j['discogsUrl'] as String;

  final Money? lowest;
  final int numForSale;
  final Map<Grade, Money?>? byGrade;
  final String? fxDate;
  final double? krwPerUsd;
  final DateTime fetchedAt;
  final String discogsUrl;
}

/// 국내 거래가 요약 (price_summary)
class CommunityPrice {
  CommunityPrice.fromJson(Map<String, dynamic> j)
      : grade = Grade.fromCode(j['grade'] as String),
        medianKrw = j['median_krw'] as int?,
        count = j['report_count'] as int;

  final Grade grade;
  final int? medianKrw; // 3건 미만이면 null
  final int count;
}

/// 최근 거래가 (recent_reports)
class RecentReport {
  RecentReport.fromJson(Map<String, dynamic> j)
      : id = j['id'] as int,
        grade = Grade.fromCode(j['grade'] as String),
        priceKrw = j['price_krw'] as int,
        tradedOn = DateTime.parse(j['traded_on'] as String),
        source = j['source'] as String,
        isMine = j['is_mine'] as bool? ?? false;

  final int id;
  final Grade grade;
  final int priceKrw;
  final DateTime tradedOn;
  final String source;
  final bool isMine;
}

/// 판매처 (link_sites)
class LinkSite {
  LinkSite.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        name = j['name'] as String,
        urlTemplate = j['url_template'] as String;

  final String id;
  final String name;
  final String urlTemplate;
}

/// 중고나라 카페 판매글 확인 결과 (서버 함수 used-market)
class UsedMarketResult {
  UsedMarketResult.fromJson(Map<String, dynamic> j)
      : configured = j['configured'] as bool? ?? false,
        count = j['count'] as int? ?? 0,
        onSale = j['onSale'] as int? ?? 0,
        posts = ((j['posts'] as List?) ?? [])
            .map((p) => CafePost.fromJson(Map<String, dynamic>.from(p as Map)))
            .toList();

  /// 운영자가 네이버 API 키를 넣었는지. false 면 앱에서 이 칸을 숨김
  final bool configured;
  final int count;
  final int onSale;
  final List<CafePost> posts;
}

class CafePost {
  CafePost.fromJson(Map<String, dynamic> j)
      : title = j['title'] as String,
        link = j['link'] as String,
        snippet = j['snippet'] as String? ?? '',
        done = j['done'] as bool? ?? false;

  final String title;
  final String link;
  final String snippet;

  /// 제목에 판매완료·거래완료가 있음
  final bool done;
}
