import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/new_release.dart';
import '../services/api.dart';

/// 새로 발매한 LP (MusicBrainz).
/// - 오늘부터 하루씩 거슬러 올라가며 그날 나온 바이닐 LP 를 날짜별로 묶어 보여 줌
/// - 아래로 내리면 더 이전 날짜를 불러옴 (최근 [maxDaysBack]일까지)
/// - 위쪽 버튼으로 전체 / 국내 발매만 고르기
/// - 앨범을 누르면 홈 화면으로 돌아가 그 앨범을 Discogs 에서 검색 (시세는 Discogs 시세만 사용)
class NewReleasesScreen extends StatefulWidget {
  const NewReleasesScreen({super.key});

  /// 화면 이름 (홈 버튼과 제목에 같이 씀)
  static const title = '새로 발매한 LP';

  /// 며칠 전까지 볼 수 있는지
  static const maxDaysBack = 60;

  /// 한 번 불러올 때 최소 이만큼은 채우려고 함
  static const _batchItems = 12;

  /// 한 번 불러올 때 최대 며칠까지 살펴보는지 (신보가 적은 날이 이어질 때 너무 오래 걸리지 않게)
  static const _batchDays = 7;

  /// 앨범을 고르면 이 화면은 Discogs 검색어를 돌려주며 닫혀요.
  static Future<String?> open(BuildContext context) =>
      Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const NewReleasesScreen()));

  @override
  State<NewReleasesScreen> createState() => _NewReleasesScreenState();
}

class _NewReleasesScreenState extends State<NewReleasesScreen> {
  final _scroll = ScrollController();
  final List<NewReleaseDay> _days = [];
  late DateTime _today;
  late DateTime _next; // 다음에 불러올 날짜
  bool _koreaOnly = false;
  bool _loading = false;
  String? _error;
  int _generation = 0; // 전체/국내를 바꾸면 이전 요청 결과는 버림

  bool get _reachedEnd => _today.difference(_next).inDays >= NewReleasesScreen.maxDaysBack;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.hasClients && _scroll.position.pixels > _scroll.position.maxScrollExtent - 400) _loadMore();
    });
    _restart();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _restart() {
    final now = DateTime.now();
    _today = DateTime(now.year, now.month, now.day);
    setState(() {
      _generation++;
      _days.clear();
      _next = _today;
      _error = null;
      _loading = false;
    });
    _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loading || _reachedEnd || _error != null) return;
    final gen = _generation;
    setState(() => _loading = true);
    var added = 0;
    try {
      for (var i = 0; i < NewReleasesScreen._batchDays && added < NewReleasesScreen._batchItems && !_reachedEnd; i++) {
        final day = await Api.newReleases(_next, koreaOnly: _koreaOnly);
        if (!mounted || gen != _generation) return;
        setState(() {
          if (day.items.isNotEmpty) _days.add(NewReleaseDay(_next, day.items));
          _next = _next.subtract(const Duration(days: 1));
        });
        added += day.items.length;
      }
    } catch (e) {
      if (mounted && gen == _generation) setState(() => _error = errorText(e));
    } finally {
      if (mounted && gen == _generation) setState(() => _loading = false);
    }
    // 화면이 아직 다 안 찼으면 (스크롤이 안 생기면) 한 번 더
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || gen != _generation || _loading) return;
      if (_scroll.hasClients && _scroll.position.maxScrollExtent <= 0) _loadMore();
    });
  }

  void _retry() {
    setState(() => _error = null);
    _loadMore();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text(NewReleasesScreen.title)),
      body: SafeArea(
        top: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('전체'), icon: Icon(Icons.public)),
                ButtonSegment(value: true, label: Text('국내 발매')),
              ],
              selected: {_koreaOnly},
              showSelectedIcon: false,
              onSelectionChanged: (s) {
                _koreaOnly = s.first;
                _restart();
              },
            ),
          ),
          Expanded(child: _list(context)),
          const _MusicBrainzCredit(),
        ]),
      ),
    );
  }

  Widget _list(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rows = <Widget>[];
    for (final day in _days) {
      rows.add(_DayHeader(day: day, today: _today));
      for (final item in day.items) {
        rows.add(_NewReleaseTile(item: item, onTap: () => Navigator.pop(context, item.searchQuery)));
      }
    }

    Widget? footer;
    if (_error != null) {
      footer = Padding(
        padding: const EdgeInsets.all(24),
        child: Column(children: [
          Text(_error!, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: _retry, child: const Text('다시 시도')),
        ]),
      );
    } else if (_loading) {
      footer = Padding(
        padding: const EdgeInsets.all(24),
        child: Column(children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 12),
          Text(
            '${_next.month}월 ${_next.day}일 발매 음반을 찾는 중…',
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
          ),
        ]),
      );
    } else if (_reachedEnd) {
      footer = Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          _days.isEmpty
              ? '최근 ${NewReleasesScreen.maxDaysBack}일 동안 등록된 신보가 없어요.'
              : '최근 ${NewReleasesScreen.maxDaysBack}일 신보를 모두 봤어요.',
          textAlign: TextAlign.center,
          style: TextStyle(color: scheme.onSurfaceVariant),
        ),
      );
    } else {
      // 더 불러올 수 있지만 아직 안 불러온 상태 (스크롤하면 불러옴). 버튼도 둠
      footer = Center(
        child: TextButton(onPressed: _loadMore, child: const Text('이전 날짜 더 보기')),
      );
    }

    return RefreshIndicator(
      onRefresh: () async => _restart(),
      child: ListView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (_days.isNotEmpty || _loading)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text(
                '앨범을 누르면 Discogs 시세를 찾아 드려요.',
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
              ),
            ),
          ...rows,
          footer,
        ],
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.day, required this.today});

  final NewReleaseDay day;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      color: scheme.surfaceContainerHigh,
      child: Row(children: [
        Icon(Icons.calendar_today, size: 16, color: scheme.primary),
        const SizedBox(width: 8),
        Expanded(child: Text(dayHeader(day.date, today), style: Theme.of(context).textTheme.titleSmall)),
        Text('${day.items.length}장', style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12)),
      ]),
    );
  }
}

class _NewReleaseTile extends StatelessWidget {
  const _NewReleaseTile({required this.item, required this.onTap});

  final NewRelease item;
  final VoidCallback onTap;

  static const _thumb = 64.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final placeholder = Container(
      width: _thumb,
      height: _thumb,
      color: scheme.surfaceContainerHighest,
      child: Icon(Icons.album, color: scheme.onSurfaceVariant),
    );
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: item.cover == null
                ? placeholder
                : Image.network(
                    item.cover!,
                    width: _thumb,
                    height: _thumb,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => placeholder,
                    loadingBuilder: (_, child, progress) => progress == null ? child : placeholder,
                  ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(item.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: text.bodySmall),
              Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: text.titleSmall),
              if (item.subtitle.isNotEmpty)
                Text(item.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
            ]),
          ),
          Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
        ]),
      ),
    );
  }
}

/// 출처 표시: 신보 정보 MusicBrainz, 사진 Cover Art Archive
class _MusicBrainzCredit extends StatelessWidget {
  const _MusicBrainzCredit();

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => launchUrl(Uri.parse('https://musicbrainz.org'), mode: LaunchMode.externalApplication),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(
          '신보 정보: MusicBrainz · 사진: Cover Art Archive',
          style: TextStyle(
            fontSize: 12,
            decoration: TextDecoration.underline,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      ),
    );
  }
}
