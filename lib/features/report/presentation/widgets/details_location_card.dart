import 'package:flutter/material.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/core/formatting/coordinate.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/report/domain/origem_localizacao.dart';

/// Card de local em Detalhes: coordenadas formatadas (sem geocodificação
/// reversa, spec A-6), a origem/precisão numa etiqueta e, embaixo, de onde vem
/// o local ([dica]) ao lado de "Ajustar pino".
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
    required this.dica,
    this.dicaKey,
  });

  static const ajustarPinoKey = Key('details-adjust-pin');

  final Coordenada coordenada;
  final OrigemLocalizacao origem;
  final double? precisaoMetros;
  final VoidCallback onAjustarPino;

  /// De onde vem o local (vale também para fotos da galeria).
  final String dica;
  final Key? dicaKey;

  /// "GPS do aparelho · ±N m" ou "Ajustado manualmente".
  String get origemTexto {
    switch (origem) {
      case OrigemLocalizacao.ajustada:
        return 'Ajustado manualmente';
      case OrigemLocalizacao.gps:
        final precisao = precisaoMetros;
        return precisao == null
            ? 'GPS do aparelho'
            : 'GPS do aparelho · ±${precisao.round()} m';
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final textoGrande = MediaQuery.textScalerOf(context).scale(10) > 11.5;
    final textoDica = Text(
      dica,
      key: dicaKey,
      style: textTheme.labelSmall?.copyWith(color: ReparaColors.inkMuted),
    );
    final botao = OutlinedButton.icon(
      key: ajustarPinoKey,
      onPressed: onAjustarPino,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, ReparaSizes.minTouchTarget),
        padding: const EdgeInsets.symmetric(horizontal: ReparaSpacing.sm),
        foregroundColor: ReparaColors.brandInk,
        side: const BorderSide(color: ReparaColors.borderStrong),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ReparaRadii.md),
        ),
      ),
      icon: const Icon(Icons.place_outlined, size: ReparaSizes.iconXs),
      label: const Text('Ajustar pino'),
    );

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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const ExcludeSemantics(child: _MiniMapa()),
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
                        style: textTheme.titleMedium?.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: ReparaSpacing.xxs),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: ReparaColors.brandSoft,
                          borderRadius: BorderRadius.circular(ReparaRadii.pill),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: ReparaSpacing.xs,
                            vertical: ReparaSpacing.xxs / 2,
                          ),
                          child: Text(
                            origemTexto,
                            style: textTheme.labelSmall?.copyWith(
                              color: ReparaColors.brandInk,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: ReparaSpacing.sm),
            const Divider(height: ReparaSizes.hairline),
            const SizedBox(height: ReparaSpacing.xs),
            // Com texto grande a dica e o botão não cabem lado a lado: o botão
            // desce para baixo da dica.
            if (textoGrande) ...[
              textoDica,
              const SizedBox(height: ReparaSpacing.xs),
              Align(alignment: Alignment.centerLeft, child: botao),
            ] else
              Row(
                children: [
                  Expanded(child: textoDica),
                  const SizedBox(width: ReparaSpacing.xs),
                  botao,
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Recorte de mapa decorativo com o ponto azul da posição do aparelho.
class _MiniMapa extends StatelessWidget {
  const _MiniMapa();

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(ReparaRadii.md),
      child: const SizedBox.square(
        dimension: ReparaSizes.demandThumbnail,
        child: CustomPaint(painter: _MiniMapaPainter()),
      ),
    );
  }
}

class _MiniMapaPainter extends CustomPainter {
  const _MiniMapaPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = ReparaColors.mapCanvas,
    );
    final rua = Paint()
      ..color = ReparaColors.mapRoad
      ..strokeCap = StrokeCap.butt;
    canvas
      ..drawLine(Offset(0, h * 0.62), Offset(w, h * 0.34), rua..strokeWidth = 7)
      ..drawLine(Offset(w * 0.34, 0), Offset(w * 0.34, h), rua..strokeWidth = 4)
      ..drawLine(
        Offset(w * 0.72, 0),
        Offset(w * 0.72, h),
        rua..strokeWidth = 4,
      );
    final centro = Offset(w / 2, h / 2);
    canvas
      ..drawCircle(
        centro,
        ReparaSizes.mapUserDotHaloRadius,
        Paint()..color = ReparaColors.mapUserDotHalo,
      )
      ..drawCircle(
        centro,
        ReparaSizes.mapUserDotRingRadius,
        Paint()..color = ReparaColors.surface,
      )
      ..drawCircle(
        centro,
        ReparaSizes.mapUserDotRadius,
        Paint()..color = ReparaColors.userLocation,
      );
  }

  @override
  bool shouldRepaint(_MiniMapaPainter oldDelegate) => false;
}
