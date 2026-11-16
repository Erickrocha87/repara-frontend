import 'dart:math' show pi;

import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/core/formatting/plural.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';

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
    required this.position,
    required this.selected,
    required this.onTap,
  });

  /// Demanda exibida pelo pino.
  final DemandaProxima demand;

  /// Posição da ponta do pino na tela (coordenadas do Stack pai).
  final Offset position;

  /// Se o pino está selecionado (destacado com sombra maior).
  final bool selected;

  /// Acionado ao tocar o pino.
  final VoidCallback onTap;

  /// Cor do pino conforme a categoria da demanda.
  static Color _colorFor(Categoria categoria) {
    switch (categoria.codigo) {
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

  @override
  Widget build(BuildContext context) {
    final color = _colorFor(demand.categoria);
    final badgeText = demand.relatos.toString();
    final markerSize = ReparaSizes.mapMarkerWidth.toDouble();
    final pinTop = position.dy - ReparaSizes.mapMarkerHeight;
    final pinLeft = position.dx - markerSize / 2;

    return Semantics(
      label:
          '${demand.tituloExibicao}, ${pluralRelatos(demand.relatos)}, '
          '${_statusSemantics(demand.status)}',
      hint: 'Toque para selecionar esta demanda',
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox.fromSize(
          size: const Size(
            ReparaSizes.minTouchTarget,
            ReparaSizes.minTouchTarget,
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Corpo do pino (círculo colorido).
              Positioned(
                top: pinTop,
                left: pinLeft,
                child: Container(
                  width: markerSize,
                  height: markerSize,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected ? ReparaColors.brandInk : Colors.white,
                      width: selected
                          ? ReparaSizes.hairline * 2
                          : ReparaSizes.hairline,
                    ),
                    boxShadow: selected ? ReparaShadows.marker : null,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.location_pin,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ),
              // Ponta do pino (losango abaixo do círculo).
              Positioned(
                top: pinTop + markerSize - 7,
                left: pinLeft + markerSize / 2 - 6,
                child: Transform.rotate(
                  angle: pi / 4,
                  child: Container(width: 12, height: 12, color: color),
                ),
              ),
              // Badge branco com contagem de relatos.
              Positioned(
                top: pinTop + 2,
                left: pinLeft + markerSize - ReparaSizes.mapMarkerBadge - 2,
                child: Container(
                  width: ReparaSizes.mapMarkerBadge,
                  height: ReparaSizes.mapMarkerBadge,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: color,
                      width: ReparaSizes.hairline,
                    ),
                    boxShadow: ReparaShadows.marker,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    badgeText,
                    style: ReparaTypography.label.copyWith(
                      color: color,
                      fontWeight: FontWeight.w700,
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
