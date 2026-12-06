import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// Four segments: before, pump, after, payment. [current] is 1-based.
class StepProgress extends StatelessWidget {
  const StepProgress({
    super.key,
    required this.current,
    this.total = 4,
    this.onDark = false,
  });

  final int current;
  final int total;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 1; i <= total; i++) ...[
          if (i > 1) const SizedBox(width: 6),
          Expanded(
            child: Container(
              key: ValueKey('segment-$i'),
              height: 4,
              decoration: BoxDecoration(
                color: i <= current
                    ? AppColors.primary
                    : (onDark ? Colors.white24 : AppColors.surfaceVariant),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
