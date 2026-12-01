import 'package:flutter/material.dart';

import '../models/auction.dart';
import '../services/api.dart';
import '../util/format.dart';
import '../widgets/countdown_text.dart';
import '../widgets/grade_badge.dart';
import 'auction_detail_screen.dart';

/// 진행 중인 경매 목록 (마감 임박 순)
class AuctionListScreen extends StatefulWidget {
  const AuctionListScreen({super.key});

  @override
  State<AuctionListScreen> createState() => _AuctionListScreenState();
}

class _AuctionListScreenState extends State<AuctionListScreen> {
  late Future<List<Auction>> _future = Api.activeAuctions();

  Future<void> _refresh() async {
    final f = Api.activeAuctions();
    setState(() => _future = f);
    await f;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('진행 중인 경매')),
      body: FutureBuilder<List<Auction>>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text(errorText(snap.error!)));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final items = snap.data!;
          if (items.isEmpty) {
            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(children: const [
                SizedBox(height: 200),
                Center(child: Text('진행 중인 경매가 없어요')),
              ]),
            );
          }
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView.separated(
              itemCount: items.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, i) => _AuctionTile(auction: items[i], onReturn: _refresh),
            ),
          );
        },
      ),
    );
  }
}

class _AuctionTile extends StatelessWidget {
  const _AuctionTile({required this.auction, required this.onReturn});

  final Auction auction;
  final Future<void> Function() onReturn;

  @override
  Widget build(BuildContext context) {
    final r = auction.record!;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Image.network(Api.photoUrl(r.photoPaths.first), width: 64, height: 64, fit: BoxFit.cover),
      ),
      title: Text('${r.artist} - ${r.title}', maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Wrap(spacing: 6, runSpacing: 4, children: [
          GradeBadge(label: '판', grade: r.mediaGrade),
          GradeBadge(label: '자켓', grade: r.sleeveGrade),
        ]),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(won(auction.currentPrice), style: const TextStyle(fontWeight: FontWeight.bold)),
          CountdownText(until: auction.endsAt, style: Theme.of(context).textTheme.bodySmall),
          Text('입찰 ${auction.bidCount}', style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
      onTap: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => AuctionDetailScreen(auctionId: auction.id)),
        );
        await onReturn();
      },
    );
  }
}
