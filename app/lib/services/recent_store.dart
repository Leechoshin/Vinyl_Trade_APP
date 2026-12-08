import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/release.dart';

/// 최근 검색해서 열어 본 음반 (폰에만 저장, 최대 20개. 홈 화면에는 앞의 6개만 보여 줌)
class RecentStore {
  static const _key = 'recent_releases';
  static const _max = 20;

  static Future<List<SearchItem>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_key) ?? const [];
    final out = <SearchItem>[];
    for (final s in raw) {
      try {
        out.add(SearchItem.fromJson(Map<String, dynamic>.from(jsonDecode(s) as Map)));
      } catch (_) {
        // 깨진 항목은 건너뜀
      }
    }
    return out;
  }

  static Future<void> add(SearchItem item) async {
    final prefs = await SharedPreferences.getInstance();
    final list = (await load()).where((e) => e.id != item.id).toList()..insert(0, item);
    await prefs.setStringList(_key, list.take(_max).map((e) => jsonEncode(e.toJson())).toList());
  }

  static Future<void> remove(int releaseId) async {
    final prefs = await SharedPreferences.getInstance();
    final list = (await load()).where((e) => e.id != releaseId).toList();
    await prefs.setStringList(_key, list.map((e) => jsonEncode(e.toJson())).toList());
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}
