import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/core/formatting/distance.dart';
import 'package:repara/core/formatting/plural.dart';
import 'package:repara/core/widgets/status_chip.dart';
import 'package:repara/core/widgets/surface_card.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/map/presentation/widgets/category_icon.dart';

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
          '${statusSemanticLabel(demand.status)}, '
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
              width: ReparaSizes.demandThumbnail,
              height: ReparaSizes.demandThumbnail,
              decoration: BoxDecoration(
                color: ReparaColors.surfaceMuted,
                borderRadius: BorderRadius.circular(ReparaRadii.md),
              ),
              alignment: Alignment.center,
              child: Icon(
                categoriaIcon(demand.categoria.codigo),
                color: categoriaColor(demand.categoria.codigo),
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
                  // Wrap: com texto grande o chip desce para a linha de baixo
                  // em vez de estourar a largura.
                  Wrap(
                    spacing: ReparaSpacing.sm,
                    runSpacing: ReparaSpacing.xxs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        pluralRelatos(demand.relatos),
                        style: ReparaTypography.caption.copyWith(
                          color: ReparaColors.inkMuted,
                        ),
                      ),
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
}
