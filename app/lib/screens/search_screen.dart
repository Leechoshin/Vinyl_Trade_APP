import 'package:material_ui/material_ui.dart';

import '../models/release.dart';
import '../services/api.dart';
import '../services/recent_store.dart';
import '../widgets/discogs_attribution.dart';
import 'release_screen.dart';

/// 첫 화면: 검색창 + 결과 목록. 검색 전에는 최근 본 음반.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _query = TextEditingController();
  final _scroll = ScrollController();
  List<SearchItem> _items = [];
  List<SearchItem> _recent = [];
  int _page = 1;
  int _pages = 1;
  bool _loading = false;
  String? _error;
  String _lastQuery = '';

  @override
  void initState() {
    super.initState();
    _loadRecent();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 300) _loadMore();
    });
  }

  @override
  void dispose() {
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadRecent() async {
    final r = await RecentStore.load();
    if (mounted) setState(() => _recent = r);
  }

  Future<void> _search() async {
    final q = _query.text.trim();
    if (q.length < 2) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
      _items = [];
      _lastQuery = q;
    });
    try {
      final page = await Api.search(q);
      setState(() {
        _items = page.items;
        _page = page.page;
        _pages = page.pages;
      });
    } catch (e) {
      setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _page >= _pages || _page >= 10 || _lastQuery.isEmpty) return;
    setState(() => _loading = true);
    try {
      final page = await Api.search(_lastQuery, page: _page + 1);
      setState(() {
        _items = [..._items, ...page.items];
        _page = page.page;
        _pages = page.pages;
      });
    } catch (_) {
      // 다음 페이지 실패는 조용히 넘어감
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(SearchItem item) async {
    await RecentStore.add(item);
    if (!mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => ReleaseScreen(item: item)));
    _loadRecent();
  }

  @override
  Widget build(BuildContext context) {
    final showRecent = _lastQuery.isEmpty;
    final list = showRecent ? _recent : _items;

    return Scaffold(
      appBar: AppBar(
        title: const Text('컬렉팅바이닐'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(64),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: TextField(
              controller: _query,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                hintText: '아티스트나 앨범명',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () => setState(() {
                          _query.clear();
                          _lastQuery = '';
                          _items = [];
                          _error = null;
                        }),
                      ),
                filled: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none),
                contentPadding: EdgeInsets.zero,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: Builder(builder: (context) {
              if (_error != null) return Center(child: Text(_error!));
              if (_loading && list.isEmpty) return const Center(child: CircularProgressIndicator());
              if (list.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(
                      showRecent ? '찾고 싶은 LP를 검색해 보세요.\n시세와 파는 곳을 한 번에 보여 드려요.' : '검색 결과가 없어요',
                      textAlign: TextAlign.center,
                    ),
                  ),
                );
              }
              return ListView.builder(
                controller: _scroll,
                itemCount: list.length + (showRecent ? 1 : 0),
                itemBuilder: (context, i) {
                  if (showRecent && i == 0) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 8, 0),
                      child: Row(children: [
                        Text('최근 본 음반', style: Theme.of(context).textTheme.titleSmall),
                        const Spacer(),
                        TextButton(
                          onPressed: () async {
                            await RecentStore.clear();
                            _loadRecent();
                          },
                          child: const Text('지우기'),
                        ),
                      ]),
                    );
                  }
                  final item = list[showRecent ? i - 1 : i];
                  return ListTile(
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: item.thumb == null
                          ? const SizedBox(width: 56, height: 56, child: Icon(Icons.album))
                          : Image.network(item.thumb!, width: 56, height: 56, fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => const SizedBox(width: 56, height: 56, child: Icon(Icons.album))),
                    ),
                    title: Text('${item.artist} - ${item.title}', maxLines: 2, overflow: TextOverflow.ellipsis),
                    subtitle: Text(item.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                    onTap: () => _open(item),
                  );
                },
              );
            }),
          ),
          if (_lastQuery.isNotEmpty && _items.isNotEmpty)
            DataProvidedByDiscogs(
              url: 'https://www.discogs.com/search/?type=release&format=Vinyl&q=${Uri.encodeComponent(_lastQuery)}',
            ),
          const DiscogsDisclaimer(),
        ],
      ),
    );
  }
}
