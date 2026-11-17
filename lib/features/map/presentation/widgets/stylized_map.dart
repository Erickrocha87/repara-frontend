import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';

/// Mapa estilizado desenhado com [CustomPaint], sem tiles externos nem chave
/// de API (spec §6.1).
///
/// Desenha quadras (`map.block` / `map.blockAlt`), vias (`map.road`) e áreas
/// de água (`map.water`) sobre o fundo `map.canvas`, além do ponto de
/// localização do usuário. O desenho é estilizado e não geograficamente
/// acurado — serve como prótese visual até a integração com mapas reais
/// (pós-MVP, spec §3.2).
class StylizedMapCanvas extends StatelessWidget {
  const StylizedMapCanvas({super.key, required this.regionName});

  /// Nome da região exibida, anunciado por leitores de tela.
  final String regionName;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Mapa de $regionName com demandas próximas',
      container: true,
      child: SizedBox.expand(child: CustomPaint(painter: _MapPainter())),
    );
  }
}

/// Pintor do mapa estilizado.
///
/// Desenha um padrão repetido de quadras e vias, com algumas manchas de água.
/// Não depende de dados geográficos reais; as posições são puramente visuais.
class _MapPainter extends CustomPainter {
  _MapPainter();

  /// Desenha um bloco (quadra) arredondado.
  void _drawBlock(Canvas canvas, Rect rect, Color color) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(ReparaRadii.sm)),
      Paint()..color = color,
    );
  }

  /// Desenha uma via (linha branca) entre blocos.
  void _drawRoad(Canvas canvas, Offset p1, Offset p2) {
    canvas.drawLine(
      p1,
      p2,
      Paint()
        ..color = ReparaColors.mapRoad
        ..strokeWidth = ReparaSizes.hairline * 3
        ..style = PaintingStyle.stroke,
    );
  }

  /// Desenha uma mancha de água com formato orgânico simples.
  void _drawWater(Canvas canvas, Offset center, double radius) {
    final path = Path()
      ..addOval(Rect.fromCircle(center: center, radius: radius));
    canvas.drawPath(path, Paint()..color = ReparaColors.mapWater);
  }

  @override
  void paint(Canvas canvas, Size size) {
    // Fundo do mapa.
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height),
      Paint()..color = ReparaColors.mapCanvas,
    );

    // Quadras e vias em padrão de grade (estilizado, não geo-acurado).
    final blockSize = ReparaSpacing.xxxl.toDouble(); // 40 px
    final roadWidth = ReparaSizes.hairline * 3; // 3 px
    final cell = blockSize + roadWidth;

    for (var y = 0.0; y < size.height; y += cell) {
      for (var x = 0.0; x < size.width; x += cell) {
        final isAlt = ((x / cell).round() + (y / cell).round()) % 2 == 0;
        final blockColor = isAlt
            ? ReparaColors.mapBlock
            : ReparaColors.mapBlockAlt;

        final blockRect = Rect.fromLTWH(x, y, blockSize, blockSize);
        _drawBlock(canvas, blockRect, blockColor);

        // Via horizontal à direita do bloco.
        if (x + blockSize + roadWidth <= size.width) {
          _drawRoad(
            canvas,
            Offset(x + blockSize, y + blockSize / 2),
            Offset(x + blockSize + roadWidth, y + blockSize / 2),
          );
        }
        // Via vertical abaixo do bloco.
        if (y + blockSize + roadWidth <= size.height) {
          _drawRoad(
            canvas,
            Offset(x + blockSize / 2, y + blockSize),
            Offset(x + blockSize / 2, y + blockSize + roadWidth),
          );
        }
      }
    }

    // Manchas de água (posições estéticas fixas).
    _drawWater(canvas, Offset(size.width * 0.78, size.height * 0.22), 34);
    _drawWater(canvas, Offset(size.width * 0.15, size.height * 0.72), 28);
    _drawWater(canvas, Offset(size.width * 0.50, size.height * 0.88), 42);

    // Ponto de localização do usuário: halo azul + ponto central.
    final center = Offset(size.width / 2, size.height / 2);
    canvas.drawCircle(
      center,
      ReparaSizes.mapUserDotHaloRadius,
      Paint()..color = ReparaColors.mapUserDotHalo,
    );
    canvas.drawCircle(
      center,
      ReparaSizes.mapUserDotRadius,
      Paint()
        ..color = ReparaColors.brandPrimary
        ..style = PaintingStyle.fill,
    );
    canvas.drawCircle(
      center,
      ReparaSizes.mapUserDotRingRadius,
      Paint()
        ..color = ReparaColors.onBrand
        ..style = PaintingStyle.stroke
        ..strokeWidth = ReparaSizes.mapUserDotRingWidth,
    );
  }

  @override
  bool shouldRepaint(covariant _MapPainter old) => false;
}
