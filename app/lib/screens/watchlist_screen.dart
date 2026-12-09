import 'package:material_ui/material_ui.dart';

import '../models/release.dart';
import '../services/ledger_store.dart';
import '../services/recent_store.dart';
import '../services/watchlist_store.dart';
import '../util/format.dart';
import '../widgets/watchlist_widgets.dart';
import 'ledger_screen.dart';
import 'release_screen.dart';

/// 홈 화면 왼쪽 위 + 버튼으로 들어오는 화면: 관심 목록, 나의 음반 기록부
/// (폴더는 관심 목록 안에서 만들고 지움)
class WatchlistScreen extends StatelessWidget {
  const WatchlistScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = WatchlistStore.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('관심 목록 · 기록부')),
      body: FutureBuilder(
        future: store.ensureLoaded(),
        builder: (context, snap) {
          if (!store.isLoaded) return const Center(child: CircularProgressIndicator());
          return ListenableBuilder(
            listenable: store,
            builder: (context, _) {
              final d = store.defaultFolder;
              final folderCount = store.folders.length - 1;
              return ListView(
                children: [
                  ListTile(
                    contentPadding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    leading: CircleAvatar(
                      backgroundColor: starColor.withValues(alpha: 0.18),
                      child: const Icon(Icons.star_rounded, color: starColor),
                    ),
                    title: Text(d.name),
                    subtitle: Text('${d.items.length}장${folderCount > 0 ? ' · 폴더 $folderCount개' : ''}'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => FolderScreen(folderId: d.id)),
                    ),
                  ),
                  const _LedgerTile(),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

/// 맨 위 "나의 음반 기록부" 칸 (올해 구매 합계를 미리 보여 줌)
class _LedgerTile extends StatelessWidget {
  const _LedgerTile();

  @override
  Widget build(BuildContext context) {
    final store = LedgerStore.instance;
    store.ensureLoaded();
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final year = DateTime.now().year;
        final t = store.totalsFor(year);
        return ListTile(
          contentPadding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          leading: CircleAvatar(
            backgroundColor: scheme.primaryContainer,
            child: Icon(Icons.menu_book_outlined, color: scheme.onPrimaryContainer),
          ),
          title: const Text('나의 음반 기록부'),
          subtitle: Text(!store.isLoaded || t.isEmpty
              ? '산 음반·판 음반과 가격을 가계부처럼 적어요'
              : '$year년 구매 ${t.buyCount}장 ${won(t.buyTotal)}'
                  '${t.sellCount > 0 ? ' · 판매 ${t.sellCount}장' : ''}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LedgerScreen())),
        );
      },
    );
  }
}

/// 폴더 하나 안의 음반들
class FolderScreen extends StatelessWidget {
  const FolderScreen({super.key, required this.folderId});

  final String folderId;

  @override
  Widget build(BuildContext context) {
    final store = WatchlistStore.instance;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final folder = store.folderById(folderId);
        if (folder == null) {
          // 방금 지운 폴더
          return Scaffold(appBar: AppBar(), body: const Center(child: Text('지워진 폴더예요')));
        }
        return Scaffold(
          appBar: AppBar(
            title: Text(folder.name),
            actions: [
              if (!folder.isDefault)
                IconButton(
                  tooltip: '폴더 지우기',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    if (await confirmDeleteFolder(context, folder) && context.mounted) Navigator.pop(context);
                  },
                ),
            ],
          ),
          // 폴더 만들기는 관심 목록 안에서만
          floatingActionButton: folder.isDefault
              ? FloatingActionButton.extended(
                  onPressed: () => _createFolder(context),
                  icon: const Icon(Icons.create_new_folder_outlined),
                  label: const Text('새 폴더'),
                )
              : null,
          body: _body(context, folder),
        );
      },
    );
  }

  Widget _body(BuildContext context, WatchFolder folder) {
    final store = WatchlistStore.instance;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final subFolders = folder.isDefault ? store.folders.where((f) => !f.isDefault).toList() : <WatchFolder>[];

    Widget header(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
          child: Text(t, style: text.titleSmall?.copyWith(color: scheme.onSurfaceVariant)),
        );

    return ListView(
      padding: EdgeInsets.only(bottom: folder.isDefault ? 96 : 16),
      children: [
        if (subFolders.isNotEmpty) ...[
          header('내 폴더'),
          for (final f in subFolders)
            ListTile(
              leading: CircleAvatar(
                backgroundColor: scheme.secondaryContainer,
                child: const Icon(Icons.folder_outlined),
              ),
              title: Text(f.name),
              subtitle: Text('${f.items.length}장'),
              trailing: IconButton(
                tooltip: '폴더 지우기',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => confirmDeleteFolder(context, f),
              ),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FolderScreen(folderId: f.id))),
            ),
          const Divider(height: 24),
          header('담은 음반'),
        ],
        if (folder.items.isEmpty)
          Padding(
            padding: const EdgeInsets.all(32),
            child: Text(
              '아직 담은 음반이 없어요.\n검색 결과에서 ☆을 눌러 담아 보세요.'
              '${folder.isDefault && subFolders.isEmpty ? '\n\n아래 "새 폴더"로 나만의 폴더를 만들면\n☆을 누를 때 넣을 폴더를 고를 수 있어요.' : ''}',
              textAlign: TextAlign.center,
            ),
          ),
        for (final item in folder.items)
          Dismissible(
            key: ValueKey('${folder.id}-${item.id}'),
            direction: DismissDirection.endToStart,
            background: Container(
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 24),
              color: scheme.errorContainer,
              child: const Icon(Icons.remove_circle_outline),
            ),
            onDismissed: (_) => _removeWithUndo(context, folder, item),
            child: ReleaseTile(
              item: item,
              onTap: () => openRelease(context, item, remember: false),
              trailing: IconButton(
                tooltip: '이 폴더에서 빼기',
                icon: const Icon(Icons.close),
                onPressed: () => _removeWithUndo(context, folder, item),
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _createFolder(BuildContext context) async {
    final f = await showCreateFolderDialog(context);
    if (f != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('"${f.name}" 폴더를 만들었어요')));
    }
  }

  void _removeWithUndo(BuildContext context, WatchFolder folder, SearchItem item) {
    final store = WatchlistStore.instance;
    store.remove(folder.id, item.id);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('"${folder.name}"에서 뺐어요'),
        action: SnackBarAction(label: '되돌리기', onPressed: () => store.add(folder.id, item)),
      ));
  }
}

/// 음반 상세 화면 열기. [remember]가 true면 홈 화면 "최근 검색한 바이닐"에도 기록.
Future<void> openRelease(BuildContext context, SearchItem item, {bool remember = true}) async {
  if (remember) await RecentStore.add(item);
  if (!context.mounted) return;
  await Navigator.push(context, MaterialPageRoute(builder: (_) => ReleaseScreen(item: item)));
}
