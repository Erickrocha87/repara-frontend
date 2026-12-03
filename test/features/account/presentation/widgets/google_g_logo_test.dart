// Tests for the official Google "G" logo painted with CustomPaint.
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/features/account/presentation/widgets/google_g_logo.dart';

Future<ByteData> _render(GoogleGLogoPainter painter, int size) async {
  final recorder = ui.PictureRecorder();
  painter.paint(Canvas(recorder), Size.square(size.toDouble()));
  final image = await recorder.endRecording().toImage(size, size);
  return (await image.toByteData())!;
}

List<int> _pixel(ByteData data, int size, int x, int y) {
  final i = (y * size + x) * 4;
  final bytes = data.buffer.asUint8List();
  return [bytes[i], bytes[i + 1], bytes[i + 2], bytes[i + 3]];
}

void main() {
  const size = 48;

  test('paints the four brand colors in their regions of the G', () async {
    final data = await _render(const GoogleGLogoPainter(), size);
    // Pontos internos de cada faixa do "G" (grade 48x48).
    expect(_pixel(data, size, 24, 4), [
      0xEA,
      0x43,
      0x35,
      0xFF,
    ], reason: 'vermelho');
    expect(_pixel(data, size, 40, 24), [
      0x42,
      0x85,
      0xF4,
      0xFF,
    ], reason: 'azul');
    expect(_pixel(data, size, 4, 24), [
      0xFB,
      0xBC,
      0x05,
      0xFF,
    ], reason: 'amarelo');
    expect(_pixel(data, size, 24, 44), [
      0x34,
      0xA8,
      0x53,
      0xFF,
    ], reason: 'verde');
  });

  test('leaves the open corners of the G transparent', () async {
    final data = await _render(const GoogleGLogoPainter(), size);
    expect(_pixel(data, size, 44, 4)[3], 0);
  });

  test('opacity below 1 dims the pixels without recoloring them', () async {
    final opaque = _pixel(
      await _render(const GoogleGLogoPainter(), size),
      size,
      24,
      4,
    );
    final dimmed = _pixel(
      await _render(const GoogleGLogoPainter(opacity: 0.38), size),
      size,
      24,
      4,
    );
    // Rendering pode ser pré-multiplicado: só a ordem e a proporção importam.
    expect(dimmed[3], allOf(greaterThan(0), lessThan(opaque[3])));
    expect(dimmed[0], lessThan(opaque[0]));
  });

  test('shouldRepaint reacts to opacity only', () {
    const base = GoogleGLogoPainter();
    expect(base.shouldRepaint(const GoogleGLogoPainter()), isFalse);
    expect(base.shouldRepaint(const GoogleGLogoPainter(opacity: 0.5)), isTrue);
  });

  testWidgets('logo is decorative and excluded from semantics', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: GoogleGLogo(),
      ),
    );
    expect(tester.getSemantics(find.byType(GoogleGLogo)).label, isEmpty);
    expect(find.byType(CustomPaint), findsOneWidget);
    handle.dispose();
  });
}
