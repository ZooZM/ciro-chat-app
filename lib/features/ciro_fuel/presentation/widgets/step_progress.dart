import 'package:flutter/material.dart';

import 'fuel_style.dart';

/// Four segments: dashboard before, fueling and pump, dashboard after,
/// payment (design/screens.md §8, R-2). [current] is 1-based.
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
          if (i > 1) const SizedBox(width: 8),
          Expanded(
            child: Container(
              key: ValueKey('segment-$i'),
              height: 5,
              decoration: BoxDecoration(
                color: i <= current
                    ? (onDark ? FuelColors.detect : FuelColors.primary)
                    : (onDark ? Colors.white24 : FuelColors.border),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
