import 'package:intl/intl.dart';

final _won = NumberFormat('#,###', 'ko_KR');

String won(num amount) => '${_won.format(amount)}원';

/// 손익 표시: "+12,000원", "-3,000원", "0원"
String signedWon(num amount) => amount > 0 ? '+${won(amount)}' : (amount < 0 ? '-${won(-amount)}' : won(0));

/// 외화 표시: USD 는 "$25.99", 나머지는 "25.99 EUR"
String foreign(num amount, String currency) =>
    currency == 'USD' ? '\$${amount.toStringAsFixed(2)}' : '${amount.toStringAsFixed(2)} $currency';

String shortDate(DateTime d) => DateFormat('M월 d일').format(d.toLocal());

/// 판매처 링크 만들기. {q} = 검색어, {release_id} = Discogs 발매반 ID
Uri buildSiteLink(String template, {required String query, required int releaseId}) {
  return Uri.parse(template
      .replaceAll('{q}', Uri.encodeComponent(query))
      .replaceAll('{release_id}', '$releaseId'));
}
