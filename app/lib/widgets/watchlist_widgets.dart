import 'package:material_ui/material_ui.dart';

import '../models/release.dart';
import '../services/watchlist_store.dart';

/// 별 색 (LP 라벨 느낌의 호박색)
const starColor = Color(0xFFE89634);

/// 관심 목록 별 버튼.
/// - 폴더가 "관심 목록" 하나뿐이면: 누를 때마다 넣기/빼기
/// - 내가 만든 폴더가 있으면: 어느 폴더에 넣을지 고르는 창이 뜸
class StarButton extends StatelessWidget {
  const StarButton({super.key, required this.item, this.size = 24, this.onImage = false});

  final SearchItem item;
  final double size;

  /// 앨범 사진 위에 올릴 때 true (어두운 동그라미 배경을 깔아 잘 보이게)
  final bool onImage;

  @override
  Widget build(BuildContext context) {
    final store = WatchlistStore.instance;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final on = store.isWatched(item.id);
        final icon = Icon(
          on ? Icons.star_rounded : Icons.star_outline_rounded,
          size: size,
          color: on ? starColor : (onImage ? Colors.white : Theme.of(context).colorScheme.onSurfaceVariant),
        );
        return Semantics(
          button: true,
          label: on ? '관심 목록에서 빼기' : '관심 목록에 넣기',
          child: InkResponse(
            onTap: () => onStarPressed(context, item),
            radius: size,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: onImage
                  ? DecoratedBox(
                      decoration: const BoxDecoration(color: Color(0x99000000), shape: BoxShape.circle),
                      child: Padding(padding: const EdgeInsets.all(2), child: icon),
                    )
                  : icon,
            ),
          ),
        );
      },
    );
  }
}

Future<void> onStarPressed(BuildContext context, SearchItem item) async {
  final store = WatchlistStore.instance;
  await store.ensureLoaded();
  if (!context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);

  if (store.folders.length == 1) {
    // 폴더가 기본 "관심 목록"뿐이면 바로 넣기/빼기
    final d = store.defaultFolder;
    final had = d.contains(item.id);
    if (had) {
      await store.remove(d.id, item.id);
    } else {
      await store.add(d.id, item);
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(had ? '관심 목록에서 뺐어요' : '관심 목록에 넣었어요'),
        duration: const Duration(seconds: 2),
        action: SnackBarAction(
          label: '되돌리기',
          onPressed: () => had ? store.add(d.id, item) : store.remove(d.id, item.id),
        ),
      ));
    return;
  }

  await showFolderPicker(context, item);
}

/// 이 음반을 넣을 폴더를 고르는 창 (여러 개 고를 수 있음)
Future<void> showFolderPicker(BuildContext context, SearchItem item) async {
  final store = WatchlistStore.instance;
  final current = store.foldersContaining(item.id);
  // 아직 아무 데도 없으면 기본 "관심 목록"을 미리 체크해 둠
  final selected = current.isEmpty ? {WatchlistStore.defaultFolderId} : {...current};

  final result = await showModalBottomSheet<Set<String>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) => ListenableBuilder(
        listenable: store,
        builder: (ctx, _) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.7),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
                  child: Text('어느 폴더에 넣을까요?', style: Theme.of(ctx).textTheme.titleMedium),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                  child: Text('${item.artist} - ${item.title}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(ctx).textTheme.bodySmall),
                ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final f in store.folders)
                        CheckboxListTile(
                          value: selected.contains(f.id),
                          onChanged: (v) => setSheet(() => v == true ? selected.add(f.id) : selected.remove(f.id)),
                          secondary: Icon(f.isDefault ? Icons.star_rounded : Icons.folder_outlined,
                              color: f.isDefault ? starColor : null),
                          title: Text(f.name),
                          subtitle: Text('${f.items.length}장'),
                        ),
                      ListTile(
                        leading: const Icon(Icons.create_new_folder_outlined),
                        title: const Text('새 폴더 만들기'),
                        onTap: () async {
                          final f = await showCreateFolderDialog(ctx);
                          if (f != null) setSheet(() => selected.add(f.id));
                        },
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                  child: FilledButton(
                    onPressed: () => Navigator.pop(ctx, selected),
                    child: const Text('완료'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  if (result == null) return; // 그냥 닫으면 아무것도 바꾸지 않음
  await store.setFolders(item, result);
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(result.isEmpty ? '관심 목록에서 뺐어요' : '${result.length}개 폴더에 담았어요'),
      duration: const Duration(seconds: 2),
    ));
}

