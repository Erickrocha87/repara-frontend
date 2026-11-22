// Tests for the shared category style (icon, colors and drawn glyph).
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/features/map/presentation/widgets/category_icon.dart';

const _codigos = ['BURACO', 'ESGOTO', 'DEJETO', 'POSTE_CAIDO'];

void main() {
  test('each known category has its own fg and tint', () {
    expect(categoriaColor('BURACO'), ReparaColors.markerBuraco);
    expect(categoriaColor('ESGOTO'), ReparaColors.markerEsgoto);
    expect(categoriaColor('DEJETO'), ReparaColors.markerDejeto);
    expect(categoriaColor('POSTE_CAIDO'), ReparaColors.markerPoste);
    expect(categoriaEstilo('BURACO').tint, ReparaColors.markerBuracoTint);
    expect(categoriaEstilo('ESGOTO').tint, ReparaColors.markerEsgotoTint);
    expect(categoriaEstilo('DEJETO').tint, ReparaColors.markerDejetoTint);
    expect(categoriaEstilo('POSTE_CAIDO').tint, ReparaColors.markerPosteTint);
    expect(categoriaEstilo('POSTE_CAIDO').fg, ReparaColors.markerPoste);
  });

  test('known categories have distinct icons', () {
    final icons = {for (final codigo in _codigos) categoriaIcon(codigo)};
    expect(icons, hasLength(4));
  });

  test('legacy POSTE code is no longer recognized', () {
    expect(categoriaColor('POSTE'), ReparaColors.brandPrimary);
  });

  test('unknown category falls back to the generic pin and brand color', () {
    expect(categoriaIcon('OUTRO'), Icons.location_on);
    expect(categoriaColor('OUTRO'), ReparaColors.brandPrimary);
    expect(categoriaEstilo('OUTRO').fg, ReparaColors.brandPrimary);
    expect(categoriaEstilo('OUTRO').tint, ReparaColors.brandSoft);
  });

  for (final codigo in [..._codigos, 'OUTRO']) {
    test('glyph painter draws something for $codigo', () async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      CategoriaGlyphPainter(
        codigo: codigo,
        color: Colors.black,
      ).paint(canvas, const Size.square(48));
      final image = await recorder.endRecording().toImage(48, 48);
      final data = await image.toByteData();
      final pixels = data!.buffer.asUint8List();
      final hasInk = [for (var i = 3; i < pixels.length; i += 4) pixels[i]]
          .any((alpha) => alpha > 0);
      expect(hasInk, isTrue);
    });
  }

  test('glyph paths differ between categories', () async {
    Future<List<int>> render(String codigo) async {
      final recorder = ui.PictureRecorder();
      CategoriaGlyphPainter(
        codigo: codigo,
        color: Colors.black,
      ).paint(Canvas(recorder), const Size.square(24));
      final image = await recorder.endRecording().toImage(24, 24);
      return (await image.toByteData())!.buffer.asUint8List();
    }

    final renders = {
      for (final codigo in [..._codigos, 'OUTRO']) codigo: await render(codigo),
    };
    for (final a in renders.keys) {
      for (final b in renders.keys) {
        if (a == b) continue;
        expect(renders[a], isNot(equals(renders[b])), reason: '$a vs $b');
      }
    }
  });

  test('shouldRepaint reacts to code and color', () {
    const base = CategoriaGlyphPainter(codigo: 'BURACO', color: Colors.red);
    expect(
      base.shouldRepaint(
        const CategoriaGlyphPainter(codigo: 'BURACO', color: Colors.red),
      ),
      isFalse,
    );
    expect(
      base.shouldRepaint(
        const CategoriaGlyphPainter(codigo: 'ESGOTO', color: Colors.red),
      ),
      isTrue,
    );
    expect(
      base.shouldRepaint(
        const CategoriaGlyphPainter(codigo: 'BURACO', color: Colors.blue),
      ),
      isTrue,
    );
  });

  testWidgets('glyph is decorative without a label', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: CategoriaGlyph(codigo: 'BURACO'),
      ),
    );
    expect(find.bySemanticsLabel('Buraco'), findsNothing);
    expect(tester.getSemantics(find.byType(CategoriaGlyph)).label, isEmpty);
    handle.dispose();
  });

  testWidgets('glyph exposes the label when given', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: CategoriaGlyph(codigo: 'BURACO', semanticLabel: 'Buraco'),
      ),
    );
    expect(find.bySemanticsLabel('Buraco'), findsOneWidget);
    handle.dispose();
  });
}
