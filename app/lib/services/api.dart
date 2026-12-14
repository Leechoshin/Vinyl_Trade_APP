import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/grade.dart';
import '../models/new_release.dart';
import '../models/release.dart';

SupabaseClient get _db => Supabase.instance.client;

bool get isLoggedIn => _db.auth.currentSession != null;

/// 서버가 보낸 오류 문구를 그대로 보여주기 위한 변환
String errorText(Object e) {
  if (e is FunctionException) {
    final d = e.details;
    if (d is Map && d['error'] != null) return d['error'].toString();
    if (e.status == 401) return '서버가 앱 키를 거부했어요 (401). 서버 함수를 --no-verify-jwt 로 배포했는지 확인해 주세요.';
    if (e.status == 404) return '서버 함수를 찾을 수 없어요 (404). discogs·new-releases 함수를 배포했는지 확인해 주세요.';
    return '서버 오류 (${e.status})';
  }
  if (e is PostgrestException) return e.message;
  if (e is AuthException) return e.message;
  return '연결에 문제가 있어요. 잠시 뒤 다시 시도해 주세요.';
}

class Api {
  // ---------------- Discogs (서버 함수 경유) ----------------
  static Future<Map<String, dynamic>> _discogs(Map<String, dynamic> body) async {
    final res = await _db.functions.invoke('discogs', body: body);
    return Map<String, dynamic>.from(res.data as Map);
  }

  static Future<SearchPage> search(String q, {int page = 1}) async =>
      SearchPage.fromJson(await _discogs({'action': 'search', 'q': q, 'page': page}));

  static Future<ReleaseDetail> release(int id) async =>
      ReleaseDetail.fromJson(await _discogs({'action': 'release', 'id': id}));

  static Future<DiscogsPrices> prices(int id) async =>
      DiscogsPrices.fromJson(await _discogs({'action': 'prices', 'id': id}));

  // ---------------- 새로 발매한 LP (MusicBrainz, 서버 함수 경유) ----------------
  /// [day] 하루에 나온 바이닐 LP. [koreaOnly] 이면 국내 발매만.
  static Future<NewReleaseDay> newReleases(DateTime day, {bool koreaOnly = false}) async {
    final res = await _db.functions.invoke('new-releases', body: {
      'date': dayKey(day),
      if (koreaOnly) 'country': 'KR',
    });
    return NewReleaseDay.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  // ---------------- 국내 거래가 ----------------
  static Future<List<CommunityPrice>> communityPrices(int releaseId) async {
    final rows = await _db.rpc('price_summary', params: {'p_release_id': releaseId}) as List;
    return rows.map((r) => CommunityPrice.fromJson(Map<String, dynamic>.from(r as Map))).toList();
  }

  static Future<List<RecentReport>> recentReports(int releaseId) async {
    final rows = await _db.rpc('recent_reports', params: {'p_release_id': releaseId}) as List;
    return rows.map((r) => RecentReport.fromJson(Map<String, dynamic>.from(r as Map))).toList();
  }

  static Future<void> addReport({
    required int releaseId,
    required int priceKrw,
    required Grade grade,
    required DateTime tradedOn,
    required String source,
  }) async {
    await _db.from('price_reports').insert({
      'release_id': releaseId,
      'price_krw': priceKrw,
      'grade': grade.code,
      'traded_on': tradedOn.toIso8601String().substring(0, 10),
      'source': source,
    });
  }

  static Future<void> deleteMyReport(int reportId) async {
    await _db.from('price_reports').delete().eq('id', reportId);
  }

  static Future<void> flagReport(int reportId, String reason) async {
    await _db.from('price_report_flags').insert({'report_id': reportId, 'reason': reason});
  }

  // ---------------- 판매처 ----------------
  static Future<List<LinkSite>> linkSites() async {
    final rows = await _db.from('link_sites').select().order('sort_order');
    return rows.map(LinkSite.fromJson).toList();
  }
}
