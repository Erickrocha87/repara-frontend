// Phase 3 widget tests for LocationPickerSheet.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/features/map/domain/mock_regions.dart';
import 'package:repara/features/map/presentation/widgets/location_picker_sheet.dart';

void main() {
  testWidgets('renders all mock regions and check on selected', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: Scaffold(
          body: LocationPickerSheet(
            regions: mockRegions,
            selectedRegion: mockRegions.first,
            onRegionSelected: (_) {},
          ),
        ),
      ),
    );

    expect(find.text('Escolha a região'), findsOneWidget);

    for (final region in mockRegions) {
      expect(find.text(region.nome), findsOneWidget);
    }

    // A região selecionada mostra check.
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
  });

  testWidgets('calls onRegionSelected when a region is tapped', (
    WidgetTester tester,
  ) async {
    String? selectedId;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: Scaffold(
          body: LocationPickerSheet(
            regions: mockRegions,
            selectedRegion: mockRegions.first,
            onRegionSelected: (region) => selectedId = region.nome,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Porto Alegre · Bela Vista'));
    expect(selectedId, 'Porto Alegre · Bela Vista');
  });
}
