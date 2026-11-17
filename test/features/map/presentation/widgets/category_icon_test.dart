// Tests for the shared category style (icon + color).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/features/map/presentation/widgets/category_icon.dart';

void main() {
  test('each known category has its own color', () {
    expect(categoriaColor('BURACO'), ReparaColors.markerBuraco);
    expect(categoriaColor('ESGOTO'), ReparaColors.markerEsgoto);
    expect(categoriaColor('DEJETO'), ReparaColors.markerDejeto);
    expect(categoriaColor('POSTE_CAIDO'), ReparaColors.markerPoste);
    expect(categoriaColor('POSTE'), ReparaColors.markerPoste);
  });

  test('known categories have distinct icons', () {
    final icons = {
      for (final codigo in ['BURACO', 'ESGOTO', 'DEJETO', 'POSTE_CAIDO'])
        categoriaIcon(codigo),
    };
    expect(icons, hasLength(4));
    expect(categoriaIcon('POSTE'), categoriaIcon('POSTE_CAIDO'));
  });

  test('unknown category falls back to the generic pin and brand color', () {
    expect(categoriaIcon('OUTRO'), Icons.location_on);
    expect(categoriaColor('OUTRO'), ReparaColors.brandPrimary);
  });
}
