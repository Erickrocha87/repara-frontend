// Phase 3 widget tests for StylizedMapCanvas.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/features/map/presentation/widgets/stylized_map.dart';

void main() {
  testWidgets('renders without overflow and exposes map semantics', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: Scaffold(body: SizedBox.expand(child: const StylizedMapCanvas())),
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
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: Scaffold(body: const StylizedMapCanvas()),
      ),
    );

    final semantics = tester.getSemantics(find.byType(StylizedMapCanvas));
    expect(semantics.label, contains('Mapa'));
  });

  testWidgets('fills available space', (WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: Scaffold(
          body: SizedBox(
            width: 390,
            height: 844,
            child: const StylizedMapCanvas(),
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
