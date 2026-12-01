import 'grade.dart';

/// 음반 정보 (records 테이블)
class RecordInfo {
  RecordInfo.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        artist = j['artist'] as String,
        title = j['title'] as String,
        label = j['label'] as String?,
        catalogNo = j['catalog_no'] as String?,
        country = j['country'] as String?,
        releaseYear = j['release_year'] as int?,
        pressingNote = j['pressing_note'] as String?,
        mediaGrade = Grade.fromCode(j['media_grade'] as String),
        sleeveGrade = Grade.fromCode(j['sleeve_grade'] as String),
        sealed = j['sealed'] as bool? ?? false,
        playTested = j['play_tested'] as String,
        surfaceNoise = j['surface_noise'] as String,
        hasSkips = j['has_skips'] as bool,
        skipDetail = j['skip_detail'] as String?,
        warp = j['warp'] as String,
        scuffsFelt = j['scuffs_felt'] as bool,
        sleeveChecklist = Map<String, dynamic>.from(j['sleeve_checklist'] as Map? ?? {}),
        description = j['description'] as String?,
        additionalNotes = j['additional_notes'] as String?,
        photoPaths = List<String>.from(j['photo_paths'] as List);

  final String id;
  final String artist;
  final String title;
  final String? label;
  final String? catalogNo;
  final String? country;
  final int? releaseYear;
  final String? pressingNote;
  final Grade mediaGrade;
  final Grade sleeveGrade;
  final bool sealed;
  final String playTested;
  final String surfaceNoise;
  final bool hasSkips;
  final String? skipDetail;
  final String warp;
  final bool scuffsFelt;
  final Map<String, dynamic> sleeveChecklist;
  final String? description;
  final String? additionalNotes;
  final List<String> photoPaths;
}

/// 경매 (auctions 테이블 + records 조인)
class Auction {
  Auction.fromJson(Map<String, dynamic> j, {RecordInfo? withRecord})
      : id = j['id'] as String,
        sellerId = j['seller_id'] as String,
        startPrice = j['start_price'] as int,
        currentPrice = j['current_price'] as int,
        leadingBidder = j['leading_bidder'] as String?,
        bidCount = j['bid_count'] as int,
        shippingFee = j['shipping_fee'] as int,
        endsAt = DateTime.parse(j['ends_at'] as String),
        status = j['status'] as String,
        record = withRecord ??
            (j['records'] == null ? null : RecordInfo.fromJson(j['records'] as Map<String, dynamic>));

  final String id;
  final String sellerId;
  final int startPrice;
  final int currentPrice;
  final String? leadingBidder;
  final int bidCount;
  final int shippingFee;
  final DateTime endsAt;
  final String status;
  final RecordInfo? record;

  /// 실시간으로 바뀐 auctions 행을 반영 (음반 정보는 그대로 유지)
  Auction merge(Map<String, dynamic> row) => Auction.fromJson(row, withRecord: record);
}

/// 입찰 기록 (bid_history 뷰: 닉네임 가림)
class BidEntry {
  BidEntry.fromJson(Map<String, dynamic> j)
      : amount = j['amount'] as int,
        isAuto = j['is_auto'] as bool,
        bidder = j['bidder_masked'] as String,
        isMine = j['is_mine'] as bool? ?? false,
        createdAt = DateTime.parse(j['created_at'] as String);

  final int amount;
  final bool isAuto;
  final String bidder;
  final bool isMine;
  final DateTime createdAt;
}
