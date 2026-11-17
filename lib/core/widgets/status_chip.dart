import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';

/// pt-BR presentation label for [status], shared by [StatusChip] and the
/// semantic labels of the map pin and demand card.
///
/// "Encaminhada" is the label of [StatusDemanda.emAndamento] (spec assumption
/// A6), not a domain value.
String statusSemanticLabel(StatusDemanda status) {
  return switch (status) {
    StatusDemanda.aberta => 'Aberta',
    StatusDemanda.emAndamento => 'Encaminhada',
    StatusDemanda.resolvida => 'Resolvida',
    StatusDemanda.rejeitada => 'Rejeitada',
  };
}

/// Compact pill that maps a [StatusDemanda] to the design-system colors and a
/// pt-BR presentation label.
///
/// The spec deliberately couples this core widget to the domain enum: §Fase 1
/// asks for `core/widgets/status_chip.dart` to map every status. "Encaminhada"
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
    final (background, foreground) = switch (status) {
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
        child: Text(
          displayLabel,
          style: ReparaTypography.label.copyWith(color: foreground),
        ),
      ),
    );
  }
}
