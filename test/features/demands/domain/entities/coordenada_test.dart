import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';

void main() {
  group('Coordenada', () {
    const c1 = Coordenada(latitude: -30.0277, longitude: -51.2287);
    const c1b = Coordenada(latitude: -30.0277, longitude: -51.2287);
    const c2 = Coordenada(latitude: -23.5505, longitude: -46.6333);

    test('equality — mesmas coordenadas são iguais', () {
      expect(c1, equals(c1b));
    });

    test('equality — coordenadas diferentes não são iguais', () {
      expect(c1, isNot(equals(c2)));
    });

    test('hashCode — igual para instâncias iguais', () {
      expect(c1.hashCode, equals(c1b.hashCode));
    });

    test('toString — não expõe latitude nem longitude (privacidade)', () {
      final s = c1.toString();
      expect(s, contains('Coordenada'));
      expect(s, isNot(contains('30.0277')));
      expect(s, isNot(contains('51.2287')));
    });
  });
}
