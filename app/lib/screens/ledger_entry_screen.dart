import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/grade.dart';
import '../models/ledger.dart';
import '../models/release.dart';
import '../services/ledger_store.dart';
import '../util/format.dart';

/// 기록부에 한 줄 적기 / 고치기
class LedgerEntryScreen extends StatefulWidget {
  const LedgerEntryScreen({super.key, this.entry, this.item, this.kind = LedgerKind.buy});

  /// 고칠 기록 (새로 적을 때는 null)
  final LedgerEntry? entry;

  /// 음반 상세 화면에서 왔으면 그 음반 (아티스트·앨범명을 미리 채움)
  final SearchItem? item;

  /// 새로 적을 때 처음 고를 종류
  final LedgerKind kind;

  @override
  State<LedgerEntryScreen> createState() => _LedgerEntryScreenState();
}

class _LedgerEntryScreenState extends State<LedgerEntryScreen> {
  final _form = GlobalKey<FormState>();
  final _artist = TextEditingController();
  final _title = TextEditingController();
  final _price = TextEditingController();
  final _memo = TextEditingController();

  late LedgerKind _kind;
  late DateTime _date;
  Grade? _grade;
  String? _source;
  int? _releaseId;
  String? _thumb;
  String? _boughtId;

  bool get _editing => widget.entry != null;
  LedgerStore get _store => LedgerStore.instance;

  @override
  void initState() {
    super.initState();
    final e = widget.entry;
    final now = DateTime.now();
    _kind = e?.kind ?? widget.kind;
    _date = e?.date ?? DateTime(now.year, now.month, now.day);
    _artist.text = e?.artist ?? widget.item?.artist ?? '';
    _title.text = e?.title ?? widget.item?.title ?? '';
    _price.text = e == null ? '' : ThousandsFormatter.format(e.price);
    _memo.text = e?.memo ?? '';
    _grade = e?.grade;
    _source = e?.source;
    _releaseId = e?.releaseId ?? widget.item?.id;
    _thumb = e?.thumb ?? widget.item?.thumb;
    _boughtId = e?.boughtId;
    _store.ensureLoaded();
  }

  @override
  void dispose() {
    _artist.dispose();
    _title.dispose();
    _price.dispose();
    _memo.dispose();
    super.dispose();
  }

  int? get _priceValue => int.tryParse(_price.text.replaceAll(',', ''));

