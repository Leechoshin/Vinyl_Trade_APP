import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/auction.dart';
import '../services/api.dart';
import '../util/bid_rules.dart';
import '../util/format.dart';
import '../widgets/countdown_text.dart';
import '../widgets/grade_badge.dart';

const _playTestedText = {'full': '전곡 재생 확인', 'partial': '일부 재생 확인', 'none': '재생 안 함 (외관 등급만)'};
const _noiseText = {'none': '없음', 'light': '약간', 'noticeable': '뚜렷함'};
const _warpText = {'none': '없음', 'slight': '약간 (재생 영향 없음)', 'affects_play': '재생에 영향'};
const _sleeveItemText = {
  'ringwear': '링웨어',
  'corner_wear': '모서리 닳음',
  'seam_split': '솔기 터짐',
  'discoloration': '변색·물얼룩',
  'writing_sticker': '낙서·스티커',
  'inner_sleeve': '이너 슬리브',
  'insert': '인서트·가사지',
  'obi': 'OBI(띠지)',
  'poster': '포스터',
};

/// 경매 상세: 사진, 등급, 상태 체크리스트, 실시간 현재가, 입찰
class AuctionDetailScreen extends StatefulWidget {
  const AuctionDetailScreen({super.key, required this.auctionId});

  final String auctionId;

  @override
  State<AuctionDetailScreen> createState() => _AuctionDetailScreenState();
}

