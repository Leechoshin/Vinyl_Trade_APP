import 'package:material_ui/material_ui.dart';

import '../models/release.dart';
import '../services/ledger_store.dart';
import '../services/recent_store.dart';
import '../services/watchlist_store.dart';
import '../util/format.dart';
import '../widgets/watchlist_widgets.dart';
import 'ledger_screen.dart';
import 'release_screen.dart';

/// 홈 화면 왼쪽 위 + 버튼으로 들어오는 화면: 나의 음반 기록부, 관심 목록과 내가 만든 폴더들
class WatchlistScreen extends StatelessWidget {
  const WatchlistScreen({super.key, this.startWithNewFolder = false});

  /// true면 화면이 열리자마자 새 폴더 이름 묻는 창을 띄움
  final bool startWithNewFolder;

  @override
  Widget build(BuildContext context) {
    final store = WatchlistStore.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('관심 목록 · 폴더')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _create(context),
        icon: const Icon(Icons.create_new_folder_outlined),
        label: const Text('새 폴더'),
      ),
      body: FutureBuilder(
        future: store.ensureLoaded(),
        builder: (context, snap) {
          if (!store.isLoaded) return const Center(child: CircularProgressIndicator());
          return ListenableBuilder(
            listenable: store,
            builder: (context, _) {
              final folders = store.folders;
              Widget folderTile(WatchFolder f) => ListTile(
                    leading: CircleAvatar(
                      backgroundColor: f.isDefault
                          ? starColor.withValues(alpha: 0.18)
                          : Theme.of(context).colorScheme.secondaryContainer,
                      child: Icon(f.isDefault ? Icons.star_rounded : Icons.folder_outlined,
                          color: f.isDefault ? starColor : null),
                    ),
                    title: Text(f.name),
                    subtitle: Text('${f.items.length}장'),
                    trailing: f.isDefault
                        ? null
                        : IconButton(
                            tooltip: '폴더 지우기',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => confirmDeleteFolder(context, f),
                          ),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => FolderScreen(folderId: f.id)),
                    ),
                  );
              return ListView(
                padding: const EdgeInsets.only(bottom: 96),
                children: [
                  // 순서: 관심 목록 → 나의 음반 기록부 → 내가 만든 폴더들
                  for (final f in folders.where((f) => f.isDefault)) folderTile(f),
                  const _LedgerTile(),
                  const Divider(height: 1),
                  for (final f in folders.where((f) => !f.isDefault)) folderTile(f),
                  if (folders.length == 1)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        '아래 "새 폴더"를 눌러 나만의 폴더를 만들어 보세요.\n'
                        '폴더가 생기면 검색 결과의 ☆을 누를 때 넣을 폴더를 고를 수 있어요.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _create(BuildContext context) async {
    final f = await showCreateFolderDialog(context);
    if (f != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('"${f.name}" 폴더를 만들었어요')));
    }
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
          body: folder.items.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Text('아직 담은 음반이 없어요.\n검색 결과에서 ☆을 눌러 담아 보세요.', textAlign: TextAlign.center),
                  ),
                )
              : ListView.builder(
                  itemCount: folder.items.length,
                  itemBuilder: (context, i) {
                    final item = folder.items[i];
                    return Dismissible(
                      key: ValueKey('${folder.id}-${item.id}'),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 24),
                        color: Theme.of(context).colorScheme.errorContainer,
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
                    );
                  },
                ),
        );
      },
    );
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