  LedgerEntry? get _linkedPurchase => _kind == LedgerKind.sell ? _store.byId(_boughtId) : null;

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(1950),
      lastDate: DateTime(now.year + 1, 12, 31),
      helpText: '${_kind.label}한 날',
    );
    if (d != null) setState(() => _date = d);
  }

  /// 판매할 때: 내 구매 기록에서 음반 고르기
  Future<void> _pickPurchase() async {
    await _store.ensureLoaded();
    if (!mounted) return;
    final list = _store.unsoldPurchases(exceptSaleId: widget.entry?.id);
    final picked = await showModalBottomSheet<LedgerEntry>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => _PurchasePicker(purchases: list),
    );
    if (picked == null) return;
    setState(() {
      _boughtId = picked.id;
      _artist.text = picked.artist;
      _title.text = picked.title;
      _grade ??= picked.grade;
      _releaseId = picked.releaseId;
      _thumb = picked.thumb;
    });
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final e = widget.entry;
    final entry = LedgerEntry(
      id: e?.id ?? LedgerStore.newId(),
      kind: _kind,
      date: _date,
      artist: _artist.text.trim(),
      title: _title.text.trim(),
      price: _priceValue!,
      createdAt: e?.createdAt ?? DateTime.now(),
      grade: _grade,
      source: _source,
      memo: _memo.text.trim().isEmpty ? null : _memo.text.trim(),
      releaseId: _releaseId,
      thumb: _thumb,
      boughtId: _kind == LedgerKind.sell ? _boughtId : null,
    );
    await _store.save(entry);
    if (mounted) Navigator.pop(context, entry);
  }

  Future<void> _delete() async {
    final e = widget.entry!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('이 기록을 지울까요?'),
        content: Text('${e.name}\n${fullDateLabel(e.date)} · ${e.kind.label} ${won(e.price)}'),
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
    if (ok != true) return;
    await _store.delete(e.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final linked = _linkedPurchase;
    final price = _priceValue;

    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? '기록 고치기' : '기록하기'),
        actions: [
          if (_editing) IconButton(tooltip: '지우기', icon: const Icon(Icons.delete_outline), onPressed: _delete),
        ],
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            SegmentedButton<LedgerKind>(
              segments: const [
                ButtonSegment(value: LedgerKind.buy, label: Text('샀어요'), icon: Icon(Icons.shopping_bag_outlined)),
                ButtonSegment(value: LedgerKind.sell, label: Text('팔았어요'), icon: Icon(Icons.sell_outlined)),
              ],
              selected: {_kind},
              onSelectionChanged: (s) => setState(() => _kind = s.first),
            ),
            const SizedBox(height: 16),

            // 날짜
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: _pickDate,
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: '${_kind.label}한 날',
                  prefixIcon: const Icon(Icons.calendar_today_outlined),
                  border: const OutlineInputBorder(),
                ),
                child: Text(fullDateLabel(_date)),
              ),
            ),
            const SizedBox(height: 16),

            // 판매: 내 구매 기록에서 고르기
            if (_kind == LedgerKind.sell) ...[
              if (linked == null)
                OutlinedButton.icon(
                  onPressed: _pickPurchase,
                  icon: const Icon(Icons.inventory_2_outlined),
                  label: const Text('내 구매 기록에서 고르기'),
                )
              else
                Card.outlined(
                  margin: EdgeInsets.zero,
                  child: ListTile(
                    leading: const Icon(Icons.link),
                    title: Text('${fullDateLabel(linked.date)}에 ${won(linked.price)}에 산 음반'),
                    subtitle: Text(price == null
                        ? '판매가를 넣으면 손익을 계산해 드려요'
                        : '손익 ${signedWon(price - linked.price)}'),
                    trailing: IconButton(
                      tooltip: '연결 끊기',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() => _boughtId = null),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 6, 4, 12),
                child: Text(
                  '구매 기록에서 고르면 얼마나 남았는지(손익)도 알려 드려요. 직접 적어도 돼요.',
                  style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
            ],

            TextFormField(
              controller: _artist,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: '아티스트', hintText: '예: 김광석', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _title,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: '앨범명 *', hintText: '예: 다시 부르기', border: OutlineInputBorder()),
              validator: (v) => (v ?? '').trim().isEmpty ? '앨범명을 적어 주세요' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _price,
              keyboardType: TextInputType.number,
              inputFormatters: [ThousandsFormatter()],
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: '${_kind.label} 가격 *',
                suffixText: '원',
                border: const OutlineInputBorder(),
              ),
              validator: (_) {
                final p = _priceValue;
                if (p == null || p <= 0) return '가격을 적어 주세요';
                if (p > LedgerStore.maxPrice) return '가격이 너무 커요';
                return null;
              },
            ),
            const SizedBox(height: 20),

            Text('등급 (선택)', style: text.titleSmall),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final g in Grade.values)
                ChoiceChip(
                  label: Text(g.code),
                  tooltip: g.description,
                  selected: _grade == g,
                  onSelected: (on) => setState(() => _grade = on ? g : null),
                ),
            ]),
            const SizedBox(height: 20),

            Text(_kind == LedgerKind.buy ? '어디서 샀나요? (선택)' : '어디서 팔았나요? (선택)', style: text.titleSmall),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final s in tradeSources.entries)
                ChoiceChip(
                  label: Text(s.value),
                  selected: _source == s.key,
                  onSelected: (on) => setState(() => _source = on ? s.key : null),
                ),
            ]),
            const SizedBox(height: 20),

            TextFormField(
              controller: _memo,
              maxLines: 3,
              minLines: 1,
              maxLength: 200,
              decoration: const InputDecoration(
                labelText: '메모 (선택)',
                hintText: '예: 초판, 띠지 있음, 친구에게 선물받음',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _save,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              child: Text(_editing ? '고친 내용 저장' : '기록부에 저장'),
            ),
          ],
        ),
      ),
    );
  }
}

/// 판매할 음반을 내 구매 기록에서 고르는 창
class _PurchasePicker extends StatefulWidget {
  const _PurchasePicker({required this.purchases});

  final List<LedgerEntry> purchases;

  @override
  State<_PurchasePicker> createState() => _PurchasePickerState();
}

class _PurchasePickerState extends State<_PurchasePicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final list = q.isEmpty ? widget.purchases : widget.purchases.where((e) => e.name.toLowerCase().contains(q)).toList();
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.75),
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text('어떤 음반을 팔았나요?', style: Theme.of(context).textTheme.titleMedium),
            ),
            if (widget.purchases.isEmpty)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Text('아직 판매하지 않은 구매 기록이 없어요.\n음반 이름을 직접 적어 주세요.', textAlign: TextAlign.center),
              )
            else ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TextField(
                  onChanged: (v) => setState(() => _q = v),
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: '아티스트·앨범명으로 찾기',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              Flexible(
                child: ListView(shrinkWrap: true, children: [
                  for (final e in list)
                    ListTile(
                      title: Text(e.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text('${fullDateLabel(e.date)}${e.grade == null ? '' : ' · ${e.grade!.code}'}'),
                      trailing: Text(won(e.price)),
                      onTap: () => Navigator.pop(context, e),
                    ),
                ]),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

/// 숫자만 받아서 1,000 단위로 쉼표를 찍어 줌
class ThousandsFormatter extends TextInputFormatter {
  static String format(int v) => won(v).replaceAll('원', '');

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length > 10) digits = digits.substring(0, 10);
    digits = digits.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    if (digits.isEmpty) return const TextEditingValue();
    final text = format(int.parse(digits));
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}
