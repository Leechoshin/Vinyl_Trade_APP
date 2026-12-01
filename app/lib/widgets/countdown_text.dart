import 'dart:async';

import 'package:flutter/material.dart';

import '../util/format.dart';

/// 1초마다 남은 시간을 다시 그립니다. 5분 미만이면 빨간색.
class CountdownText extends StatefulWidget {
  const CountdownText({super.key, required this.until, this.style});

  final DateTime until;
  final TextStyle? style;

  @override
  State<CountdownText> createState() => _CountdownTextState();
}

class _CountdownTextState extends State<CountdownText> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final soon = widget.until.difference(DateTime.now()) < const Duration(minutes: 5);
    return Text(
      remaining(widget.until),
      style: (widget.style ?? const TextStyle()).copyWith(color: soon ? Colors.red : null),
    );
  }
}
