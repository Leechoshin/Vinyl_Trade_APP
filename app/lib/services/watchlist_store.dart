import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/release.dart';

/// 관심 목록 폴더 하나
class WatchFolder {
  WatchFolder({required this.id, required this.name, required this.createdAt, List<SearchItem>? items})
      : items = items ?? [];

  factory WatchFolder.fromJson(Map<String, dynamic> j) => WatchFolder(
        id: j['id'] as String,
        name: j['name'] as String,
        createdAt: DateTime.tryParse(j['createdAt'] as String? ?? '') ?? DateTime.now(),
        items: [
          for (final e in (j['items'] as List? ?? const []))
            if (_tryItem(e) case final item?) item,
        ],
      );

  final String id;
  final String name;
  final DateTime createdAt;

  /// 최근에 넣은 음반이 앞쪽
  final List<SearchItem> items;

  bool get isDefault => id == WatchlistStore.defaultFolderId;

  bool contains(int releaseId) => items.any((e) => e.id == releaseId);

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'createdAt': createdAt.toIso8601String(),
        'items': items.map((e) => e.toJson()).toList(),
      };

  static SearchItem? _tryItem(Object? e) {
    try {
      return SearchItem.fromJson(Map<String, dynamic>.from(e as Map));
    } catch (_) {
      return null; // 깨진 항목은 건너뜀
    }
  }
}

/// 폴더 이름 검사 결과
enum FolderNameProblem { empty, tooLong, duplicate }

/// 관심 목록과 폴더.
///
/// 지금은 로그인이 없어서 폰 안(shared_preferences)에만 저장합니다.
/// 나중에 로그인을 붙이면 [_load]/[_save] 두 곳만 Supabase로 바꾸면 되도록 화면 코드와 분리해 두었습니다.
///
/// - 기본 폴더 "관심 목록"은 항상 있고 지울 수 없습니다.
/// - 폴더는 개수 제한 없이 만들 수 있고, 이름은 1~8자(한글·영어 모두 1글자 = 1자)입니다.
class WatchlistStore extends ChangeNotifier {
  WatchlistStore._();

  /// 앱 전체에서 하나만 씁니다. 바뀌면 화면들이 자동으로 다시 그려집니다.
  static final WatchlistStore instance = WatchlistStore._();

  static const defaultFolderId = 'default';
  static const defaultFolderName = '관심 목록';
  static const maxNameLength = 8;
  static const _key = 'watchlist_v1';

  List<WatchFolder> _folders = [];
  bool _loaded = false;
  Future<void>? _loading;

  /// 기본 폴더가 맨 앞, 나머지는 만든 순서
  List<WatchFolder> get folders => List.unmodifiable(_folders);

  WatchFolder get defaultFolder => _folders.firstWhere((f) => f.isDefault);

  bool get isLoaded => _loaded;

  /// 처음 한 번 폰에서 읽어 옵니다. 여러 번 불러도 괜찮습니다.
  Future<void> ensureLoaded() => _loading ??= _load();

  /// 테스트용: 메모리 상태를 비우고 다시 읽게 합니다.
  @visibleForTesting
  void resetForTest() {
    _folders = [];
    _loaded = false;
    _loading = null;
  }

  /// 어느 폴더에든 들어 있으면 true (별이 채워짐)
  bool isWatched(int releaseId) => _folders.any((f) => f.contains(releaseId));

  /// 이 음반이 들어 있는 폴더 id들
  Set<String> foldersContaining(int releaseId) =>
      {for (final f in _folders) if (f.contains(releaseId)) f.id};

  WatchFolder? folderById(String id) {
    for (final f in _folders) {
      if (f.id == id) return f;
    }
    return null;
  }

  /// 이름을 다듬고 문제가 있으면 알려 줍니다. (문제가 없으면 null)
  FolderNameProblem? checkName(String raw) {
    final name = normalizeName(raw);
    if (name.isEmpty) return FolderNameProblem.empty;
    if (name.characters.length > maxNameLength) return FolderNameProblem.tooLong;
    if (_folders.any((f) => f.name == name)) return FolderNameProblem.duplicate;
    return null;
  }

