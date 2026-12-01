import 'package:flutter_test/flutter_test.dart';
import 'package:vinyl_auction/models/grade.dart';
import 'package:vinyl_auction/util/bid_rules.dart';
import 'package:vinyl_auction/util/format.dart';

void main() {
  test('등급은 8단계, 높은 순서', () {
    expect(Grade.values.map((g) => g.code).toList(), ['M', 'NM', 'EX+', 'EX', 'VG+', 'VG', 'G', 'P']);
    expect(Grade.fromCode('EX+'), Grade.exPlus);
    expect(Grade.nm.stepsBetween(Grade.vgPlus), 3);
  });

  test('최소 입찰 단위는 서버 표와 같다', () {
    expect(bidIncrement(9999), 500);
    expect(bidIncrement(10000), 1000);
    expect(bidIncrement(50000), 2000);
    expect(bidIncrement(100000), 5000);
    expect(bidIncrement(500000), 10000);
    expect(minNextBid(startPrice: 10000, currentPrice: 10000, bidCount: 0), 10000);
    expect(minNextBid(startPrice: 10000, currentPrice: 21000, bidCount: 3), 22000);
  });

  test('현재가 3배 초과는 추가 확인', () {
    expect(needsExtraConfirm(amount: 30001, currentPrice: 10000), isTrue);
    expect(needsExtraConfirm(amount: 30000, currentPrice: 10000), isFalse);
  });

  test('남은 시간 표시', () {
    final now = DateTime(2026, 12, 1, 20);
    expect(remaining(now.add(const Duration(days: 2, hours: 3)), now: now), '2일 3시간');
    expect(remaining(now.add(const Duration(minutes: 4, seconds: 5)), now: now), '4분 05초');
    expect(remaining(now.subtract(const Duration(seconds: 1)), now: now), '마감');
  });
}
