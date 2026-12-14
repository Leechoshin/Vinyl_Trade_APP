import 'package:material_ui/material_ui.dart';

import '../models/release.dart';
import '../services/api.dart';
import '../services/recent_store.dart';
import '../services/watchlist_store.dart';
import '../widgets/discogs_attribution.dart';
import '../widgets/watchlist_widgets.dart';
import 'new_releases_screen.dart';
import 'splash_screen.dart';
import 'watchlist_screen.dart';
import '../util/notice.dart';

/// 시작 화면 다음에 뜨는 홈 화면.
/// - 가운데 검색창. 검색하면 검색창이 위로 올라가고 결과가 아래에 나옴
/// - 검색창 밑: '새로 발매한 LP' 버튼 (누른 신보는 Discogs 에서 바로 검색)
/// - 그 밑: 최근 검색한 바이닐 6개 (누르면 바로 상세 화면)
/// - 왼쪽 위 + : 관심 목록(안에서 폴더 만들기·지우기), 나의 음반 기록부
/// - 검색 결과마다 앨범 사진 왼쪽 위에 ☆ (누르면 관심 목록에 담김)
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  /// 홈 화면에 보여 줄 최근 검색 개수
  static const recentShown = 6;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _query = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  List<SearchItem> _items = [];
  List<SearchItem> _recent = [];
  int _page = 1;
  int _pages = 1;
  bool _loading = false;
  String? _error;
  String _lastQuery = '';

  bool get _searched => _lastQuery.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _loadRecent();
    WatchlistStore.instance.ensureLoaded();
    _scroll.addListener(() {
      if (_scroll.hasClients && _scroll.position.pixels > _scroll.position.maxScrollExtent - 300) _loadMore();
    });
  }

  @override
  void dispose() {
    _query.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadRecent() async {
    final r = await RecentStore.load();
    if (mounted) setState(() => _recent = r.take(SearchScreen.recentShown).toList());
  }

  Future<void> _search() async {
    final q = _query.text.trim();
    if (q.length < 2) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(notice('두 글자 이상 입력해 주세요'));
      return;
    }
    _focus.unfocus();
    setState(() {
      _loading = true;
      _error = null;
      _items = [];
      _lastQuery = q;
    });
    try {
      final page = await Api.search(q);
      if (!mounted || _lastQuery != q) return;
      setState(() {
        _items = page.items;
        _page = page.page;
        _pages = page.pages;
      });
    } catch (e) {
      if (mounted && _lastQuery == q) setState(() => _error = errorText(e));
    } finally {
      if (mounted && _lastQuery == q) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _page >= _pages || _page >= 10 || !_searched) return;
    final q = _lastQuery;
    setState(() => _loading = true);
    try {
      final page = await Api.search(q, page: _page + 1);
      if (!mounted || _lastQuery != q) return;
      setState(() {
        _items = [..._items, ...page.items];
        _page = page.page;
        _pages = page.pages;
      });
    } catch (_) {
      // 다음 페이지 실패는 조용히 넘어감
    } finally {
      if (mounted && _lastQuery == q) setState(() => _loading = false);
    }
  }

  /// '새로 발매한 LP' 화면 열기. 앨범을 고르면 그 앨범을 Discogs 에서 검색
  Future<void> _openNewReleases() async {
    final q = await NewReleasesScreen.open(context);
    if (!mounted || q == null || q.trim().isEmpty) return;
    _query.text = q;
    await _search();
  }

  /// 검색창을 비우고 처음 화면(가운데 검색창 + 최근 검색)으로
  void _reset() {
    setState(() {
      _query.clear();
      _lastQuery = '';
      _items = [];
      _error = null;
      _loading = false;
    });
  }

  Future<void> _open(SearchItem item) async {
    await openRelease(context, item);
    _loadRecent();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // 결과 화면에서 뒤로 가기를 누르면 앱이 꺼지지 않고 처음 화면으로
      canPop: !_searched,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _reset();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: '관심 목록 · 기록부',
            icon: const Icon(Icons.add),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WatchlistScreen())),
          ),
          centerTitle: true,
          title: const Text('컬렉팅바이닐', style: TextStyle(fontFamily: SplashScreen.retroFont, fontSize: 24)),
        ),
        body: SafeArea(
          top: false,
          child: LayoutBuilder(builder: (context, box) {
            // 처음에는 검색창을 화면 가운데쯤(위에서 22%)에, 검색하면 맨 위로 부드럽게 올림
            final topGap = _searched ? 8.0 : box.maxHeight * 0.22;
            return Column(children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                height: topGap,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _searchField(context),
              ),
              if (!_searched)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: FilledButton.tonalIcon(
                    onPressed: _openNewReleases,
                    icon: const Icon(Icons.new_releases_outlined),
                    label: const Text(NewReleasesScreen.title),
                  ),
                ),
              Expanded(child: _searched ? _results(context) : _recentSection(context)),
              if (_searched && _items.isNotEmpty)
                DataProvidedByDiscogs(
                  url: 'https://www.discogs.com/search/?type=release&format=Vinyl&q=${Uri.encodeComponent(_lastQuery)}',
                ),
              const DiscogsDisclaimer(),
            ]);
          }),
        ),
      ),
    );
  }

  Widget _searchField(BuildContext context) {
    return TextField(
      controller: _query,
      focusNode: _focus,
      textInputAction: TextInputAction.search,
      onSubmitted: (_) => _search(),
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        hintText: '아티스트·앨범명 (한글, 영어)',
        prefixIcon: const Icon(Icons.search),
        suffixIcon: _query.text.isEmpty && !_searched
            ? null
            : IconButton(tooltip: '지우기', icon: const Icon(Icons.clear), onPressed: _reset),
        filled: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none),
        contentPadding: const EdgeInsets.symmetric(vertical: 16),
      ),
    );
  }

  Widget _recentSection(BuildContext context) {
    final text = Theme.of(context).textTheme;
    if (_recent.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(32),
        child: Text(
          '찾고 싶은 LP를 검색해 보세요.\n시세와 파는 곳을 한 번에 보여 드려요.',
          textAlign: TextAlign.center,
          style: text.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.only(top: 20, bottom: 16),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 8, 4),
          child: Row(children: [
            Text('최근 검색한 바이닐', style: text.titleSmall),
            const Spacer(),
            TextButton(
              onPressed: () async {
                await RecentStore.clear();
                _loadRecent();
              },
              child: const Text('전체 지우기'),
            ),
          ]),
        ),
        for (final item in _recent)
          ReleaseTile(
            item: item,
            onTap: () => _open(item),
            trailing: IconButton(
              tooltip: '최근 검색에서 지우기',
              icon: const Icon(Icons.close, size: 18),
              onPressed: () async {
                await RecentStore.remove(item.id);
                _loadRecent();
              },
            ),
          ),
      ],
    );
  }

  Widget _results(BuildContext context) {
    if (_error != null) {
      return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center)));
    }
    if (_loading && _items.isEmpty) return const Center(child: CircularProgressIndicator());
    if (_items.isEmpty) {
      // Discogs는 해외 사이트라 한국 음반도 영어 이름으로만 올라간 경우가 많아요
      final korean = RegExp(r'[ㄱ-ㅎㅏ-ㅣ가-힣]').hasMatch(_lastQuery);
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            korean
                ? '검색 결과가 없어요.\n\nDiscogs(해외 음반 정보 사이트)에는 한국 음반도 영어로만 올라간 경우가 많아요.\n'
                    '영어 이름으로도 찾아보세요. (예: 아이유 → IU, 김광석 → Kim Kwang Seok)'
                : '검색 결과가 없어요',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.only(top: 8),
      itemCount: _items.length + (_loading ? 1 : 0),
      itemBuilder: (context, i) {
        if (i == _items.length) {
          return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
        }
        final item = _items[i];
        return ReleaseTile(item: item, onTap: () => _open(item));
      },
    );
  }
}