  static String normalizeName(String raw) => raw.trim().replaceAll(RegExp(r'\s+'), ' ');

  static String problemText(FolderNameProblem p) => switch (p) {
        FolderNameProblem.empty => '폴더 이름을 입력해 주세요',
        FolderNameProblem.tooLong => '$maxNameLength자 이내로 입력해 주세요',
        FolderNameProblem.duplicate => '같은 이름의 폴더가 이미 있어요',
      };

  /// 새 폴더를 만들고 돌려줍니다. 이름에 문제가 있으면 [ArgumentError].
  Future<WatchFolder> createFolder(String rawName) async {
    await ensureLoaded();
    final problem = checkName(rawName);
    if (problem != null) throw ArgumentError(problemText(problem));
    final now = DateTime.now();
    final folder = WatchFolder(
      id: 'f${now.microsecondsSinceEpoch}',
      name: normalizeName(rawName),
      createdAt: now,
    );
    _folders.add(folder);
    await _commit();
    return folder;
  }

  /// 폴더 삭제 (기본 "관심 목록"은 지울 수 없음). 안에 있던 음반도 이 폴더에서만 빠집니다.
  Future<void> deleteFolder(String id) async {
    await ensureLoaded();
    if (id == defaultFolderId) return;
    _folders.removeWhere((f) => f.id == id);
    await _commit();
  }

  Future<void> add(String folderId, SearchItem item) async {
    await ensureLoaded();
    final f = folderById(folderId);
    if (f == null || f.contains(item.id)) return;
    f.items.insert(0, item);
    await _commit();
  }

  Future<void> remove(String folderId, int releaseId) async {
    await ensureLoaded();
    final f = folderById(folderId);
    if (f == null) return;
    f.items.removeWhere((e) => e.id == releaseId);
    await _commit();
  }

  /// 모든 폴더에서 빼기 (별 해제)
  Future<void> removeEverywhere(int releaseId) async {
    await ensureLoaded();
    for (final f in _folders) {
      f.items.removeWhere((e) => e.id == releaseId);
    }
    await _commit();
  }

  /// 이 음반이 들어갈 폴더를 한 번에 정합니다. (폴더 고르기 창에서 사용)
  Future<void> setFolders(SearchItem item, Set<String> folderIds) async {
    await ensureLoaded();
    for (final f in _folders) {
      final want = folderIds.contains(f.id);
      final has = f.contains(item.id);
      if (want && !has) f.items.insert(0, item);
      if (!want && has) f.items.removeWhere((e) => e.id == item.id);
    }
    await _commit();
  }

  // ---------------- 저장 (나중에 Supabase로 바꿀 곳) ----------------

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    final out = <WatchFolder>[];
    if (raw != null) {
      try {
        for (final e in (jsonDecode(raw) as Map)['folders'] as List) {
          try {
            out.add(WatchFolder.fromJson(Map<String, dynamic>.from(e as Map)));
          } catch (_) {
            // 깨진 폴더는 건너뜀
          }
        }
      } catch (_) {
        // 저장 내용이 통째로 깨졌으면 새로 시작
      }
    }
    if (!out.any((f) => f.isDefault)) {
      out.insert(0, WatchFolder(id: defaultFolderId, name: defaultFolderName, createdAt: DateTime.now()));
    } else {
      // 기본 폴더는 항상 맨 앞
      final d = out.firstWhere((f) => f.isDefault);
      out
        ..remove(d)
        ..insert(0, d);
    }
    _folders = out;
    _loaded = true;
    notifyListeners();
  }

  Future<void> _commit() async {
    notifyListeners(); // 화면은 바로 바뀌고, 저장은 뒤따라 합니다
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode({'folders': _folders.map((f) => f.toJson()).toList()}));
  }
}
