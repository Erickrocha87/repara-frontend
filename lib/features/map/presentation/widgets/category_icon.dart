import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';

/// Estilo de apresentação de uma categoria: cor do glifo/pino ([fg]) e fundo
/// suave ([tint]), vindos dos tokens `marker*` (design `--c-*` / `--t-*`).
typedef CategoriaEstilo = ({Color fg, Color tint});

/// Ícone, cor e fundo de uma categoria (pino do mapa e card da lista),
/// indexados por `Categoria.codigo`.
///
/// É um mapeamento puramente visual; códigos desconhecidos usam um ícone
/// genérico de local e a cor da marca. Concentrar tudo num único `switch`
/// evita que pino e card divirjam.
({IconData icon, Color fg, Color tint}) _estiloDaCategoria(String codigo) {
  return switch (codigo) {
    'BURACO' => (
      icon: Icons.route,
      fg: ReparaColors.markerBuraco,
      tint: ReparaColors.markerBuracoTint,
    ),
    'ESGOTO' => (
      icon: Icons.report,
      fg: ReparaColors.markerEsgoto,
      tint: ReparaColors.markerEsgotoTint,
    ),
    'DEJETO' => (
      icon: Icons.delete_outline,
      fg: ReparaColors.markerDejeto,
      tint: ReparaColors.markerDejetoTint,
    ),
    'POSTE_CAIDO' => (
      icon: Icons.lightbulb_outline,
      fg: ReparaColors.markerPoste,
      tint: ReparaColors.markerPosteTint,
    ),
    _ => (
      icon: Icons.location_on,
      fg: ReparaColors.brandPrimary,
      tint: ReparaColors.brandSoft,
    ),
  };
}

/// Ícone Material da categoria [codigo] (legado; prefira [CategoriaGlyph]).
IconData categoriaIcon(String codigo) => _estiloDaCategoria(codigo).icon;

/// Cor da categoria [codigo] (token `marker*`).
Color categoriaColor(String codigo) => _estiloDaCategoria(codigo).fg;

/// Cor de primeiro plano e fundo suave da categoria [codigo].
CategoriaEstilo categoriaEstilo(String codigo) {
  final estilo = _estiloDaCategoria(codigo);
  return (fg: estilo.fg, tint: estilo.tint);
}

/// Glifo desenhado da categoria [codigo], com os traços do design.
///
/// Decorativo por padrão (excluído da semântica); passe [semanticLabel] para
/// expô-lo a leitores de tela.
class CategoriaGlyph extends StatelessWidget {
  const CategoriaGlyph({
    required this.codigo,
    this.size = 24,
    this.color,
    this.semanticLabel,
    super.key,
  });

  final String codigo;
  final double size;

  /// Cor do traço; padrão: cor da categoria.
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final glyph = SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: CategoriaGlyphPainter(
          codigo: codigo,
          color: color ?? categoriaColor(codigo),
        ),
      ),
    );
    if (semanticLabel == null) {
      return ExcludeSemantics(child: glyph);
    }
    return Semantics(label: semanticLabel, image: true, child: glyph);
  }
}

/// Pinta o glifo da categoria numa grade 24x24 (traço 1.9, pontas redondas).
class CategoriaGlyphPainter extends CustomPainter {
  const CategoriaGlyphPainter({required this.codigo, required this.color});

  final String codigo;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / 24;
    canvas.save();
    canvas.scale(scale);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(_pathFor(codigo), paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(CategoriaGlyphPainter oldDelegate) =>
      oldDelegate.codigo != codigo || oldDelegate.color != color;
}

Path _pathFor(String codigo) {
  return switch (codigo) {
    'BURACO' => _buraco(),
    'ESGOTO' => _esgoto(),
    'POSTE_CAIDO' => _poste(),
    'DEJETO' => _dejeto(),
    _ => _generico(),
  };
}

Path _buraco() {
  return Path()
    ..moveTo(3, 18.5)
    ..lineTo(21, 18.5)
    ..moveTo(5.6, 13.6)
    ..cubicTo(6, 11.5, 8.6, 10.1, 11.9, 10.1)
    ..cubicTo(15.3, 10.1, 18, 11.5, 18.5, 13.4)
    ..cubicTo(18.9, 15.2, 16.5, 16.4, 12, 16.4)
    ..cubicTo(7.5, 16.4, 5.2, 15.4, 5.6, 13.6)
    ..close()
    ..moveTo(12, 10.1)
    ..lineTo(11.2, 6.6)
    ..moveTo(15.9, 10.8)
    ..lineTo(17.6, 8.4)
    ..moveTo(8.1, 11)
    ..lineTo(6.3, 8.9);
}

Path _esgoto() {
  return Path()
    ..addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 8.5))
    ..moveTo(6.2, 9)
    ..lineTo(17.8, 9)
    ..moveTo(4.6, 12)
    ..lineTo(19.4, 12)
    ..moveTo(6.2, 15)
    ..lineTo(17.8, 15);
}

Path _poste() {
  return Path()
    ..moveTo(3, 20.5)
    ..lineTo(11, 20.5)
    ..moveTo(6.5, 20.5)
    ..lineTo(15.8, 6)
    ..lineTo(19.5, 7.7)
    ..moveTo(18.3, 7.2)
    ..lineTo(17.3, 9.7)
    ..lineTo(19.7, 10.7)
    ..lineTo(20.7, 8.2);
}

Path _dejeto() {
  return Path()
    ..moveTo(9, 3.8)
    ..cubicTo(10, 4.7, 11, 5.2, 12, 5.2)
    ..cubicTo(13, 5.2, 14, 4.7, 15, 3.8)
    ..moveTo(10, 6.4)
    ..lineTo(14, 6.4)
    ..moveTo(10, 6.4)
    ..cubicTo(6.7, 8.2, 5, 11.4, 5, 14.6)
    ..cubicTo(5, 18.2, 7.9, 20.4, 12, 20.4)
    ..cubicTo(16.1, 20.4, 19, 18.2, 19, 14.6)
    ..cubicTo(19, 11.4, 17.3, 8.2, 14, 6.4);
}

/// Pino genérico (design: pino de localização, grade 20x20 escalada a 24).
Path _generico() {
  final pin = Path()
    ..moveTo(10, 2.6)
    ..cubicTo(7.3, 2.6, 5.1, 4.7, 5.1, 7.4)
    ..cubicTo(5.1, 10.9, 10, 17.3, 10, 17.3)
    ..cubicTo(10, 17.3, 14.9, 10.9, 14.9, 7.4)
    ..cubicTo(14.9, 4.7, 12.7, 2.6, 10, 2.6)
    ..close();
  return pin.transform(
    (Matrix4.identity()..scaleByDouble(1.2, 1.2, 1, 1)).storage,
  );
}
