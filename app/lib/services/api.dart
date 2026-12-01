import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../models/auction.dart';

SupabaseClient get _db => Supabase.instance.client;

String? get currentUserId => _db.auth.currentUser?.id;

/// 서버가 보낸 오류 문구(한국어)를 그대로 화면에 보여주기 위한 변환
String errorText(Object e) {
  if (e is PostgrestException) return e.message;
  if (e is AuthException) return e.message;
  if (e is StorageException) return e.message;
  return e.toString();
}

class Api {
  // ---------------- 경매 조회 ----------------
  static Future<List<Auction>> activeAuctions() async {
    final rows = await _db
        .from('auctions')
        .select('*, records(*)')
        .eq('status', 'active')
        .order('ends_at', ascending: true)
        .limit(100);
    return rows.map(Auction.fromJson).toList();
  }

  static Future<Auction> auction(String id) async {
    final row = await _db.from('auctions').select('*, records(*)').eq('id', id).single();
    return Auction.fromJson(row);
  }

  static Future<List<BidEntry>> bidHistory(String auctionId) async {
    final rows = await _db
        .from('bid_history')
        .select()
        .eq('auction_id', auctionId)
        .order('id', ascending: false)
        .limit(50);
    return rows.map(BidEntry.fromJson).toList();
  }

  /// 내 자동 입찰 최대 금액 (없으면 null)
  static Future<int?> myMaxBid(String auctionId) async {
    final row = await _db
        .from('proxy_bids')
        .select('max_amount')
        .eq('auction_id', auctionId)
        .eq('bidder_id', currentUserId!)
        .maybeSingle();
    return row?['max_amount'] as int?;
  }

  /// 현재가가 바뀔 때마다 콜백. 화면을 닫을 때 반환값으로 unsubscribe 하세요.
  static RealtimeChannel watchAuction(String auctionId, void Function(Map<String, dynamic> row) onChange) {
    return _db
        .channel('auction-$auctionId')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'auctions',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'id', value: auctionId),
          callback: (payload) => onChange(payload.newRecord),
        )
        .subscribe();
  }

  // ---------------- 입찰 ----------------
  static Future<Map<String, dynamic>> placeBid(String auctionId, int maxAmount) async {
    final res = await _db.rpc('place_bid', params: {'p_auction': auctionId, 'p_max_amount': maxAmount});
    return Map<String, dynamic>.from(res as Map);
  }

  // ---------------- 판매 등록 ----------------
  static Future<String> uploadPhoto(Uint8List bytes, {String bucket = 'record-photos'}) async {
    final path = '$currentUserId/${const Uuid().v4()}.jpg';
    await _db.storage.from(bucket).uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(contentType: 'image/jpeg'),
        );
    return path;
  }

  static String photoUrl(String path) => _db.storage.from('record-photos').getPublicUrl(path);

  static Future<String> createAuction({
    required Map<String, dynamic> record,
    required int startPrice,
    required int durationDays,
    required int endHour,
    required int shippingFee,
  }) async {
    final id = await _db.rpc('create_auction', params: {
      'p_record': record,
      'p_start_price': startPrice,
      'p_duration_days': durationDays,
      'p_end_hour': endHour,
      'p_shipping_fee': shippingFee,
    });
    return id as String;
  }

  // ---------------- 내 거래 ----------------
  static Future<List<Map<String, dynamic>>> myPendingOffers() async {
    return await _db
        .from('purchase_offers')
        .select('*, auctions(shipping_fee, records(artist, title))')
        .eq('user_id', currentUserId!)
        .eq('status', 'pending')
        .order('expires_at');
  }

  static Future<List<Map<String, dynamic>>> myOrders({required bool asBuyer}) async {
    return await _db
        .from('orders')
        .select('*, auctions(records(artist, title)), refund_requests(*)')
        .eq(asBuyer ? 'buyer_id' : 'seller_id', currentUserId!)
        .order('paid_at', ascending: false);
  }

  static Future<void> declineOffer(String offerId) => _db.rpc('decline_offer', params: {'p_offer': offerId});

  static Future<void> shipOrder(String orderId, String carrier, String tracking) =>
      _db.rpc('ship_order', params: {'p_order': orderId, 'p_carrier': carrier, 'p_tracking': tracking});

  static Future<void> confirmOrder(String orderId) => _db.rpc('confirm_order', params: {'p_order': orderId});

  static Future<void> requestRefund({
    required String orderId,
    required String reason,
    required String detail,
    required List<String> evidence,
  }) =>
      _db.rpc('request_refund', params: {
        'p_order': orderId,
        'p_reason': reason,
        'p_detail': detail,
        'p_evidence': evidence,
      });

  static Future<void> respondRefund(String refundId, String action, {int? partialAmount}) =>
      _db.rpc('respond_refund', params: {
        'p_refund': refundId,
        'p_action': action,
        'p_partial_amount': partialAmount,
      });

  static Future<void> answerPartialRefund(String refundId, bool accept) =>
      _db.rpc('answer_partial_refund', params: {'p_refund': refundId, 'p_accept': accept});

  static Future<void> submitReturn(String refundId, String tracking) =>
      _db.rpc('submit_return', params: {'p_refund': refundId, 'p_tracking': tracking});

  static Future<void> confirmReturnReceived(String refundId) =>
      _db.rpc('confirm_return_received', params: {'p_refund': refundId});
}
