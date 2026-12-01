import 'package:flutter/material.dart';

import '../services/api.dart';
import '../util/format.dart';
import 'refund_request_screen.dart';

const _orderStatusText = {
  'paid': '결제 완료, 발송 대기',
  'shipped': '배송 중',
  'delivered': '도착, 구매확정 대기',
  'confirmed': '구매확정',
  'refund_requested': '환불 진행 중',
  'refunded': '환불 완료',
  'cancelled': '취소',
};

const _refundStatusText = {
  'requested': '판매자 응답 대기',
  'partial_proposed': '부분 환불 제안',
  'return_shipping': '반품 진행',
  'in_mediation': '운영자 중재 중',
  'refunded': '전액 환불',
  'partial_refunded': '부분 환불',
  'closed_no_refund': '환불 없이 종료',
};

/// 내 거래: 구매권(결제 대기) / 구매 / 판매
class MyDealsScreen extends StatelessWidget {
  const MyDealsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('내 거래'),
          bottom: const TabBar(tabs: [Tab(text: '결제 대기'), Tab(text: '구매'), Tab(text: '판매')]),
        ),
        body: const TabBarView(children: [_OffersTab(), _OrdersTab(asBuyer: true), _OrdersTab(asBuyer: false)]),
      ),
    );
  }
}

String _albumName(Map<String, dynamic> row) {
  final rec = (row['auctions'] as Map?)?['records'] as Map?;
  return rec == null ? '' : '${rec['artist']} - ${rec['title']}';
}

/// PostgREST 는 1:1 관계를 객체로, 1:N 은 배열로 줍니다. 둘 다 처리.
Map<String, dynamic>? _refundOf(Map<String, dynamic> order) {
  final r = order['refund_requests'];
  if (r is Map) return Map<String, dynamic>.from(r);
  if (r is List && r.isNotEmpty) return Map<String, dynamic>.from(r.first as Map);
  return null;
}

Future<void> _run(BuildContext context, Future<void> Function() action, VoidCallback reload) async {
  try {
    await action();
    reload();
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }
}

Future<String?> _ask(BuildContext context, String title, String label, {bool number = false}) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        decoration: InputDecoration(labelText: label),
        keyboardType: number ? TextInputType.number : TextInputType.text,
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('취소')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('확인')),
      ],
    ),
  );
}

// ---------------------------------------------------------------
// 결제 대기 (낙찰 또는 승계받은 구매권)
// ---------------------------------------------------------------
class _OffersTab extends StatefulWidget {
  const _OffersTab();

  @override
  State<_OffersTab> createState() => _OffersTabState();
}

class _OffersTabState extends State<_OffersTab> {
  late Future<List<Map<String, dynamic>>> _future = Api.myPendingOffers();

  void _reload() => setState(() => _future = Api.myPendingOffers());

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Text(errorText(snap.error!)));
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        if (snap.data!.isEmpty) return const Center(child: Text('결제할 구매권이 없어요'));
        return ListView(children: [
          for (final o in snap.data!)
            Card(
              margin: const EdgeInsets.all(12),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(o['rank'] == 1 ? '낙찰' : '${o['rank']}순위 구매권'),
                  Text(_albumName(o), style: Theme.of(context).textTheme.titleMedium),
                  Text('${won(o['price'] as int)} + 배송비 ${won((o['auctions'] as Map)['shipping_fee'] as int)}'),
                  Text('결제 기한 ${kstDateTime(DateTime.parse(o['expires_at'] as String))}'),
                  const SizedBox(height: 12),
                  Row(children: [
                    FilledButton(
                      // TODO: 포트원 결제창 연동. paymentId 를 만들고 customData 에 {"offerId": id} 를 넣어
                      // 결제하면 서버 웹훅(payment-webhook)이 주문을 만듭니다.
                      onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('결제 연동은 다음 단계에서 붙여요')),
                      ),
                      child: const Text('결제하기'),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('구매권을 포기할까요?'),
                            content: Text(o['rank'] == 1
                                ? '낙찰을 포기하면 거래 파기로 처리되어 입찰이 제한돼요.'
                                : '차순위 구매권은 포기해도 불이익이 없어요.'),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('아니요')),
                              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('포기')),
                            ],
                          ),
                        );
                        if (ok == true && context.mounted) {
                          await _run(context, () => Api.declineOffer(o['id'] as String), _reload);
                        }
                      },
                      child: const Text('포기'),
                    ),
                  ]),
                ]),
              ),
            ),
        ]);
      },
    );
  }
}

// ---------------------------------------------------------------
// 구매 / 판매 주문
// ---------------------------------------------------------------
class _OrdersTab extends StatefulWidget {
  const _OrdersTab({required this.asBuyer});

  final bool asBuyer;

  @override
  State<_OrdersTab> createState() => _OrdersTabState();
}

