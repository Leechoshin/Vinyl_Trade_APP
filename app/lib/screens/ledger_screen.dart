import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/grade.dart';
import '../models/ledger.dart';
import '../services/ledger_store.dart';
import '../util/format.dart';
import 'ledger_entry_screen.dart';

/// 판매 금액에 쓰는 초록색
const sellColor = Color(0xFF2E7D32);

/// 나의 음반 기록부: 한 해 요약(구매·판매·순지출) + 월별·날짜별 기록
class LedgerScreen extends StatefulWidget {
  const LedgerScreen({super.key});

  @override
  State<LedgerScreen> createState() => _LedgerScreenState();
}

class _LedgerScreenState extends State<LedgerScreen> {
  int _year = DateTime.now().year;

  /// null = 전체
  LedgerKind? _filter;

  /// 검색 중이면 검색어 입력칸이 앱 바에 뜸
  bool _searching = false;
  final _query = TextEditingController();

  LedgerStore get _store => LedgerStore.instance;

  @override
  void initState() {
    super.initState();
    // 기록부를 열 때마다 사용 방법을 한 번 보여 줌 ('다시 보지 않기'를 체크하면 안 뜸)
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (await LedgerHelpDialog.shouldShow() && mounted) LedgerHelpDialog.show(context);
    });
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _closeSearch() => setState(() {
        _searching = false;
        _query.clear();
      });

  Future<void> _add() async {
    final saved = await Navigator.push<LedgerEntry>(
      context,
      MaterialPageRoute(fullscreenDialog: true, builder: (_) => const LedgerEntryScreen()),
    );
    if (saved == null || !mounted) return;
    setState(() => _year = saved.date.year); // 적은 해로 이동
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('${saved.kind.label} 기록을 저장했어요')));
  }

  Future<void> _edit(LedgerEntry e) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => LedgerEntryScreen(entry: e)));
  }

  void _deleteWithUndo(LedgerEntry e) {
    _store.delete(e.id);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('"${e.title}" 기록을 지웠어요'),
        action: SnackBarAction(label: '되돌리기', onPressed: () => _store.save(e)),
      ));
  }

  Future<void> _pickYear() async {
    final years = _store.years();
    final y = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.7),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text('연도별 합계', style: Theme.of(ctx).textTheme.titleMedium),
            ),
            Flexible(
              child: ListView(shrinkWrap: true, children: [
                for (final y in years)
                  Builder(builder: (ctx) {
                    final t = _store.totalsFor(y);
                    return ListTile(
                      selected: y == _year,
                      title: Text('$y년'),
                      subtitle: Text(t.isEmpty
                          ? '기록 없음'
                          : '구매 ${t.buyCount}장 ${won(t.buyTotal)} · 판매 ${t.sellCount}장 ${won(t.sellTotal)}'),
                      trailing: t.isEmpty ? null : Text(won(t.net)),
                      onTap: () => Navigator.pop(ctx, y),
                    );
                  }),
                Builder(builder: (ctx) {
                  final all = _store.allTimeTotals();
                  if (all.isEmpty) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
                    child: Text(
                      '전체 기간: 구매 ${all.buyCount}장 ${won(all.buyTotal)} · 판매 ${all.sellCount}장 ${won(all.sellTotal)}\n'
                      '지금까지 바이닐에 쓴 돈(구매 - 판매): ${won(all.net)}',
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
                  );
                }),
              ]),
            ),
          ]),
        ),
      ),
    );
    if (y != null) setState(() => _year = y);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // 검색 중에 뒤로 가기를 누르면 검색만 닫힘
      canPop: !_searching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _closeSearch();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: _searching
              ? IconButton(tooltip: '검색 닫기', icon: const Icon(Icons.arrow_back), onPressed: _closeSearch)
              : null,
          title: _searching
              ? TextField(
                  controller: _query,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(hintText: '아티스트·앨범명으로 찾기', border: InputBorder.none),
                )
              : const Text('나의 음반 기록부'),
          actions: [
            if (!_searching)
              IconButton(
                tooltip: '사용 방법',
                icon: const Icon(Icons.help_outline),
                onPressed: () => LedgerHelpDialog.show(context),
              ),
            if (!_searching)
              IconButton(
                tooltip: '기록부에서 찾기',
                icon: const Icon(Icons.search),
                onPressed: () => setState(() => _searching = true),
              )
            else if (_query.text.isNotEmpty)
              IconButton(
                tooltip: '지우기',
                icon: const Icon(Icons.clear),
                onPressed: () => setState(_query.clear),
              ),
          ],
        ),
        floatingActionButton: _searching
            ? null
            : FloatingActionButton.extended(
                onPressed: _add,
                icon: const Icon(Icons.edit_outlined),
                label: const Text('기록하기'),
              ),
        body: FutureBuilder(
          future: _store.ensureLoaded(),
          builder: (context, _) {
            if (!_store.isLoaded) return const Center(child: CircularProgressIndicator());
            return ListenableBuilder(
              listenable: _store,
              builder: (context, _) {
                if (_searching) return _searchResults(context);
                final totals = _store.totalsFor(_year);
                final months = _store.monthsFor(_year, kind: _filter);
                return ListView(
                  padding: const EdgeInsets.only(bottom: 96),
                  children: [
                    _yearBar(context),
                    _SummaryCard(year: _year, totals: totals),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                      child: SegmentedButton<LedgerKind?>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(value: null, label: Text('전체')),
                          ButtonSegment(value: LedgerKind.buy, label: Text('구매')),
                          ButtonSegment(value: LedgerKind.sell, label: Text('판매')),
                        ],
                        selected: {_filter},
                        onSelectionChanged: (s) => setState(() => _filter = s.first),
                      ),
                    ),
                    if (months.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                          totals.isEmpty
                              ? '$_year년 기록이 아직 없어요.\n아래 "기록하기"를 눌러 적어 보세요.'
                              : '이 해에는 ${_filter?.label} 기록이 없어요.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    for (final m in months) ..._month(context, m),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }

  /// 검색 결과: 모든 연도에서 찾고, 날짜와 가격을 바로 보여 줌
  Widget _searchResults(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final q = _query.text.trim();
    if (q.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(32),
        child: Text(
          '찾고 싶은 음반의 아티스트나 앨범명을 적어 보세요.\n모든 연도의 기록에서 찾아 언제, 얼마에 사고팔았는지 보여 드려요.',
          textAlign: TextAlign.center,
          style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        ),
      );
    }
    final found = _store.search(q);
    if (found.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(32),
        child: Text('"$q"이(가) 들어간 기록이 없어요.', textAlign: TextAlign.center),
      );
    }
    final t = LedgerTotals();
    for (final e in found) {
      t.add(e);
    }
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          color: scheme.surfaceContainerHigh,
          child: Text(
            [
              '${found.length}건',
              if (t.buyCount > 0) '구매 ${t.buyCount}건 ${won(t.buyTotal)}',
              if (t.sellCount > 0) '판매 ${t.sellCount}건 ${won(t.sellTotal)}',
            ].join(' · '),
            style: text.titleSmall,
          ),
        ),
        for (final e in found) _EntryTile(entry: e, onTap: () => _edit(e), showDate: true),
      ],
    );
  }

  Widget _yearBar(BuildContext context) {
    final years = _store.years();
    final hasOlder = years.any((y) => y < _year);
    final hasNewer = years.any((y) => y > _year);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        IconButton(
          tooltip: '이전 해',
          icon: const Icon(Icons.chevron_left),
          onPressed: hasOlder ? () => setState(() => _year = years.firstWhere((y) => y < _year)) : null,
        ),
        TextButton.icon(
          onPressed: _pickYear,
          iconAlignment: IconAlignment.end,
          icon: const Icon(Icons.arrow_drop_down),
          label: Text('$_year년', style: Theme.of(context).textTheme.titleLarge),
        ),
        IconButton(
          tooltip: '다음 해',
          icon: const Icon(Icons.chevron_right),
          onPressed: hasNewer ? () => setState(() => _year = years.lastWhere((y) => y > _year)) : null,
        ),
      ]),
    );
  }

  List<Widget> _month(BuildContext context, LedgerMonth m) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final t = m.totals;
    return [
      Container(
        margin: const EdgeInsets.only(top: 16),
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
        color: scheme.surfaceContainerHigh,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${m.month}월', style: text.titleMedium),
          const Spacer(),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            if (t.buyCount > 0) Text('구매 ${t.buyCount}장  ${won(t.buyTotal)}', style: text.bodySmall),
            if (t.sellCount > 0)
              Text('판매 ${t.sellCount}장  ${won(t.sellTotal)}', style: text.bodySmall?.copyWith(color: sellColor)),
          ]),
        ]),
      ),
      for (final d in m.days) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 2),
          child: Text(dayLabel(d.date), style: text.labelLarge?.copyWith(color: scheme.onSurfaceVariant)),
        ),
        for (final e in d.entries)
          Dismissible(
            key: ValueKey(e.id),
            direction: DismissDirection.endToStart,
            background: Container(
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 24),
              color: scheme.errorContainer,
              child: const Icon(Icons.delete_outline),
            ),
            onDismissed: (_) => _deleteWithUndo(e),
            child: _EntryTile(entry: e, onTap: () => _edit(e)),
          ),
      ],
    ];
  }
}