class _AuctionDetailScreenState extends State<AuctionDetailScreen> {
  Auction? _auction;
  List<BidEntry> _bids = [];
  int? _myMax;
  String? _error;
  bool _bidding = false;
  RealtimeChannel? _channel;
  final _amount = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
    _channel = Api.watchAuction(widget.auctionId, (row) async {
      if (!mounted || _auction == null) return;
      setState(() => _auction = _auction!.merge(row));
      final bids = await Api.bidHistory(widget.auctionId);
      if (mounted) setState(() => _bids = bids);
    });
  }

  @override
  void dispose() {
    _channel?.unsubscribe();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        Api.auction(widget.auctionId),
        Api.bidHistory(widget.auctionId),
        Api.myMaxBid(widget.auctionId),
      ]);
      if (!mounted) return;
      setState(() {
        _auction = results[0] as Auction;
        _bids = results[1] as List<BidEntry>;
        _myMax = results[2] as int?;
      });
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  int get _minNext => minNextBid(
        startPrice: _auction!.startPrice,
        currentPrice: _auction!.currentPrice,
        bidCount: _auction!.bidCount,
      );

  Future<bool> _confirm(String title, String body) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('입찰')),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<void> _bid() async {
    final a = _auction!;
    final amount = int.tryParse(_amount.text.replaceAll(RegExp(r'[^0-9]'), ''));
    if (amount == null) return;

    // 입찰은 취소할 수 없으므로 금액을 크게 보여주고 확인
    if (!await _confirm(
      won(amount),
      '이 금액까지 자동으로 입찰해요. 다른 사람이 없으면 ${won(a.bidCount == 0 ? a.startPrice : _minNext)}에 입찰돼요.\n'
      '입찰은 취소할 수 없고, 낙찰 후 24시간 안에 결제하지 않으면 이용이 제한돼요.',
    )) {
      return;
    }
    if (needsExtraConfirm(amount: amount, currentPrice: a.currentPrice) &&
        !await _confirm('정말 이 금액이 맞나요?', '현재가 ${won(a.currentPrice)}의 3배가 넘는 ${won(amount)}이에요.')) {
      return;
    }

    setState(() => _bidding = true);
    try {
      final res = await Api.placeBid(a.id, amount);
      _amount.clear();
      final leading = res['leading'] == true;
      _myMax = amount;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(leading
              ? '현재 1등이에요 (현재가 ${won(res['current_price'] as int)})'
              : '다른 분의 자동 입찰이 더 높아요. 더 높게 입찰해 보세요.'),
        ));
      }
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
      }
    } finally {
      if (mounted) setState(() => _bidding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return Scaffold(appBar: AppBar(), body: Center(child: Text(_error!)));
    final a = _auction;
    if (a == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final r = a.record!;
    final me = currentUserId;
    final isSeller = a.sellerId == me;
    final leading = a.leadingBidder == me;
    final open = a.status == 'active' && a.endsAt.isAfter(DateTime.now());
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: Text(r.title, overflow: TextOverflow.ellipsis)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          SizedBox(
            height: 300,
            child: PageView(
              children: [
                for (final p in r.photoPaths) Image.network(Api.photoUrl(p), fit: BoxFit.cover),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(r.artist, style: text.titleMedium),
                Text(r.title, style: text.headlineSmall),
                const SizedBox(height: 4),
                Text([
                  r.label,
                  r.catalogNo,
                  r.country,
                  r.releaseYear?.toString(),
                  r.pressingNote,
                ].whereType<String>().where((s) => s.isNotEmpty).join(' · ')),
                const SizedBox(height: 12),
                Wrap(spacing: 8, children: [
                  GradeBadge(label: '판', grade: r.mediaGrade),
                  GradeBadge(label: '자켓', grade: r.sleeveGrade),
                  if (r.sealed) const Chip(label: Text('미개봉')),
                ]),
                const Divider(height: 32),

                // 가격과 남은 시간
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(a.bidCount == 0 ? '시작가' : '현재가', style: text.bodySmall),
                      Text(won(a.currentPrice), style: text.headlineMedium),
                      Text('배송비 ${a.shippingFee == 0 ? '포함' : won(a.shippingFee)} · 입찰 ${a.bidCount}회',
                          style: text.bodySmall),
                    ]),
                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text('남은 시간', style: text.bodySmall),
                      CountdownText(until: a.endsAt, style: text.titleLarge),
                      Text('${kstDateTime(a.endsAt)} 마감', style: text.bodySmall),
                    ]),
                  ],
                ),
                const SizedBox(height: 4),
                Text('마감 5분 안에 입찰이 들어오면 5분 연장돼요.', style: text.bodySmall),
                const SizedBox(height: 16),

                // 입찰
                if (open && !isSeller) ...[
                  if (leading)
                    Text('현재 1등이에요${_myMax != null ? ' (내 최대 ${won(_myMax!)})' : ''}',
                        style: TextStyle(color: Theme.of(context).colorScheme.primary)),
                  Row(children: [
                    Expanded(
                      child: TextField(
                        controller: _amount,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: leading ? '최대 금액 올리기' : '최대 입찰 금액',
                          helperText: leading ? null : '${won(_minNext)} 이상, 이 금액까지 자동으로 올려 드려요',
                          suffixText: '원',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    FilledButton(onPressed: _bidding ? null : _bid, child: const Text('입찰')),
                  ]),
                ],
                if (isSeller) const Text('내가 올린 경매예요.'),
                if (!open) Text('마감된 경매예요.', style: text.titleMedium),
                const Divider(height: 32),

                // 상태
                Text('재생 상태', style: text.titleMedium),
                _row('재생 확인', _playTestedText[r.playTested] ?? r.playTested),
                _row('표면 잡음', _noiseText[r.surfaceNoise] ?? r.surfaceNoise),
                _row('튐·반복', r.hasSkips ? '있음 (${r.skipDetail ?? ''})' : '없음'),
                _row('휨', _warpText[r.warp] ?? r.warp),
                _row('손톱에 걸리는 흠집', r.scuffsFelt ? '있음' : '없음'),
                const SizedBox(height: 12),
                Text('자켓·구성품', style: text.titleMedium),
                Wrap(spacing: 6, children: [
                  for (final e in r.sleeveChecklist.entries)
                    if (e.value == true) Chip(label: Text(_sleeveItemText[e.key] ?? e.key)),
                ]),
                if ((r.description ?? '').isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text('판매자 설명', style: text.titleMedium),
                  Text(r.description!),
                ],
                if ((r.additionalNotes ?? '').isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text('추가 설명', style: text.titleMedium),
                  Text(r.additionalNotes!),
                ],
                const Divider(height: 32),

                // 입찰 기록
                Text('입찰 기록', style: text.titleMedium),
                if (_bids.isEmpty) const Text('아직 입찰이 없어요'),
                for (final b in _bids)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(won(b.amount)),
                    subtitle: Text('${b.bidder}${b.isMine ? ' (나)' : ''}${b.isAuto ? ' · 자동' : ''}'),
                    trailing: Text(kstDateTime(b.createdAt)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [SizedBox(width: 140, child: Text(k)), Expanded(child: Text(v))]),
      );
}
