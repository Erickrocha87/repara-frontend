import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/data/mock/mock_scenario.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';

void main() {
  const centro = Coordenada(latitude: -30.0277, longitude: -51.2287);

  MockReparaRepository makeRepo(MockScenario scenario) =>
      MockReparaRepository(scenario: scenario, defaultDelay: Duration.zero);

  group('MockReparaRepository — demandasProximas', () {
    test('success → 12 demandas das fixtures', () async {
      final demands = await makeRepo(MockScenario.success)
          .demandasProximas(centro: centro);
      expect(demands, hasLength(12));
      expect(demands, equals(kFixturesDemandas));
    });

    test('empty → lista vazia', () async {
      final demands = await makeRepo(MockScenario.empty)
          .demandasProximas(centro: centro);
      expect(demands, isEmpty);
    });

    test('error → lança ReparaFailure (não Exception genérica)', () async {
      await expectLater(
        makeRepo(MockScenario.error).demandasProximas(centro: centro),
        throwsA(isA<ReparaFailure>()),
      );
    });

    test(
      'slow → retorna 12 demandas',
      timeout: const Timeout(Duration(seconds: 10)),
      () async {
        final repo = MockReparaRepository(scenario: MockScenario.slow);
        final demands = await repo.demandasProximas(centro: centro);
        expect(demands, hasLength(12));
      },
    );
  });

  group('MockReparaRepository — categorias', () {
    test('success → 4 categorias das fixtures', () async {
      final cats = await makeRepo(MockScenario.success).categorias();
      expect(cats, hasLength(4));
      expect(cats, equals(kFixturesCategorias));
    });

    test('empty → lista vazia', () async {
      final cats = await makeRepo(MockScenario.empty).categorias();
      expect(cats, isEmpty);
    });

    test('error → lança ReparaFailure', () async {
      await expectLater(
        makeRepo(MockScenario.error).categorias(),
        throwsA(isA<ReparaFailure>()),
      );
    });
  });

  group('MockReparaRepository — registrarOcorrencia', () {
    // O envio agora exige categoria e localização (guardadas no registro).
    final draft = NovaOcorrenciaDraft(
      categoria: kFixturesCategorias.first,
      localizacao: centro,
      descricao: 'Buraco enorme na pista',
      criadoEm: DateTime(2025, 1, 15),
    );

    test('success → código no formato REP-DEMO-NNNNNN', () async {
      final resultado = await makeRepo(MockScenario.success)
          .registrarOcorrencia(draft);
      expect(resultado.codigoRastreio, startsWith('REP-DEMO-'));
      // 'REP-DEMO-' (9) + '000001' (6) = 15 chars
      expect(resultado.codigoRastreio, hasLength(15));
    });

    test('success → IDs incrementais a cada chamada', () async {
      final repo = makeRepo(MockScenario.success);
      final r1 = await repo.registrarOcorrencia(draft);
      final r2 = await repo.registrarOcorrencia(draft);
      expect(r1.codigoRastreio, isNot(r2.codigoRastreio));
    });

    test('error → lança ReparaFailure', () async {
      await expectLater(
        makeRepo(MockScenario.error).registrarOcorrencia(draft),
        throwsA(isA<ReparaFailure>()),
      );
    });
  });
}
