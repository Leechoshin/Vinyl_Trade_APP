import 'package:flutter_test/flutter_test.dart';
import 'package:vinyl_price/models/grade.dart';
import 'package:vinyl_price/models/release.dart';
import 'package:vinyl_price/util/format.dart';

void main() {
  test('등급은 8단계, 높은 순서', () {
    expect(Grade.values.map((g) => g.code).toList(), ['M', 'NM', 'EX+', 'EX', 'VG+', 'VG', 'G', 'P']);
    expect(Grade.fromCode('EX+'), Grade.exPlus);
  });

  test('판매처 링크에 검색어와 음반 ID를 넣는다', () {
    expect(
      buildSiteLink('https://m.bunjang.co.kr/search/products?q={q}', query: '아이유 Love poem LP', releaseId: 1).toString(),
      'https://m.bunjang.co.kr/search/products?q=%EC%95%84%EC%9D%B4%EC%9C%A0%20Love%20poem%20LP',
    );
    expect(
      buildSiteLink('https://www.discogs.com/sell/release/{release_id}', query: 'x', releaseId: 249504).toString(),
      'https://www.discogs.com/sell/release/249504',
    );
  });

  test('금액 표시', () {
    expect(won(53500), '53,500원');
    expect(foreign(25.9, 'USD'), '\$25.90');
    expect(foreign(20, 'EUR'), '20.00 EUR');
  });

  test('서버 응답을 읽는다', () {
    final p = DiscogsPrices.fromJson({
      'lowest': {'amount': 25.99, 'currency': 'USD', 'krw': 36200},
      'numForSale': 12,
      'byGrade': {'NM': {'amount': 30, 'currency': 'USD', 'krw': 41700}, 'EX+': null},
      'fx': {'currency': 'USD', 'krwPerUnit': 1391.2, 'date': '2026-12-01'},
      'fetchedAt': '2026-12-01T10:00:00Z',
      'discogsUrl': 'https://www.discogs.com/sell/release/1',
    });
    expect(p.lowest!.krw, 36200);
    expect(p.byGrade![Grade.nm]!.amount, 30);
    expect(p.byGrade![Grade.exPlus], isNull);
    expect(p.krwPerUsd, 1391.2);

    final c = CommunityPrice.fromJson({'grade': 'VG+', 'median_krw': null, 'report_count': 2});
    expect(c.medianKrw, isNull);
    expect(c.count, 2);
  });
}
