import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/mudanca_status.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';

void main() {
  const cat = Categoria(
    id: 1,
    codigo: 'BURACO',
    nome: 'Buraco na Via',
    raioMatchingMetros: 50,
  );
  const pos = Coordenada(latitude: -30.0268, longitude: -51.2301);
  final criado = DateTime.utc(2026, 11, 1);

  DemandaProxima make({
    String id = 'd-001',
    StatusDemanda status = StatusDemanda.aberta,
    DateTime? criadoEm,
    String? protocolo,
    List<MudancaStatus>? historico,
  }) => DemandaProxima(
    id: id,
    categoria: cat,
    tituloExibicao: 'Buraco na Rua dos Andradas',
    enderecoFormatado: 'R. dos Andradas, 1200',
    relatos: 7,
    distanciaMetros: 180,
    status: status,
    posicaoMapa: pos,
    criadoEm: criadoEm ?? criado,
    numeroProtocolo: protocolo,
    historico:
        historico ??
        [MudancaStatus(statusNovo: StatusDemanda.aberta, alteradoEm: criado)],
  );

  group('DemandaProxima', () {
    test('equality — mesmos valores são iguais', () {
      expect(make(), equals(make()));
    });

    test('equality — IDs diferentes não são iguais', () {
      expect(make(), isNot(equals(make(id: 'd-002'))));
    });

    test('equality — criadoEm, protocolo e histórico contam', () {
      expect(make(), isNot(equals(make(criadoEm: DateTime.utc(2026, 11, 2)))));
      expect(make(), isNot(equals(make(protocolo: 'P-1'))));
      expect(make(), isNot(equals(make(historico: const []))));
    });

    test('hashCode — igual para instâncias iguais', () {
      expect(make().hashCode, equals(make().hashCode));
    });

    test('numeroProtocolo é nulo por padrão', () {
      expect(make().numeroProtocolo, isNull);
    });

    test('toString — contém id', () {
      expect(make().toString(), contains('d-001'));
    });
  });

  group('MudancaStatus', () {
    test('equality e statusAnterior nulo na criação', () {
      final a = MudancaStatus(
        statusNovo: StatusDemanda.aberta,
        alteradoEm: criado,
      );
      final b = MudancaStatus(
        statusNovo: StatusDemanda.aberta,
        alteradoEm: criado,
      );
      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);
      expect(a.statusAnterior, isNull);
      expect(
        a,
        isNot(
          equals(
            MudancaStatus(
              statusAnterior: StatusDemanda.aberta,
              statusNovo: StatusDemanda.aberta,
              alteradoEm: criado,
            ),
          ),
        ),
      );
    });
  });
}
