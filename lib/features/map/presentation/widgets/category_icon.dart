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

/// Ícone Material da categoria [codigo] (legado: as telas usam [CategoriaGlyph]).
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

// Conjunto "A · Na rua" (canvas "Repara — ícones das categorias"), os mesmos
// traços do `Icon.tsx` do painel web.

Path _buraco() {
  return Path()
    // Bordas da via em perspectiva e a faixa central.
    ..moveTo(4.5, 21)
    ..lineTo(9.2, 3)
    ..moveTo(19.5, 21)
    ..lineTo(14.8, 3)
    ..moveTo(12, 3)
    ..lineTo(12, 5.2)
    ..moveTo(12, 18.6)
    ..lineTo(12, 21)
    // O buraco e a borda interna.
    ..addOval(
      Rect.fromCenter(center: const Offset(12, 12.4), width: 8.8, height: 5),
    )
    ..moveTo(9.2, 13.4)
    ..cubicTo(10.8, 14.3, 13.2, 14.3, 14.8, 13.4);
}

Path _esgoto() {
  return Path()
    // Tampa do bueiro e a grade.
    ..addOval(
      Rect.fromCenter(center: const Offset(12, 17), width: 16, height: 6.4),
    )
    ..moveTo(8.5, 17)
    ..lineTo(15.5, 17)
    ..moveTo(10, 15.4)
    ..lineTo(14, 15.4)
    ..moveTo(10, 18.6)
    ..lineTo(14, 18.6)
    // Gotas subindo.
    ..moveTo(12, 4)
    ..cubicTo(13.7, 6.1, 14.6, 7.5, 14.6, 8.8)
    ..arcToPoint(const Offset(9.4, 8.8), radius: const Radius.circular(2.6))
    ..cubicTo(9.4, 7.5, 10.3, 6.1, 12, 4)
    ..close()
    ..moveTo(6.4, 9)
    ..cubicTo(7.3, 10.1, 7.8, 10.9, 7.8, 11.6)
    ..arcToPoint(const Offset(5, 11.6), radius: const Radius.circular(1.4))
    ..cubicTo(5, 10.9, 5.5, 10.1, 6.4, 9)
    ..close()
    ..moveTo(17.6, 9)
    ..cubicTo(18.5, 10.1, 19, 10.9, 19, 11.6)
    ..arcToPoint(const Offset(16.2, 11.6), radius: const Radius.circular(1.4))
    ..cubicTo(16.2, 10.9, 16.7, 10.1, 17.6, 9)
    ..close();
}

Path _poste() {
  return Path()
    ..moveTo(3, 20.5)
    ..lineTo(21, 20.5)
    // Base, haste tombando e o braço da luminária.
    ..moveTo(6, 20.5)
    ..lineTo(6, 18.5)
    ..lineTo(15.6, 7)
    ..lineTo(18.6, 8.3)
    ..moveTo(18.2, 8.1)
    ..lineTo(20.8, 9.2)
    ..lineTo(19.8, 11.5)
    ..lineTo(17.4, 10.5)
    ..close()
    // Linhas de queda.
    ..moveTo(10.4, 4.2)
    ..arcToPoint(const Offset(13.8, 3.8), radius: const Radius.circular(9))
    ..moveTo(7.4, 6.7)
    ..arcToPoint(const Offset(9, 5.2), radius: const Radius.circular(9));
}

Path _dejeto() {
  return Path()
    // Nó do saco.
    ..moveTo(9.6, 3.8)
    ..lineTo(12, 6.2)
    ..lineTo(14.4, 3.8)
    ..moveTo(9.8, 7.2)
    ..lineTo(14.2, 7.2)
    // Corpo do saco e a dobra.
    ..moveTo(9.8, 7.2)
    ..cubicTo(6.6, 9, 5, 12, 5, 15.1)
    ..cubicTo(5, 18.7, 7.9, 20.6, 12, 20.6)
    ..cubicTo(16.1, 20.6, 19, 18.7, 19, 15.1)
    ..cubicTo(19, 12, 17.4, 9, 14.2, 7.2)
    ..moveTo(10.4, 12)
    ..cubicTo(11.1, 13.6, 11, 15.6, 10.1, 17.2);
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
