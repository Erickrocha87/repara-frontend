import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';

/// pt-BR presentation label for [status], shared by [StatusChip] and the
/// semantic labels of the map pin and demand card.
///
/// "Em andamento" is the label of [StatusDemanda.emAndamento] (the backend
/// value, spec Q5), not a domain value of its own.
String statusSemanticLabel(StatusDemanda status) {
  return switch (status) {
    StatusDemanda.aberta => 'Aberta',
    StatusDemanda.emAndamento => 'Em andamento',
    StatusDemanda.resolvida => 'Resolvida',
    StatusDemanda.rejeitada => 'Rejeitada',
  };
}

/// Background and foreground colors of the pill for [status] (design
/// `--s-*`), shared by [StatusChip] and the status timeline dots.
(Color background, Color foreground) statusColors(StatusDemanda status) {
  return switch (status) {
    StatusDemanda.aberta => (
      ReparaColors.statusOpenBackground,
      ReparaColors.statusOpenForeground,
    ),
    StatusDemanda.emAndamento => (
      ReparaColors.statusInProgressBackground,
      ReparaColors.statusInProgressForeground,
    ),
    StatusDemanda.resolvida => (
      ReparaColors.statusResolvedBackground,
      ReparaColors.statusResolvedForeground,
    ),
    StatusDemanda.rejeitada => (
      ReparaColors.statusRejectedBackground,
      ReparaColors.statusRejectedForeground,
    ),
  };
}

/// Compact pill that maps a [StatusDemanda] to the design-system colors and a
/// pt-BR presentation label, drawn as a colored dot followed by the label.
///
/// The spec deliberately couples this core widget to the domain enum: §Fase 1
/// asks for `core/widgets/status_chip.dart` to map every status. "Em andamento"
/// is the presentation label for [StatusDemanda.emAndamento], not a domain
/// value; [label] overrides the default text when the UI needs another label.
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.status, this.label});

  /// Demand status being presented.
  final StatusDemanda status;

  /// Overrides the default pt-BR label for [status].
  final String? label;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = statusColors(status);
    final displayLabel = label ?? statusSemanticLabel(status);

    return Semantics(
      label: 'Status: $displayLabel',
      container: true,
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(
          minHeight: ReparaSizes.statusChipHeight,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: ReparaSpacing.xs,
          vertical: ReparaSpacing.xxs,
        ),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(ReparaRadii.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: ReparaSizes.statusChipDot,
              height: ReparaSizes.statusChipDot,
              decoration: BoxDecoration(
                color: foreground,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: ReparaSpacing.xxs),
            Flexible(
              child: Text(
                displayLabel,
                style: ReparaTypography.label.copyWith(color: foreground),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
