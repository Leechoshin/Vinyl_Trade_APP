import 'package:intl/intl.dart';

final _won = NumberFormat('#,###', 'ko_KR');

String won(num amount) => '${_won.format(amount)}원';

/// 남은 시간 "2일 3시간", "14분 05초"
String remaining(DateTime until, {DateTime? now}) {
  final d = until.difference(now ?? DateTime.now());
  if (d.isNegative) return '마감';
  if (d.inDays > 0) return '${d.inDays}일 ${d.inHours % 24}시간';
  if (d.inHours > 0) return '${d.inHours}시간 ${d.inMinutes % 60}분';
  return '${d.inMinutes}분 ${(d.inSeconds % 60).toString().padLeft(2, '0')}초';
}

String kstDateTime(DateTime t) => DateFormat('M월 d일 HH:mm').format(t.toLocal());
