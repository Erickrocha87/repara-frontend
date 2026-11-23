import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/data/mock/mock_scenario.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';

void main() {
  final agora = DateTime.utc(2026, 11, 22, 12);

  MockReparaRepository repo([MockScenario scenario = MockScenario.success]) =>
      MockReparaRepository(
        scenario: scenario,
        defaultDelay: Duration.zero,
        slowDelay: Duration.zero,
        agora: () => agora,
      );

  group('demandaDetalhe', () {
    test('devolve histórico, protocolo e status da demanda do mapa', () async {
      final fixture = kFixturesDemandas.firstWhere(
        (d) => d.numeroProtocolo != null,
      );
      final detalhe = await repo().demandaDetalhe(fixture.id);

      expect(detalhe.id, fixture.id);
      expect(detalhe.categoria, fixture.categoria);
      expect(detalhe.status, fixture.status);
      expect(detalhe.numeroProtocolo, fixture.numeroProtocolo);
      expect(detalhe.historico, isNotEmpty);
      expect(detalhe.historico.last.statusNovo, fixture.status);
      // Datas reancoradas no relógio do mock.
      expect(detalhe.criadoEm.isAfter(agora), isFalse);
    });

    test('posição arredondada na grade e fora do toString', () async {
      final detalhe = await repo().demandaDetalhe(kFixturesDemandas.first.id);

      for (final v in [detalhe.posicao.latitude, detalhe.posicao.longitude]) {
        expect((v * 2000 - (v * 2000).round()).abs(), lessThan(1e-6));
      }
      final texto = detalhe.toString();
      expect(texto, isNot(contains('${detalhe.posicao.latitude}')));
      expect(texto, isNot(contains('${detalhe.posicao.longitude}')));
    });

    test('id desconhecido: naoEncontrado', () async {
      await expectLater(
        repo().demandaDetalhe('nao-existe'),
        throwsA(
          isA<ReparaFailure>().having(
            (f) => f.ehNaoEncontrado,
            'ehNaoEncontrado',
            isTrue,
          ),
        ),
      );
    });

    test('cenário empty: naoEncontrado', () async {
      await expectLater(
        repo(MockScenario.empty).demandaDetalhe(kFixturesDemandas.first.id),
        throwsA(
          isA<ReparaFailure>().having(
            (f) => f.ehNaoEncontrado,
            'ehNaoEncontrado',
            isTrue,
          ),
        ),
      );
    });

    test('cenário error: falha que não é naoEncontrado', () async {
      await expectLater(
        repo(MockScenario.error).demandaDetalhe(kFixturesDemandas.first.id),
        throwsA(
          isA<ReparaFailure>().having(
            (f) => f.ehNaoEncontrado,
            'ehNaoEncontrado',
            isFalse,
          ),
        ),
      );
    });

    test('o status do detalhe é um StatusDemanda conhecido', () async {
      final detalhe = await repo().demandaDetalhe(kFixturesDemandas.first.id);
      expect(StatusDemanda.values, contains(detalhe.status));
    });
  });
}