/// 기록부 사용 방법 팝업. '다시 보지 않기'를 체크하고 닫으면 기록부를 열 때 더는 안 뜸.
/// (오른쪽 위 ? 버튼으로는 언제든 다시 볼 수 있음)
class LedgerHelpDialog extends StatefulWidget {
  const LedgerHelpDialog({super.key, required this.initiallyHidden});

  final bool initiallyHidden;

  static const prefKey = 'ledger_help_hidden';

  static Future<bool> shouldShow() async {
    final prefs = await SharedPreferences.getInstance();
    return !(prefs.getBool(prefKey) ?? false);
  }

  static Future<void> show(BuildContext context) async {
    final hidden = !(await shouldShow());
    if (!context.mounted) return;
    final hide = await showDialog<bool>(
      context: context,
      builder: (_) => LedgerHelpDialog(initiallyHidden: hidden),
    );
    if (hide == null) return; // 바깥을 눌러 닫으면 설정은 그대로
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(prefKey, hide);
  }

  @override
  State<LedgerHelpDialog> createState() => _LedgerHelpDialogState();
}

class _LedgerHelpDialogState extends State<LedgerHelpDialog> {
  late bool _hide = widget.initiallyHidden;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget step(IconData icon, String title, String body) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 22, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: text.titleSmall),
                Text(body, style: text.bodySmall),
              ]),
            ),
          ]),
        );

    return AlertDialog(
      title: const Text('나의 음반 기록부 사용 방법'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          step(Icons.edit_outlined, '기록하기', '아래 "기록하기"를 눌러 산 음반·판 음반과 날짜, 가격을 적어요.'),
          step(Icons.menu_book_outlined, '음반 화면에서 바로 적기', '음반 상세 화면 위쪽 📖 버튼을 누르면 음반 이름이 채워진 채로 적을 수 있어요.'),
          step(Icons.sell_outlined, '판매와 손익', '팔 때 "내 구매 기록에서 고르기"로 고르면 얼마나 남았는지(손익)를 알려 드려요.'),
          step(Icons.calendar_month_outlined, '월별·연도별 합계', '달마다 날짜별로 정리되고, 위쪽 연도를 누르면 해마다 합계를 볼 수 있어요.'),
          step(Icons.search, '찾기', '🔍를 누르면 모든 연도의 기록에서 음반을 찾아 산 가격을 바로 보여 드려요.'),
          step(Icons.swipe_left_outlined, '고치기·지우기', '기록을 누르면 고치고, 왼쪽으로 밀면 지워요.'),
          const SizedBox(height: 4),
          CheckboxListTile(
            value: _hide,
            onChanged: (v) => setState(() => _hide = v ?? false),
            title: const Text('다시 보지 않기'),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            dense: true,
          ),
        ]),
      ),
      actions: [
        FilledButton(onPressed: () => Navigator.pop(context, _hide), child: const Text('확인')),
      ],
    );
  }
}