class _OrdersTabState extends State<_OrdersTab> {
  late Future<List<Map<String, dynamic>>> _future = Api.myOrders(asBuyer: widget.asBuyer);

  void _reload() => setState(() => _future = Api.myOrders(asBuyer: widget.asBuyer));

  List<Widget> _actions(Map<String, dynamic> o) {
    final status = o['status'] as String;
    final refund = _refundOf(o);
    final rs = refund?['status'] as String?;
    final id = o['id'] as String;

    if (widget.asBuyer) {
      return [
        if (status == 'shipped' || status == 'delivered')
          FilledButton(onPressed: () => _run(context, () => Api.confirmOrder(id), _reload), child: const Text('구매확정')),
        if (status == 'delivered')
          OutlinedButton(
            onPressed: () async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => RefundRequestScreen(orderId: id)));
              _reload();
            },
            child: const Text('환불 요청'),
          ),
        if (rs == 'partial_proposed') ...[
          FilledButton(
            onPressed: () => _run(context, () => Api.answerPartialRefund(refund!['id'] as String, true), _reload),
            child: Text('${won(refund!['partial_amount'] as int)} 부분 환불 수락'),
          ),
          OutlinedButton(
            onPressed: () => _run(context, () => Api.answerPartialRefund(refund!['id'] as String, false), _reload),
            child: const Text('거절하고 중재 요청'),
          ),
        ],
        if (rs == 'return_shipping' && refund!['return_shipped_at'] == null)
          FilledButton(
            onPressed: () async {
              final t = await _ask(context, '반품 송장 입력', '송장 번호');
              if (t != null && t.isNotEmpty && mounted) {
                await _run(context, () => Api.submitReturn(refund!['id'] as String, t), _reload);
              }
            },
            child: const Text('반품 송장 입력'),
          ),
      ];
    }

    return [
      if (status == 'paid')
        FilledButton(
          onPressed: () async {
            final carrier = await _ask(context, '택배사', '예: CJ대한통운');
            if (carrier == null || carrier.isEmpty || !mounted) return;
            final tracking = await _ask(context, '송장 번호', '숫자만');
            if (tracking == null || tracking.isEmpty || !mounted) return;
            await _run(context, () => Api.shipOrder(id, carrier, tracking), _reload);
          },
          child: const Text('발송 처리'),
        ),
      if (rs == 'requested') ...[
        FilledButton(
          onPressed: () => _run(context, () => Api.respondRefund(refund!['id'] as String, 'accept'), _reload),
          child: const Text('환불 수락'),
        ),
        OutlinedButton(
          onPressed: () async {
            final a = await _ask(context, '부분 환불 제안', '금액(원)', number: true);
            final n = int.tryParse(a ?? '');
            if (n != null && mounted) {
              await _run(context, () => Api.respondRefund(refund!['id'] as String, 'partial', partialAmount: n), _reload);
            }
          },
          child: const Text('부분 환불 제안'),
        ),
        TextButton(
          onPressed: () => _run(context, () => Api.respondRefund(refund!['id'] as String, 'reject'), _reload),
          child: const Text('거절 (운영자 중재)'),
        ),
      ],
      if (rs == 'return_shipping' && refund!['return_shipped_at'] != null)
        FilledButton(
          onPressed: () => _run(context, () => Api.confirmReturnReceived(refund!['id'] as String), _reload),
          child: const Text('반품 받음, 환불 진행'),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Text(errorText(snap.error!)));
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        if (snap.data!.isEmpty) return Center(child: Text(widget.asBuyer ? '구매 내역이 없어요' : '판매 내역이 없어요'));
        return ListView(children: [
          for (final o in snap.data!)
            Card(
              margin: const EdgeInsets.all(12),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_albumName(o), style: Theme.of(context).textTheme.titleMedium),
                  Text('${won(o['total'] as int)} · ${_orderStatusText[o['status']] ?? o['status']}'),
                  if (o['tracking_no'] != null) Text('${o['tracking_carrier']} ${o['tracking_no']}'),
                  if (o['status'] == 'paid' && !widget.asBuyer)
                    Text('발송 기한 ${kstDateTime(DateTime.parse(o['ship_by'] as String))}'),
                  if (o['confirm_by'] != null && o['status'] == 'delivered')
                    Text('확인 기한 ${kstDateTime(DateTime.parse(o['confirm_by'] as String))} (지나면 자동 구매확정)'),
                  if (_refundOf(o) case final r?) Text('환불: ${_refundStatusText[r['status']] ?? r['status']}'),
                  if (o['settled_amount'] != null && !widget.asBuyer) Text('정산 금액 ${won(o['settled_amount'] as int)}'),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: _actions(o)),
                ]),
              ),
            ),
        ]);
      },
    );
  }
}
