import 'package:flutter_test/flutter_test.dart';
import 'package:repara/core/formatting/plural.dart';

void main() {
  group('pluralRelatos', () {
    test('0 → "0 relatos"', () => expect(pluralRelatos(0), '0 relatos'));
    test(
      '1 → "1 relato" (singular)',
      () => expect(pluralRelatos(1), '1 relato'),
    );
    test('2 → "2 relatos"', () => expect(pluralRelatos(2), '2 relatos'));
    test('10 → "10 relatos"', () => expect(pluralRelatos(10), '10 relatos'));
  });

  group('pluralDemandas', () {
    test('0 → "0 demandas"', () => expect(pluralDemandas(0), '0 demandas'));
    test(
      '1 → "1 demanda" (singular)',
      () => expect(pluralDemandas(1), '1 demanda'),
    );
    test('2 → "2 demandas"', () => expect(pluralDemandas(2), '2 demandas'));
  });

  group('pluralDias', () {
    test('0 → "0 dias"', () => expect(pluralDias(0), '0 dias'));
    test('1 → "1 dia" (singular)', () => expect(pluralDias(1), '1 dia'));
    test('12 → "12 dias"', () => expect(pluralDias(12), '12 dias'));
  });
}