/// 한 해 요약 카드
class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.year, required this.totals});

  final int year;
  final LedgerTotals totals;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final t = totals;

    Widget cell(String label, String value, String sub, {Color? color}) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: text.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, style: text.titleLarge?.copyWith(color: color, fontWeight: FontWeight.w600)),
            ),
            Text(sub, style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
          ]),
        );

    return Card(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            cell('총 구매', won(t.buyTotal), '${t.buyCount}장'),
            const SizedBox(width: 12),
            cell('총 판매', won(t.sellTotal), '${t.sellCount}장', color: t.sellTotal > 0 ? sellColor : null),
          ]),
          const Divider(height: 24),
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('$year년 실제로 쓴 돈', style: text.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
                Text('구매 - 판매', style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
              ]),
            ),
            Text(won(t.net), style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
          ]),
          if (t.buyCount > 0 || t.linkedSellCount > 0) ...[
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 6, children: [
              if (t.buyCount > 0) _Pill('장당 평균 구매가 ${won(t.avgBuy)}'),
              if (t.buyCount > 0) _Pill('월평균 구매 ${won(_monthlyAvg(t.buyTotal))}'),
              if (t.linkedSellCount > 0) _Pill('판매 손익 ${signedWon(t.profit)}'),
            ]),
          ],
        ]),
      ),
    );
  }

  /// 올해는 지난 달 수(이번 달 포함)로, 지난 해는 12로 나눔
  int _monthlyAvg(int total) {
    final now = DateTime.now();
    final months = year == now.year ? now.month : (year > now.year ? 1 : 12);
    return (total / months).round();
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: scheme.secondaryContainer, borderRadius: BorderRadius.circular(12)),
      child: Text(text, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSecondaryContainer)),
    );
  }
}

