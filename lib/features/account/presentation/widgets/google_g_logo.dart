import 'package:flutter/material.dart';

/// "G" oficial do Google nas quatro cores da marca, desenhado a partir dos
/// paths do kit (grade 48x48). Sem recolorir nem distorcer: as cores são fixas.
///
/// Decorativo: fica fora da semântica (o rótulo do botão já anuncia a ação).
/// [opacity] permite o estado desabilitado do botão sem trocar as cores.
class GoogleGLogo extends StatelessWidget {
  const GoogleGLogo({this.size = 20, this.opacity = 1, super.key});

  final double size;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: GoogleGLogoPainter(opacity: opacity)),
      ),
    );
  }
}

/// Pinta o "G" do Google. Cores: azul `#4285F4`, verde `#34A853`,
/// amarelo `#FBBC05`, vermelho `#EA4335`.
class GoogleGLogoPainter extends CustomPainter {
  const GoogleGLogoPainter({this.opacity = 1});

  final double opacity;

  static const Color _azul = Color(0xFF4285F4);
  static const Color _verde = Color(0xFF34A853);
  static const Color _amarelo = Color(0xFFFBBC05);
  static const Color _vermelho = Color(0xFFEA4335);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / 48;
    canvas.save();
    canvas.scale(scale);
    _fill(canvas, _vermelho, _redPath());
    _fill(canvas, _azul, _bluePath());
    _fill(canvas, _amarelo, _yellowPath());
    _fill(canvas, _verde, _greenPath());
    canvas.restore();
  }

  void _fill(Canvas canvas, Color cor, Path path) {
    final paint = Paint()
      ..style = PaintingStyle.fill
      ..color = cor.withValues(alpha: cor.a * opacity);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(GoogleGLogoPainter oldDelegate) =>
      oldDelegate.opacity != opacity;
}

Path _redPath() {
  return Path()
    ..moveTo(24, 9.5)
    ..relativeCubicTo(3.54, 0, 6.71, 1.22, 9.21, 3.6)
    ..relativeLineTo(6.85, -6.85)
    ..cubicTo(35.9, 2.38, 30.47, 0, 24, 0)
    ..cubicTo(14.62, 0, 6.51, 5.38, 2.56, 13.22)
    ..relativeLineTo(7.98, 6.19)
    ..cubicTo(12.43, 13.72, 17.74, 9.5, 24, 9.5)
    ..close();
}

Path _bluePath() {
  return Path()
    ..moveTo(46.98, 24.55)
    ..relativeCubicTo(0, -1.57, -0.15, -3.09, -0.38, -4.55)
    ..lineTo(24, 20)
    ..lineTo(24, 29.02)
    ..lineTo(36.94, 29.02)
    ..cubicTo(36.36, 31.98, 34.68, 34.5, 32.16, 36.2)
    ..lineTo(39.89, 42.2)
    ..cubicTo(44.4, 38.02, 46.98, 31.84, 46.98, 24.55)
    ..close();
}

Path _yellowPath() {
  return Path()
    ..moveTo(10.53, 28.59)
    ..relativeCubicTo(-0.48, -1.45, -0.76, -2.99, -0.76, -4.59)
    ..cubicTo(9.77, 22.4, 10.04, 20.86, 10.53, 19.41)
    ..lineTo(2.55, 13.22)
    ..cubicTo(0.92, 16.46, 0, 20.12, 0, 24)
    ..cubicTo(0, 27.88, 0.92, 31.54, 2.56, 34.78)
    ..lineTo(10.53, 28.59)
    ..close();
}

Path _greenPath() {
  return Path()
    ..moveTo(24, 48)
    ..relativeCubicTo(6.48, 0, 11.93, -2.13, 15.89, -5.81)
    ..relativeLineTo(-7.73, -6)
    ..relativeCubicTo(-2.15, 1.45, -4.92, 2.3, -8.16, 2.3)
    ..relativeCubicTo(-6.26, 0, -11.57, -4.22, -13.47, -9.91)
    ..relativeLineTo(-7.98, 6.19)
    ..cubicTo(6.51, 42.62, 14.62, 48, 24, 48)
    ..close();
}
