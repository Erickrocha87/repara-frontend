import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';

void main() {
  final now = DateTime(2025, 1, 15);
  const cat = Categoria(
    id: 1,
    codigo: 'BURACO',
    nome: 'Buraco na Via',
    raioMatchingMetros: 50,
  );
  const loc = Coordenada(latitude: -30.0268, longitude: -51.2301);

  final d1 = Demanda(
    id: 'dem-001',
    categoria: cat,
    localizacao: loc,
    status: StatusDemanda.aberta,
    criadoEm: now,
    atualizadoEm: now,
  );
  final d1b = Demanda(
    id: 'dem-001',
    categoria: cat,
    localizacao: loc,
    status: StatusDemanda.aberta,
    criadoEm: now,
    atualizadoEm: now,
  );
  final d2 = Demanda(
    id: 'dem-002',
    categoria: cat,
    localizacao: loc,
    status: StatusDemanda.resolvida,
    criadoEm: now,
    atualizadoEm: now,
    numeroProtocolo: 'PROTO-001',
  );

  group('Demanda', () {
    test('equality — mesmos valores são iguais', () {
      expect(d1, equals(d1b));
    });

    test('equality — IDs diferentes não são iguais', () {
      expect(d1, isNot(equals(d2)));
    });

    test('hashCode — igual para instâncias iguais', () {
      expect(d1.hashCode, equals(d1b.hashCode));
    });

    test('numeroProtocolo — nulo por padrão', () {
      expect(d1.numeroProtocolo, isNull);
    });

    test('encerradoEm — nulo por padrão', () {
      expect(d1.encerradoEm, isNull);
    });

    test('toString — contém id', () {
      expect(d1.toString(), contains('dem-001'));
    });
  });
}
