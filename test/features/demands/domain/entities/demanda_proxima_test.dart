import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';

void main() {
  const cat = Categoria(
    id: 1,
    codigo: 'BURACO',
    nome: 'Buraco na Via',
    raioMatchingMetros: 50,
  );
  const pos = Coordenada(latitude: -30.0268, longitude: -51.2301);

  const d1 = DemandaProxima(
    id: 'd-001',
    categoria: cat,
    tituloExibicao: 'Buraco na Rua dos Andradas',
    enderecoFormatado: 'R. dos Andradas, 1200',
    relatos: 7,
    distanciaMetros: 180,
    status: StatusDemanda.aberta,
    posicaoMapa: pos,
  );
  const d1b = DemandaProxima(
    id: 'd-001',
    categoria: cat,
    tituloExibicao: 'Buraco na Rua dos Andradas',
    enderecoFormatado: 'R. dos Andradas, 1200',
    relatos: 7,
    distanciaMetros: 180,
    status: StatusDemanda.aberta,
    posicaoMapa: pos,
  );
  const d2 = DemandaProxima(
    id: 'd-002',
    categoria: cat,
    tituloExibicao: 'Outro título',
    enderecoFormatado: 'Outro endereço',
    relatos: 1,
    distanciaMetros: 500,
    status: StatusDemanda.emAndamento,
    posicaoMapa: pos,
  );

  group('DemandaProxima', () {
    test('equality — mesmos valores são iguais', () {
      expect(d1, equals(d1b));
    });

    test('equality — IDs diferentes não são iguais', () {
      expect(d1, isNot(equals(d2)));
    });

    test('hashCode — igual para instâncias iguais', () {
      expect(d1.hashCode, equals(d1b.hashCode));
    });

    test('toString — contém id', () {
      expect(d1.toString(), contains('d-001'));
    });
  });
}
