import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';

/// "Demonstração" seal: the single place that labels mock data as such (spec
/// R-2). Every mock-backed value shown to the user (confidence, similarity,
/// queue, agency, "Confirmada") must carry it.
///
/// Non-interactive. Screen readers hear "Dados de demonstração". Text and
/// height scale with the system text scale; the label wraps instead of
/// overflowing in narrow parents.
class DemoBadge extends StatelessWidget {
  const DemoBadge({super.key});

  static const String label = 'Demonstração';
  static const String semanticLabel = 'Dados de demonstração';

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticLabel,
      container: true,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: ReparaColors.surfaceMuted,
          borderRadius: BorderRadius.circular(ReparaRadii.pill),
          border: Border.all(
            color: ReparaColors.border,
            width: ReparaSizes.hairline,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: ReparaSpacing.xs,
            vertical: ReparaSpacing.xxs / 2,
          ),
          child: Text(
            label,
            style: ReparaTypography.label.copyWith(
              color: ReparaColors.inkMuted,
            ),
          ),
        ),
      ),
    );
  }
}
