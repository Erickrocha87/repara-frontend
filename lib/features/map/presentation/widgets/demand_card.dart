import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/core/formatting/distance.dart';
import 'package:repara/core/formatting/plural.dart';
import 'package:repara/core/widgets/status_chip.dart';
import 'package:repara/core/widgets/surface_card.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';

/// Card de uma demanda próxima, exibido na lista do bottom sheet do mapa.
///
/// Thumbnail (ícone da categoria sobre fundo suave), título, endereço,
/// contagem de relatos e chip de status. Toque no card seleciona o pino
/// correspondente no mapa (via [onTap]).
class DemandCard extends StatelessWidget {
  const DemandCard({
    super.key,
    required this.demand,
    required this.selected,
    required this.onTap,
  });

  /// Demanda apresentada no card.
  final DemandaProxima demand;

  /// Se este card está selecionado (pino destacado no mapa).
  final bool selected;

  /// Acionado ao tocar o card.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label:
          '${demand.tituloExibicao}, ${demand.enderecoFormatado}, '
          '${pluralRelatos(demand.relatos)}, '
          '${_statusSemantics(demand.status)}, '
          '${formatDistance(demand.distanciaMetros)} de distância',
      button: true,
      child: SurfaceCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(
          horizontal: ReparaSpacing.md,
          vertical: ReparaSpacing.sm,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Thumbnail: ícone da categoria sobre fundo suave.
            Container(
              width: ReparaSizes.iconTile * 1.6,
              height: ReparaSizes.iconTile * 1.6,
              decoration: BoxDecoration(
                color: ReparaColors.surfaceMuted,
                borderRadius: BorderRadius.circular(ReparaRadii.md),
              ),
              alignment: Alignment.center,
              child: Icon(
                _iconFor(demand.categoria.codigo),
                color: _colorFor(demand.categoria.codigo),
                size: ReparaSpacing.lg,
              ),
            ),
            const SizedBox(width: ReparaSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    demand.tituloExibicao,
                    style: ReparaTypography.title.copyWith(
                      color: selected ? ReparaColors.brandPrimary : null,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: ReparaSpacing.xxs),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          demand.enderecoFormatado,
                          style: ReparaTypography.bodySmall.copyWith(
                            color: ReparaColors.inkMuted,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: ReparaSpacing.xs),
                      Text(
                        formatDistance(demand.distanciaMetros),
                        style: ReparaTypography.caption.copyWith(
                          color: ReparaColors.inkMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: ReparaSpacing.xs),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          pluralRelatos(demand.relatos),
                          style: ReparaTypography.caption.copyWith(
                            color: ReparaColors.inkMuted,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: ReparaSpacing.sm),
                      StatusChip(status: demand.status),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Ícone da categoria para o thumbnail.
  static IconData _iconFor(String codigo) {
    switch (codigo) {
      case 'BURACO':
        return Icons.route;
      case 'ESGOTO':
        return Icons.report;
      case 'DEJETO':
        return Icons.delete_outline;
      case 'POSTE_CAIDO':
      case 'POSTE':
        return Icons.lightbulb_outline;
      default:
        return Icons.location_on;
    }
  }

  /// Cor do ícone conforme a categoria.
  static Color _colorFor(String codigo) {
    switch (codigo) {
      case 'BURACO':
        return ReparaColors.markerBuraco;
      case 'ESGOTO':
        return ReparaColors.markerEsgoto;
      case 'DEJETO':
        return ReparaColors.markerDejeto;
      case 'POSTE_CAIDO':
      case 'POSTE':
        return ReparaColors.markerPoste;
      default:
        return ReparaColors.brandPrimary;
    }
  }

  /// Rótulo de semântica para o status (label de apresentação, não o enum).
  String _statusSemantics(StatusDemanda status) {
    switch (status) {
      case StatusDemanda.aberta:
        return 'Aberta';
      case StatusDemanda.emAndamento:
        return 'Encaminhada';
      case StatusDemanda.resolvida:
        return 'Resolvida';
      case StatusDemanda.rejeitada:
        return 'Rejeitada';
    }
  }
}
