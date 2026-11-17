// Phase 3 widget tests for MapHeader.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/features/map/presentation/widgets/map_header.dart';

import '../../../../helpers/test_screen.dart';

void main() {
  testWidgets('renders tile, wordmark and branding colors', (
    WidgetTester tester,
  ) async {
    useTestScreen(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: const Scaffold(body: MapHeader()),
      ),
    );

    // Tile da marca: quadrado verde com ícone de pin.
    final tile = tester.widget<Container>(
      find.descendant(
        of: find.byType(MapHeader),
        matching: find.byType(Container),
      ),
    );
    final decoration = tile.decoration as BoxDecoration;
    expect(decoration.color, ReparaColors.brandPrimary);

    // Ícone de pin branco dentro do tile.
    final pinIcon = tester.widget<Icon>(find.byIcon(Icons.location_pin));
    expect(pinIcon.color, ReparaColors.onBrand);

    // Wordmark "Repara".
    expect(find.text('Repara'), findsOneWidget);
    final wordmark = tester.widget<Text>(
      find.descendant(
        of: find.byType(MapHeader),
        matching: find.text('Repara'),
      ),
    );
    // O estilo é h1 com a cor brandInk aplicada.
    expect(wordmark.style!.fontFamily, ReparaTypography.fontFamily);
    expect(wordmark.style!.fontSize, ReparaTypography.h1.fontSize);
    expect(wordmark.style!.fontWeight, ReparaTypography.h1.fontWeight);
    expect(wordmark.style!.color, ReparaColors.brandInk);
  });

  testWidgets('has no dead buttons or search icon', (
    WidgetTester tester,
  ) async {
    useTestScreen(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: const Scaffold(body: MapHeader()),
      ),
    );

    expect(find.byIcon(Icons.search), findsNothing);
    expect(find.byType(TextButton), findsNothing);
  });
}
