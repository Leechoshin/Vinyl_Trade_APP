import 'package:flutter/material.dart';

import 'auction_list_screen.dart';
import 'create_auction_screen.dart';
import 'my_deals_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [
      const AuctionListScreen(),
      CreateAuctionScreen(onCreated: () => setState(() => _tab = 0)),
      const MyDealsScreen(),
    ];
    return Scaffold(
      body: pages[_tab],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.album_outlined), label: '경매'),
          NavigationDestination(icon: Icon(Icons.add_circle_outline), label: '판매하기'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), label: '내 거래'),
        ],
      ),
    );
  }
}
