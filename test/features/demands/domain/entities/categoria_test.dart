import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';

void main() {
  group('Categoria', () {
    const cat1 = Categoria(
      id: 1,
      codigo: 'BURACO',
      nome: 'Buraco na Via',
      raioMatchingMetros: 50,
    );
    const cat1b = Categoria(
      id: 1,
      codigo: 'BURACO',
      nome: 'Buraco na Via',
      raioMatchingMetros: 50,
    );
    const cat2 = Categoria(
      id: 2,
      codigo: 'ESGOTO',
      nome: 'Esgoto a Céu Aberto',
      raioMatchingMetros: 100,
    );

    test('equality — mesmos valores são iguais', () {
      expect(cat1, equals(cat1b));
    });

    test('equality — valores diferentes não são iguais', () {
      expect(cat1, isNot(equals(cat2)));
    });

    test('hashCode — igual para instâncias iguais', () {
      expect(cat1.hashCode, equals(cat1b.hashCode));
    });

    test('raioMatchingMetros é opcional (a API real não o expõe)', () {
      const semRaio = Categoria(id: 1, codigo: 'BURACO', nome: 'Buraco');
      expect(semRaio.raioMatchingMetros, isNull);
      expect(semRaio, isNot(equals(cat1)));
      expect(semRaio.toString(), contains('null'));
    });

    test('toString — contém codigo e raioMatchingMetros', () {
      final s = cat1.toString();
      expect(s, contains('BURACO'));
      expect(s, contains('50'));
    });
  });
}