/// 새 폴더 이름을 묻는 창. 만들면 그 폴더를, 취소하면 null.
Future<WatchFolder?> showCreateFolderDialog(BuildContext context) {
  return showDialog<WatchFolder>(context: context, builder: (_) => const _CreateFolderDialog());
}

class _CreateFolderDialog extends StatefulWidget {
  const _CreateFolderDialog();

  @override
  State<_CreateFolderDialog> createState() => _CreateFolderDialogState();
}

class _CreateFolderDialogState extends State<_CreateFolderDialog> {
  final _name = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final store = WatchlistStore.instance;
    final problem = store.checkName(_name.text);
    if (problem != null) {
      setState(() => _error = WatchlistStore.problemText(problem));
      return;
    }
    setState(() => _saving = true);
    final folder = await store.createFolder(_name.text);
    if (mounted) Navigator.pop(context, folder);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('새 폴더'),
      content: TextField(
        controller: _name,
        autofocus: true,
        // 8자까지만 입력됨. 한글은 글자 조합이 끝난 뒤에 잘라서 입력이 깨지지 않음.
        maxLength: WatchlistStore.maxNameLength,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        decoration: InputDecoration(
          labelText: '폴더 이름',
          hintText: '예: 재즈, City Pop',
          errorText: _error,
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('취소')),
        FilledButton(onPressed: _saving ? null : _submit, child: const Text('만들기')),
      ],
    );
  }
}

/// 폴더 삭제 확인. 지우기로 하면 true.
Future<bool> confirmDeleteFolder(BuildContext context, WatchFolder folder) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('"${folder.name}" 폴더를 지울까요?'),
      content: Text(folder.items.isEmpty
          ? '빈 폴더예요.'
          : '안에 있는 ${folder.items.length}장도 이 폴더에서 빠져요.\n(다른 폴더에 담긴 음반은 그대로 남아요)'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('지우기'),
        ),
      ],
    ),
  );
  if (ok != true) return false;
  await WatchlistStore.instance.deleteFolder(folder.id);
  return true;
}

/// 음반 한 줄: 앨범 사진(왼쪽 위에 별) + 아티스트·제목 + 발매 정보
class ReleaseTile extends StatelessWidget {
  const ReleaseTile({super.key, required this.item, required this.onTap, this.trailing, this.onLongPress});

  final SearchItem item;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final Widget? trailing;

  static const _thumb = 64.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = Container(
      width: _thumb,
      height: _thumb,
      color: scheme.surfaceContainerHighest,
      child: Icon(Icons.album, color: scheme.onSurfaceVariant),
    );
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(children: [
          SizedBox(
            width: _thumb,
            height: _thumb,
            child: Stack(clipBehavior: Clip.none, children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: item.thumb == null
                    ? placeholder
                    : Image.network(item.thumb!,
                        width: _thumb, height: _thumb, fit: BoxFit.cover, errorBuilder: (_, __, ___) => placeholder),
              ),
              // 왼쪽 위 별
              Positioned(left: -8, top: -8, child: StarButton(item: item, size: 18, onImage: true)),
            ]),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(item.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
              Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleSmall),
              if (item.subtitle.isNotEmpty)
                Text(item.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
            ]),
          ),
          if (trailing != null) trailing!,
        ]),
      ),
    );
  }
}
