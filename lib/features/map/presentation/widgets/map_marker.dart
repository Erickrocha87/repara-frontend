import 'dart:math' show pi, sqrt2;

import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/core/formatting/plural.dart';
import 'package:repara/core/widgets/status_chip.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/map/presentation/widgets/category_icon.dart';

/// Pino de demanda posicionado sobre o mapa estilizado.
///
/// O pino tem cor por categoria (spec §5.1: `marker.*`), um badge branco com a
/// contagem de relatos e estados normal/selecionado. O alvo de toque respeita
/// o mínimo de 48 × 48 px. A semântica anuncia título, relatos e status para
/// leitores de tela.
class MapMarker extends StatelessWidget {
  const MapMarker({
    super.key,
    required this.demand,
    required this.selected,
    required this.onTap,
  });

  /// Tamanho do box do pino (e do alvo de toque, >= 48 x 48). A ponta do pino
  /// fica no centro da base: quem posiciona o widget alinha esse ponto à
  /// coordenada geográfica.
  static const Size boxSize = Size(
    ReparaSizes.minTouchTarget,
    ReparaSizes.mapMarkerBoxHeight,
  );

  /// Demanda exibida pelo pino.
  final DemandaProxima demand;

  /// Se o pino está selecionado (destacado com sombra maior).
  final bool selected;

  /// Acionado ao tocar o pino.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = categoriaColor(demand.categoria.codigo);
    final badgeText = demand.relatos.toString();
    const markerSize = ReparaSizes.mapMarkerWidth;
    const tipSize = ReparaSizes.mapMarkerTip;
    // Tudo é desenhado relativo ao próprio box: círculo no topo, centralizado,
    // e a ponta do pino na base central (= ponto geográfico).
    final pinLeft = (boxSize.width - markerSize) / 2;
    const pinTop = 0.0;

    return Semantics(
      label:
          '${demand.tituloExibicao}, ${pluralRelatos(demand.relatos)}, '
          '${statusSemanticLabel(demand.status)}; Demonstração',
      hint: 'Toque para selecionar esta demanda',
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox.fromSize(
          size: boxSize,
          child: Stack(
            // Só a sombra do pino selecionado extrapola o box.
            clipBehavior: Clip.none,
            children: [
              // Corpo do pino (círculo colorido).
              Positioned(
                top: pinTop,
                left: pinLeft,
                child: Container(
                  key: const ValueKey('map-marker-body'),
                  width: markerSize,
                  height: markerSize,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected
                          ? ReparaColors.brandInk
                          : ReparaColors.onBrand,
                      width: selected
                          ? ReparaSizes.hairline * 2
                          : ReparaSizes.hairline,
                    ),
                    boxShadow: selected ? ReparaShadows.marker : null,
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    categoriaIcon(demand.categoria.codigo),
                    color: ReparaColors.onBrand,
                    size: ReparaSizes.mapMarkerIcon,
                  ),
                ),
              ),
              // Ponta do pino (losango abaixo do círculo): o vértice inferior
              // do losango toca a base do box.
              Positioned(
                top: boxSize.height - tipSize * sqrt2 / 2 - tipSize / 2,
                left: boxSize.width / 2 - tipSize / 2,
                child: Transform.rotate(
                  angle: pi / 4,
                  child: Container(
                    width: tipSize,
                    height: tipSize,
                    color: color,
                  ),
                ),
              ),
              // Badge branco com contagem de relatos.
              Positioned(
                top: pinTop + ReparaSizes.mapMarkerBadgeInset,
                left:
                    pinLeft +
                    markerSize -
                    ReparaSizes.mapMarkerBadge -
                    ReparaSizes.mapMarkerBadgeInset,
                child: Container(
                  width: ReparaSizes.mapMarkerBadge,
                  height: ReparaSizes.mapMarkerBadge,
                  decoration: BoxDecoration(
                    color: ReparaColors.onBrand,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: color,
                      width: ReparaSizes.hairline,
                    ),
                    boxShadow: ReparaShadows.marker,
                  ),
                  alignment: Alignment.center,
                  // A contagem já está no rótulo semântico do pino.
                  child: ExcludeSemantics(
                    child: Text(
                      badgeText,
                      style: ReparaTypography.label.copyWith(
                        color: color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
