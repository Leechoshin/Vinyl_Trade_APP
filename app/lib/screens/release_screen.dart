import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/grade.dart';
import '../models/release.dart';
import '../services/api.dart';
import '../util/format.dart';
import '../widgets/discogs_attribution.dart';
import '../widgets/watchlist_widgets.dart';
import 'report_price_sheet.dart';

/// 음반 상세: 정보, Discogs 시세, 국내 거래가, 판매처 바로가기, 최근 거래가, 트랙
class ReleaseScreen extends StatefulWidget {
  const ReleaseScreen({super.key, required this.item});

  final SearchItem item;

  @override
  State<ReleaseScreen> createState() => _ReleaseScreenState();
}

class _ReleaseScreenState extends State<ReleaseScreen> {
  ReleaseDetail? _release;
  DiscogsPrices? _prices;
  String? _pricesError;
  List<CommunityPrice> _community = [];
  List<RecentReport> _recent = [];
  List<LinkSite> _sites = [];
  UsedMarketResult? _used;
  String? _usedError;
  bool _usedLoading = false;
  String? _error;

  int get _id => widget.item.id;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    // 정보·판매처·국내 거래가와 Discogs 시세를 따로 불러, 하나가 실패해도 나머지는 보이게
    _loadPrices();
    try {
      final r = await Future.wait([
        Api.release(_id),
        Api.linkSites(),
        Api.communityPrices(_id),
        Api.recentReports(_id),
      ]);
      if (!mounted) return;
      setState(() {
        _release = r[0] as ReleaseDetail;
        _sites = r[1] as List<LinkSite>;
        _community = r[2] as List<CommunityPrice>;
        _recent = r[3] as List<RecentReport>;
      });
      _loadUsedMarket();
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  Future<void> _loadPrices() async {
    try {
      final p = await Api.prices(_id);
      if (mounted) setState(() => _prices = p);
    } catch (e) {
      if (mounted) setState(() => _pricesError = errorText(e));
    }
  }

  /// 중고나라 카페에 이 음반 판매글이 있는지 (네이버 공식 검색 API)
  Future<void> _loadUsedMarket() async {
    final r = _release;
    if (r == null) return;
    setState(() {
      _usedLoading = true;
      _usedError = null;
    });
    try {
      final u = await Api.usedMarket(r.searchQuery);
      if (mounted) setState(() => _used = u);
    } catch (e) {
      if (mounted) setState(() => _usedError = errorText(e));
    } finally {
      if (mounted) setState(() => _usedLoading = false);
    }
  }

  Future<void> _reloadCommunity() async {
    final r = await Future.wait([Api.communityPrices(_id), Api.recentReports(_id)]);
    if (!mounted) return;
    setState(() {
      _community = r[0] as List<CommunityPrice>;
      _recent = r[1] as List<RecentReport>;
    });
  }

  Future<void> _openReport() async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ReportPriceSheet(releaseId: _id),
    );
    if (saved == true) {
      await _reloadCommunity();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('거래가를 남겼어요. 고마워요!')));
      }
    }
  }

  Future<void> _flag(RecentReport r) async {
    if (!isLoggedIn) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('신고하려면 로그인이 필요해요')));
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('이 거래가를 신고할까요?'),
        content: Text('${r.grade.code} · ${won(r.priceKrw)}\n신고가 3건 쌓이면 운영자가 확인할 때까지 숨겨져요.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('신고')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Api.flagReport(r.id, '가격이 이상해요');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('신고했어요')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }

  Future<void> _deleteMine(RecentReport r) async {
    try {
      await Api.deleteMyReport(r.id);
      await _reloadCommunity();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final r = _release;
    final item = widget.item;

    return Scaffold(
      appBar: AppBar(
        title: Text(item.title, overflow: TextOverflow.ellipsis),
        actions: [StarButton(item: item, size: 28), const SizedBox(width: 8)],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openReport,
        icon: const Icon(Icons.edit_note),
        label: const Text('거래가 남기기'),
      ),
      body: _error != null
          ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!)))
          : ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                // ---------------- 음반 정보 ----------------
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: (r != null && r.images.isNotEmpty)
                          ? Image.network(r.images.first, width: 120, height: 120, fit: BoxFit.cover)
                          : Container(
                              width: 120,
                              height: 120,
                              color: Theme.of(context).colorScheme.surfaceContainerHighest,
                              child: const Icon(Icons.album, size: 48),
                            ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(r?.artist ?? item.artist, style: text.titleMedium),
                        Text(r?.title ?? item.title, style: text.titleLarge),
                        const SizedBox(height: 4),
                        if (r != null) ...[
                          Text([r.country, r.year?.toString()].whereType<String>().join(' · ')),
                          if (r.labels.isNotEmpty) Text(r.labels.join(', '), style: text.bodySmall),
                          if (r.formats.isNotEmpty) Text(r.formats.join(' / '), style: text.bodySmall),
                          DataProvidedByDiscogs(url: r.discogsUrl),
                        ],
                      ]),
                    ),
                  ]),
                ),
                const Divider(),

                // ---------------- Discogs 시세 ----------------
                _section('해외 시세 (Discogs)'),
                _discogsCard(text),
                const Divider(),

                // ---------------- 국내 거래가 ----------------
                _section('국내 거래가 (최근 90일)'),
                _communityCard(text),
                const Divider(),

                // ---------------- 판매처 ----------------
                _section('지금 파는 곳'),
                if (r == null)
                  const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator())
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final s in _sites)
                        OutlinedButton.icon(
                          icon: const Icon(Icons.open_in_new, size: 16),
                          label: Text(s.name),
                          onPressed: () => launchUrl(
                            buildSiteLink(s.urlTemplate, query: r.searchQuery, releaseId: r.id),
                            mode: LaunchMode.externalApplication,
                          ),
                        ),
                    ]),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Text('검색어: ${r?.searchQuery ?? ''}', style: text.bodySmall),
                ),
                if (r != null) _usedMarketCard(text),
                const Divider(height: 32),

                // ---------------- 최근 거래가 ----------------
                _section('최근 남겨진 거래가'),
                if (_recent.isEmpty)
                  const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Text('아직 없어요. 첫 거래가를 남겨 주세요!')),
                for (final rep in _recent)
                  ListTile(
                    dense: true,
                    title: Text('${rep.grade.code} · ${won(rep.priceKrw)}'),
                    subtitle: Text('${tradeSources[rep.source] ?? rep.source} · ${shortDate(rep.tradedOn)}'),
                    trailing: rep.isMine
                        ? IconButton(icon: const Icon(Icons.delete_outline), tooltip: '내 기록 지우기', onPressed: () => _deleteMine(rep))
                        : IconButton(icon: const Icon(Icons.flag_outlined), tooltip: '신고', onPressed: () => _flag(rep)),
                  ),

                // ---------------- 트랙 ----------------
                if (r != null && r.tracks.isNotEmpty) ...[
                  const Divider(height: 32),
                  _section('트랙'),
                  for (final t in r.tracks)
                    ListTile(
                      dense: true,
                      leading: SizedBox(width: 32, child: Text(t.position)),
                      title: Text(t.title),
                      trailing: t.duration == null ? null : Text(t.duration!),
                    ),
                ],
                const DiscogsDisclaimer(),
              ],
            ),
    );
  }

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Text(title, style: Theme.of(context).textTheme.titleMedium),
      );

  Widget _discogsCard(TextTheme text) {
    if (_pricesError != null) {
      return Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text(_pricesError!));
    }
    final p = _prices;
    if (p == null) return const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator());

    String money(Money? m) {
      if (m == null) return '-';
      final f = foreign(m.amount, m.currency);
      return m.krw == null ? f : '약 ${won(m.krw!)} ($f)';
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: _stat('현재 최저가', p.lowest == null ? '판매 중인 매물 없음' : money(p.lowest))),
          _stat('판매 중', '${p.numForSale}개'),
        ]),
        if (p.byGrade != null) ...[
          const SizedBox(height: 12),
          Text('등급별 제안가', style: text.titleSmall),
          Table(
            columnWidths: const {0: FixedColumnWidth(56)},
            children: [
              for (final g in Grade.values)
                TableRow(children: [
                  Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text(g.code)),
                  Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text(money(p.byGrade![g]))),
                ]),
            ],
          ),
          Text('EX+, EX 등 Discogs에 없는 등급은 가까운 등급의 평균이에요.', style: text.bodySmall),
        ],
        const SizedBox(height: 4),
        Text(
          [
            if (p.fxDate != null && p.krwPerUsd != null) '환율 ${p.fxDate} 기준 1달러 ${p.krwPerUsd!.toStringAsFixed(1)}원',
            '해외 배송비·관부가세 미포함',
          ].join(' · '),
          style: text.bodySmall,
        ),
        DataProvidedByDiscogs(url: p.discogsUrl),
      ]),
    );
  }

  Widget _communityCard(TextTheme text) {
    final shown = _community.where((c) => c.count > 0).toList();
    if (shown.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 16),
        child: Text('아직 국내 거래가가 없어요. 거래하셨다면 남겨 주세요.'),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final c in shown)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              SizedBox(width: 56, child: Text(c.grade.code)),
              Expanded(child: Text(c.medianKrw == null ? '데이터가 부족해요' : '중간값 ${won(c.medianKrw!)}')),
              Text('${c.count}건', style: text.bodySmall),
            ]),
          ),
        Text('3건 이상일 때 중간값을 보여 줘요. 너무 동떨어진 가격은 빼고 계산해요.', style: text.bodySmall),
      ]),
    );
  }

  /// 중고나라 카페 판매글. 운영자가 네이버 API 키를 안 넣었으면 숨김
  Widget _usedMarketCard(TextTheme text) {
    final u = _used;
    if (!_usedLoading && _usedError == null && (u == null || !u.configured)) return const SizedBox.shrink();

    Widget body;
    if (_usedLoading) {
      body = const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: LinearProgressIndicator());
    } else if (_usedError != null) {
      body = Row(children: [
        Expanded(child: Text(_usedError!, style: text.bodySmall)),
        TextButton(onPressed: _loadUsedMarket, child: const Text('다시 확인')),
      ]);
    } else if (u!.count == 0) {
      body = const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Text('지금은 중고나라 카페에서 판매글을 찾지 못했어요.'),
      );
    } else {
      body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          u.onSale > 0 ? '판매글 ${u.onSale}개를 찾았어요' : '판매완료 글만 ${u.count}개 있어요',
          style: text.titleSmall,
        ),
        for (final p in u.posts.take(5))
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(p.done ? Icons.check_circle_outline : Icons.sell_outlined, size: 20),
            title: Text(p.title, maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: p.done ? const Text('판매완료') : null,
            trailing: const Icon(Icons.open_in_new, size: 16),
            onTap: () => launchUrl(Uri.parse(p.link), mode: LaunchMode.externalApplication),
          ),
      ]);
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('중고나라 카페 매물', style: text.titleMedium),
            body,
            const SizedBox(height: 4),
            Text(
              '네이버 검색 결과예요. 글을 누르면 중고나라 카페로 이동해요. '
              '당근·번개장터는 매물 확인 기능을 공식으로 열어 두지 않아 위 버튼으로 바로 이동해요.',
              style: text.bodySmall,
            ),
          ]),
        ),
      ),
    );
  }

  Widget _stat(String label, String value) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        Text(value, style: Theme.of(context).textTheme.titleMedium),
      ]);
}
