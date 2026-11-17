import 'package:flutter/material.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/core/formatting/coordinate.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/report/domain/origem_localizacao.dart';

/// Card de local em Detalhes: coordenadas formatadas (sem geocodificação
/// reversa, spec A-6), origem/precisão e "Ajustar pino".
///
/// As coordenadas só aparecem como texto visível; nunca vão para log nem para
/// um rótulo de semântica à parte.
class DetailsLocationCard extends StatelessWidget {
  const DetailsLocationCard({
    super.key,
    required this.coordenada,
    required this.origem,
    required this.precisaoMetros,
    required this.onAjustarPino,
  });

  static const ajustarPinoKey = Key('details-adjust-pin');

  final Coordenada coordenada;
  final OrigemLocalizacao origem;
  final double? precisaoMetros;
  final VoidCallback onAjustarPino;

  /// "GPS do aparelho · precisão ±N m" ou "ajustado manualmente".
  String get origemTexto {
    switch (origem) {
      case OrigemLocalizacao.ajustada:
        return 'ajustado manualmente';
      case OrigemLocalizacao.gps:
        final precisao = precisaoMetros;
        return precisao == null
            ? 'GPS do aparelho'
            : 'GPS do aparelho · precisão ±${precisao.round()} m';
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: ReparaColors.surface,
        borderRadius: BorderRadius.circular(ReparaRadii.lg),
        border: Border.all(
          color: ReparaColors.border,
          width: ReparaSizes.hairline,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(ReparaSpacing.sm),
        child: Row(
          children: [
            const DecoratedBox(
              decoration: BoxDecoration(
                color: ReparaColors.mapCanvas,
                borderRadius: BorderRadius.all(Radius.circular(ReparaRadii.md)),
              ),
              child: SizedBox.square(
                dimension: ReparaSizes.demandThumbnail,
                child: Icon(
                  Icons.location_on,
                  color: ReparaColors.markerEsgoto,
                ),
              ),
            ),
            const SizedBox(width: ReparaSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    formatCoordinates(
                      coordenada.latitude,
                      coordenada.longitude,
                    ),
                    style: textTheme.titleMedium,
                  ),
                  const SizedBox(height: ReparaSpacing.xxs),
                  Text(
                    origemTexto,
                    style: textTheme.labelSmall?.copyWith(
                      color: ReparaColors.inkMuted,
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      key: ajustarPinoKey,
                      onPressed: onAjustarPino,
                      style: TextButton.styleFrom(
                        minimumSize: const Size.square(
                          ReparaSizes.minTouchTarget,
                        ),
                        padding: EdgeInsets.zero,
                        alignment: Alignment.centerLeft,
                      ),
                      child: const Text('Ajustar pino'),
                    ),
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
