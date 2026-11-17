import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';

/// Segmented progress bar of the report flow (e.g. 2 of 3 segments filled).
///
/// Announced as "Etapa [current] de [total]". It is not interactive.
class StepProgress extends StatelessWidget {
  const StepProgress({super.key, required this.current, this.total = 3})
    : assert(total >= 1, 'total must be >= 1'),
      assert(current >= 1, 'current must be >= 1'),
      assert(current <= total, 'current must be <= total');

  /// Current step, 1-based; segments up to and including it are filled.
  final int current;

  /// Number of segments.
  final int total;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Etapa $current de $total',
      container: true,
      excludeSemantics: true,
      child: Row(
        children: [
          for (var i = 1; i <= total; i++) ...[
            if (i > 1) const SizedBox(width: ReparaSpacing.xxs),
            Expanded(
              child: DecoratedBox(
                key: ValueKey<String>('step-progress-segment-$i'),
                decoration: BoxDecoration(
                  color: i <= current
                      ? ReparaColors.brandPrimary
                      : ReparaColors.border,
                  borderRadius: BorderRadius.circular(ReparaRadii.pill),
                ),
                child: const SizedBox(height: ReparaSizes.stepProgressHeight),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
