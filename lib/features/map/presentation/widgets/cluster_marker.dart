import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/features/map/domain/agrupamento.dart';

/// Cluster de demandas: círculo ink com a contagem (AC-6).
///
/// O diâmetro vem de [ConfigAgrupamento.diametroCluster] (44 dp; 38 dp até 9
/// itens). O alvo de toque é no mínimo 48 dp. O widget é centrado na
/// coordenada do centroide: use [boxSizeFor] e `Alignment.center` no
/// `Marker`. O texto ignora o fator de escala do sistema (caixa fixa); a
/// contagem completa está no rótulo semântico.
class ClusterMarker extends StatelessWidget {
  const ClusterMarker({required this.count, required this.onTap, super.key});

  /// Quantidade de demandas agrupadas.
  final int count;

  /// Acionado ao tocar (o chamador aproxima o mapa).
  final VoidCallback onTap;

  static const ConfigAgrupamento _config = ConfigAgrupamento();

  /// Diâmetro desenhado para [count] membros.
  static double diameterFor(int count) => _config.diametroCluster(count);

  /// Caixa total (alvo de toque) para [count] membros.
  static Size boxSizeFor(int count) {
    final lado = diameterFor(count) < ReparaSizes.minTouchTarget
        ? ReparaSizes.minTouchTarget
        : diameterFor(count);
    return Size.square(lado);
  }

  @override
  Widget build(BuildContext context) {
    final diametro = diameterFor(count);
    return Semantics(
      label: '$count demandas nesta região. Aproximar',
      button: true,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox.fromSize(
          size: boxSizeFor(count),
          child: MediaQuery.withNoTextScaling(
            child: Center(
              child: Container(
                key: const ValueKey('cluster-marker-circle'),
                width: diametro,
                height: diametro,
                padding: const EdgeInsets.all(4),
                decoration: const BoxDecoration(
                  color: ReparaColors.ink,
                  shape: BoxShape.circle,
                  boxShadow: ReparaShadows.marker,
                ),
                alignment: Alignment.center,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '$count',
                    maxLines: 1,
                    style: ReparaTypography.label.copyWith(
                      color: ReparaColors.onBrand,
                      fontSize: 14,
                      height: 1,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
