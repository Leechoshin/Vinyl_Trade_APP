import 'package:flutter/material.dart';

import '../models/grade.dart';

/// "판 EX+" 처럼 등급을 작은 배지로 보여줍니다. 등급이 높을수록 진한 색.
class GradeBadge extends StatelessWidget {
  const GradeBadge({super.key, required this.label, required this.grade});

  final String label;
  final Grade grade;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final strong = grade.index <= Grade.ex.index;
    return Tooltip(
      message: '${grade.englishName}: ${grade.description}',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: strong ? scheme.primaryContainer : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text('$label ${grade.code}', style: Theme.of(context).textTheme.labelMedium),
      ),
    );
  }
}
