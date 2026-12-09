import 'grade.dart';

/// 기록부 한 줄이 구매인지 판매인지
enum LedgerKind {
  buy('buy', '구매'),
  sell('sell', '판매');

  const LedgerKind(this.code, this.label);

  final String code;
  final String label;

  static LedgerKind fromCode(String code) => LedgerKind.values.firstWhere((k) => k.code == code);
}

/// 나의 음반 기록부 한 줄: 언제, 무엇을, 얼마에 사고(팔았는지)
class LedgerEntry {
  LedgerEntry({
    required this.id,
    required this.kind,
    required this.date,
    required this.artist,
    required this.title,
    required this.price,
    required this.createdAt,
    this.grade,
    this.source,
    this.memo,
    this.releaseId,
    this.thumb,
    this.boughtId,
  });

  factory LedgerEntry.fromJson(Map<String, dynamic> j) => LedgerEntry(
        id: j['id'] as String,
        kind: LedgerKind.fromCode(j['kind'] as String),
        date: DateTime.parse(j['date'] as String),
        artist: j['artist'] as String? ?? '',
        title: j['title'] as String? ?? '',
        price: (j['price'] as num).toInt(),
        createdAt: DateTime.tryParse(j['createdAt'] as String? ?? '') ?? DateTime.now(),
        grade: _grade(j['grade']),
        source: j['source'] as String?,
        memo: j['memo'] as String?,
        releaseId: j['releaseId'] as int?,
        thumb: j['thumb'] as String?,
        boughtId: j['boughtId'] as String?,
      );

  final String id;
  final LedgerKind kind;

  /// 사고판 날 (시간은 쓰지 않음)
  final DateTime date;
  final String artist;
  final String title;

  /// 원 단위
  final int price;
  final DateTime createdAt;

  final Grade? grade;

  /// 어디서 사고팔았는지 (models/grade.dart 의 tradeSources 키)
  final String? source;
  final String? memo;

  /// 음반 상세 화면에서 적었으면 Discogs 발매반 번호와 사진
  final int? releaseId;
  final String? thumb;

  /// 판매 기록일 때: 내 구매 기록에서 골랐으면 그 구매 기록 id (손익 계산용)
  final String? boughtId;

  bool get isBuy => kind == LedgerKind.buy;

  String get name => artist.isEmpty ? title : '$artist - $title';

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.code,
        'date': _day(date),
        'artist': artist,
        'title': title,
        'price': price,
        'createdAt': createdAt.toIso8601String(),
        'grade': grade?.code,
        'source': source,
        'memo': memo,
        'releaseId': releaseId,
        'thumb': thumb,
        'boughtId': boughtId,
      };

  static String _day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static Grade? _grade(Object? code) {
    if (code is! String) return null;
    for (final g in Grade.values) {
      if (g.code == code) return g;
    }
    return null;
  }
}

/// 구매·판매 합계
class LedgerTotals {
  int buyTotal = 0;
  int buyCount = 0;
  int sellTotal = 0;
  int sellCount = 0;

  /// 내 구매 기록과 이어진 판매만 모은 손익 (판매가 - 구매가)
  int profit = 0;
  int linkedSellCount = 0;

  /// 실제로 쓴 돈 = 구매 - 판매
  int get net => buyTotal - sellTotal;

  /// 장당 평균 구매가 (산 게 없으면 0)
  int get avgBuy => buyCount == 0 ? 0 : (buyTotal / buyCount).round();

  bool get isEmpty => buyCount == 0 && sellCount == 0;

  void add(LedgerEntry e) {
    if (e.isBuy) {
      buyTotal += e.price;
      buyCount++;
    } else {
      sellTotal += e.price;
      sellCount++;
    }
  }
}

/// 한 달치 기록 (날짜별로 묶음)
class LedgerMonth {
  LedgerMonth(this.year, this.month);

  final int year;
  final int month;
  final totals = LedgerTotals();

  /// 최근 날짜가 앞. 날짜마다 그날 기록들.
  final List<LedgerDay> days = [];
}

class LedgerDay {
  LedgerDay(this.date);

  final DateTime date;
  final List<LedgerEntry> entries = [];
}

const _weekdays = ['월', '화', '수', '목', '금', '토', '일'];

/// "9일 (수)"
String dayLabel(DateTime d) => '${d.day}일 (${_weekdays[d.weekday - 1]})';

/// "2026년 12월 9일 (수)"
String fullDateLabel(DateTime d) => '${d.year}년 ${d.month}월 ${dayLabel(d)}';