/// 기록 한 줄
class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.entry, required this.onTap, this.showDate = false});

  final LedgerEntry entry;
  final VoidCallback onTap;

  /// 검색 결과처럼 날짜별로 묶이지 않은 곳에서는 줄마다 날짜를 보여 줌
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final store = LedgerStore.instance;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;

    final details = <String>[
      if (showDate) fullDateLabel(e.date),
      if (e.grade != null) e.grade!.code,
      if (e.source != null && tradeSources[e.source] != null) tradeSources[e.source]!,
      if (e.memo != null) e.memo!,
    ];

    String? note;
    if (e.isBuy) {
      final sale = store.saleOf(e.id);
      if (sale != null) note = '판매함 · ${signedWon(sale.price - e.price)}';
    } else {
      final buy = store.purchaseOf(e);
      if (buy != null) note = '구입가 ${won(buy.price)} · 손익 ${signedWon(e.price - buy.price)}';
    }

    final placeholder = CircleAvatar(
      backgroundColor: e.isBuy ? scheme.primaryContainer : sellColor.withValues(alpha: 0.15),
      child: Icon(e.isBuy ? Icons.shopping_bag_outlined : Icons.sell_outlined,
          size: 20, color: e.isBuy ? scheme.onPrimaryContainer : sellColor),
    );

    return ListTile(
      onTap: onTap,
      leading: e.thumb == null
          ? placeholder
          : ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.network(e.thumb!,
                  width: 40, height: 40, fit: BoxFit.cover, errorBuilder: (_, __, ___) => placeholder),
            ),
      title: Text(e.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: details.isEmpty && note == null
          ? null
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (details.isNotEmpty) Text(details.join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis),
              if (note != null) Text(note, style: text.bodySmall?.copyWith(color: scheme.tertiary)),
            ]),
      trailing:
          Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text(
          e.isBuy ? won(e.price) : '+${won(e.price)}',
          style: text.titleSmall?.copyWith(color: e.isBuy ? null : sellColor, fontWeight: FontWeight.w600),
        ),
        Text(e.kind.label, style: text.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
      ]),
    );
  }
}
