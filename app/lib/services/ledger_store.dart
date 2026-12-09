import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/ledger.dart';

/// 나의 음반 기록부 (음반 가계부).
///
/// 관심 목록처럼 지금은 로그인이 없어서 폰 안(shared_preferences)에만 저장합니다.
/// 나중에 로그인을 붙이면 [_load]/[_commit] 두 곳만 Supabase로 바꾸면 됩니다.
class LedgerStore extends ChangeNotifier {
  LedgerStore._();

  static final LedgerStore instance = LedgerStore._();

  static const _key = 'ledger_v1';

  /// 가격 입력 상한 (10억 원). 잘못 누른 0을 막기 위한 것.
  static const maxPrice = 999999999;

  List<LedgerEntry> _entries = [];
  bool _loaded = false;
  Future<void>? _loading;

  bool get isLoaded => _loaded;

  List<LedgerEntry> get entries => List.unmodifiable(_entries);

  Future<void> ensureLoaded() => _loading ??= _load();

  @visibleForTesting
  void resetForTest() {
    _entries = [];
    _loaded = false;
    _loading = null;
  }

  LedgerEntry? byId(String? id) {
    if (id == null) return null;
    for (final e in _entries) {
      if (e.id == id) return e;
    }
    return null;
  }

  /// 이 구매 기록을 판 판매 기록 (없으면 null)
  LedgerEntry? saleOf(String buyId) {
    for (final e in _entries) {
      if (!e.isBuy && e.boughtId == buyId) return e;
    }
    return null;
  }

  /// 판매 기록에 이어진 구매 기록 (없거나 지워졌으면 null)
  LedgerEntry? purchaseOf(LedgerEntry sale) {
    final b = byId(sale.boughtId);
    return b != null && b.isBuy ? b : null;
  }

  /// 판매할 때 고를 수 있는 구매 기록: 아직 안 판 것 (+ 지금 고치는 판매에 이어진 것). 최근 것이 앞.
  List<LedgerEntry> unsoldPurchases({String? exceptSaleId}) {
    final sold = {
      for (final e in _entries)
        if (!e.isBuy && e.boughtId != null && e.id != exceptSaleId) e.boughtId!,
    };
    return _sorted(_entries.where((e) => e.isBuy && !sold.contains(e.id)));
  }

  /// 기록이 있는 해 + 올해. 최근 해가 앞.
  List<int> years({DateTime? now}) {
    final ys = {for (final e in _entries) e.date.year, (now ?? DateTime.now()).year}.toList()
      ..sort((a, b) => b.compareTo(a));
    return ys;
  }

  LedgerTotals totalsFor(int year) {
    final t = LedgerTotals();
    for (final e in _entries) {
      if (e.date.year != year) continue;
      t.add(e);
      if (!e.isBuy) {
        final b = purchaseOf(e);
        if (b != null) {
          t.profit += e.price - b.price;
          t.linkedSellCount++;
        }
      }
    }
    return t;
  }

  /// 전체 기간 합계
  LedgerTotals allTimeTotals() {
    final t = LedgerTotals();
    for (final e in _entries) {
      t.add(e);
    }
    return t;
  }

  /// 그 해의 기록을 월별 → 날짜별로 묶음. 최근 달·날짜가 앞.
  /// [kind]를 주면 그 종류만 (월 합계는 종류와 상관없이 그 달 전체).
  List<LedgerMonth> monthsFor(int year, {LedgerKind? kind}) {
    final months = <int, LedgerMonth>{};
    for (final e in _sorted(_entries.where((e) => e.date.year == year))) {
      final m = months.putIfAbsent(e.date.month, () => LedgerMonth(year, e.date.month));
      m.totals.add(e);
      if (kind != null && e.kind != kind) continue;
      final d = m.days.isNotEmpty && _sameDay(m.days.last.date, e.date) ? m.days.last : null;
      if (d != null) {
        d.entries.add(e);
      } else {
        m.days.add(LedgerDay(e.date)..entries.add(e));
      }
    }
    return months.values.where((m) => m.days.isNotEmpty).toList()..sort((a, b) => b.month.compareTo(a.month));
  }

  /// 기록부 안에서 찾기: 아티스트·앨범명·메모에 [query]가 들어 있는 기록 (모든 연도, 최근 것이 앞).
  /// 대소문자와 띄어쓰기는 무시합니다. ("다시부르기"로 "다시 부르기"도 찾음)
  List<LedgerEntry> search(String query) {
    final q = _norm(query);
    if (q.isEmpty) return const [];
    return _sorted(_entries.where((e) => _norm('${e.artist}\n${e.title}\n${e.memo ?? ''}').contains(q)));
  }

  static String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'\s+'), '');

  /// 새 기록 저장 또는 고치기 (같은 id가 있으면 바꿈)
  Future<void> save(LedgerEntry entry) async {
    await ensureLoaded();
    final i = _entries.indexWhere((e) => e.id == entry.id);
    if (i >= 0) {
      _entries[i] = entry;
    } else {
      _entries.add(entry);
    }
    await _commit();
  }

  Future<void> delete(String id) async {
    await ensureLoaded();
    _entries.removeWhere((e) => e.id == id);
    await _commit();
  }

  static String newId() => 'l${DateTime.now().microsecondsSinceEpoch}';

  static bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  /// 날짜 최근 순, 같은 날이면 나중에 적은 것이 앞
  static List<LedgerEntry> _sorted(Iterable<LedgerEntry> list) => list.toList()
    ..sort((a, b) {
      final c = b.date.compareTo(a.date);
      return c != 0 ? c : b.createdAt.compareTo(a.createdAt);
    });

  // ---------------- 저장 (나중에 Supabase로 바꿀 곳) ----------------

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    final out = <LedgerEntry>[];
    if (raw != null) {
      try {
        for (final e in (jsonDecode(raw) as Map)['entries'] as List) {
          try {
            out.add(LedgerEntry.fromJson(Map<String, dynamic>.from(e as Map)));
          } catch (_) {
            // 깨진 기록은 건너뜀
          }
        }
      } catch (_) {
        // 저장 내용이 통째로 깨졌으면 새로 시작
      }
    }
    _entries = out;
    _loaded = true;
    notifyListeners();
  }

  Future<void> _commit() async {
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode({'entries': _entries.map((e) => e.toJson()).toList()}));
  }
}
