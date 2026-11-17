// Phase 3 widget tests for StylizedMapCanvas.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/features/map/presentation/widgets/stylized_map.dart';

import '../../../../helpers/test_screen.dart';

const _region = 'Porto Alegre · Centro Histórico';

void main() {
  testWidgets('renders without overflow and exposes map semantics', (
    WidgetTester tester,
  ) async {
    useTestScreen(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: const Scaffold(
          body: SizedBox.expand(child: StylizedMapCanvas(regionName: _region)),
        ),
      ),
    );

    expect(find.byType(StylizedMapCanvas), findsOneWidget);
    // O StylizedMapCanvas contém exatamente um CustomPaint.
    expect(
      find.descendant(
        of: find.byType(StylizedMapCanvas),
        matching: find.byType(CustomPaint),
      ),
      findsOneWidget,
    );
  });

  testWidgets('semantics label announces map', (WidgetTester tester) async {
    useTestScreen(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: const Scaffold(body: StylizedMapCanvas(regionName: _region)),
      ),
    );

    final semantics = tester.getSemantics(find.byType(StylizedMapCanvas));
    expect(semantics.label, contains('Mapa'));
    expect(semantics.label, contains(_region));
  });

  testWidgets('semantics label follows the region name parameter', (
    WidgetTester tester,
  ) async {
    useTestScreen(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: const Scaffold(
          body: StylizedMapCanvas(regionName: 'Porto Alegre · Bela Vista'),
        ),
      ),
    );

    final label = tester.getSemantics(find.byType(StylizedMapCanvas)).label;
    expect(label, contains('Porto Alegre · Bela Vista'));
    expect(label, isNot(contains('Centro Histórico')));
  });

  testWidgets('fills available space', (WidgetTester tester) async {
    useTestScreen(tester);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: const Scaffold(
          body: SizedBox(
            width: 390,
            height: 844,
            child: StylizedMapCanvas(regionName: _region),
          ),
        ),
      ),
    );

    final canvas = find
        .descendant(
          of: find.byType(StylizedMapCanvas),
          matching: find.byType(CustomPaint),
        )
        .first;
    final size = tester.getSize(canvas);
    expect(size.width, 390);
    expect(size.height, 844);
  });
}
