import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';

/// Surface the [StepBadge] sits on.
enum StepBadgeTone {
  /// Dark pill for the capture screen.
  dark,

  /// Soft green pill for light screens.
  light,
}

/// "current de total" pill used by the report flow top bar (e.g. "1 de 3").
class StepBadge extends StatelessWidget {
  const StepBadge({
    super.key,
    required this.current,
    required this.total,
    this.tone = StepBadgeTone.dark,
  }) : assert(current >= 1, 'current must be >= 1'),
       assert(current <= total, 'current must be <= total');

  /// Color tone; defaults to the dark capture pill.
  final StepBadgeTone tone;

  /// Current step, 1-based.
  final int current;

  /// Total number of steps.
  final int total;

  @override
  Widget build(BuildContext context) {
    final isLight = tone == StepBadgeTone.light;
    return Semantics(
      label: 'Etapa $current de $total',
      container: true,
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: ReparaSizes.stepBadgeMinWidth,
          minHeight: ReparaSizes.stepBadgeHeight,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: isLight
                ? ReparaColors.brandSoft
                : ReparaColors.captureSurfaceAlt,
            borderRadius: BorderRadius.circular(ReparaRadii.selector),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: ReparaSpacing.xs),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(
                '$current de $total',
                style: ReparaTypography.label.copyWith(
                  color: isLight
                      ? ReparaColors.brandInk
                      : ReparaColors.captureText,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
