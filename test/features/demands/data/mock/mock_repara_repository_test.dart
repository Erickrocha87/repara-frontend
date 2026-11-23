import 'package:flutter_test/flutter_test.dart';
import 'package:repara/core/formatting/codigo_protocolo.dart';
import 'package:repara/features/demands/data/mock/demo_layout.dart';
import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/data/mock/mock_scenario.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';

void main() {
  const centro = Coordenada(latitude: -30.0277, longitude: -51.2287);

  final agora = DateTime(2026, 11, 18, 10);

  MockReparaRepository makeRepo(MockScenario scenario) => MockReparaRepository(
    scenario: scenario,
    defaultDelay: Duration.zero,
    agora: () => agora,
  );

  group('MockReparaRepository — demandasProximas', () {
    test('success → 12 demandas de demonstração ao redor do centro', () async {
      final demands = await makeRepo(MockScenario.success)
          .demandasProximas(centro: centro);
      expect(demands, hasLength(12));
      expect(
        demands,
        equals(demandasDemonstracaoAoRedor(centro, 2000, agora: agora)),
      );
    });

    test('success → datas relativas ao relógio injetado', () async {
      final demands = await makeRepo(MockScenario.success)
          .demandasProximas(centro: centro);
      final d001 = demands.firstWhere((d) => d.id == 'd-001');
      expect(d001.criadoEm, agora.subtract(const Duration(days: 14)));
      expect(d001.criadoEm.isAfter(agora), isFalse);
    });

    test('success → mistura de status com ao menos uma encerrada', () async {
      final demands = await makeRepo(MockScenario.success)
          .demandasProximas(centro: centro);
      final status = demands.map((d) => d.status).toSet();
      expect(status, contains(StatusDemanda.aberta));
      expect(status, contains(StatusDemanda.emAndamento));
      expect(
        status.any(
          (s) => s == StatusDemanda.resolvida || s == StatusDemanda.rejeitada,
        ),
        isTrue,
      );
      expect(demands.map((d) => d.categoria.codigo).toSet(), {
        'BURACO',
        'ESGOTO',
        'POSTE_CAIDO',
        'DEJETO',
      });
    });

    test('success → segue o centro pedido e o raio', () async {
      const outro = Coordenada(latitude: -23.55, longitude: -46.63);
      final repo = makeRepo(MockScenario.success);
      final a = await repo.demandasProximas(centro: centro);
      final b = await repo.demandasProximas(centro: outro, raioMetros: 300);
      expect(b, isNotEmpty);
      expect(b.length, lessThan(a.length));
      expect(b.every((d) => d.distanciaMetros <= 300), isTrue);
      expect(b, equals(demandasDemonstracaoAoRedor(outro, 300, agora: agora)));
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

    test('success → código canônico Crockford de 8 caracteres', () async {
      final resultado = await makeRepo(MockScenario.success)
          .registrarOcorrencia(draft, chaveIdempotencia: 'k1');
      expect(resultado.codigoRastreio, hasLength(8));
      expect(
        normalizarCodigo(resultado.codigoRastreio),
        resultado.codigoRastreio,
      );
    });

    test('success → IDs incrementais a cada chamada', () async {
      final repo = makeRepo(MockScenario.success);
      final r1 = await repo.registrarOcorrencia(draft, chaveIdempotencia: 'a');
      final r2 = await repo.registrarOcorrencia(draft, chaveIdempotencia: 'b');
      expect(r1.codigoRastreio, isNot(r2.codigoRastreio));
    });

    test('error → lança ReparaFailure', () async {
      await expectLater(
        makeRepo(MockScenario.error)
            .registrarOcorrencia(draft, chaveIdempotencia: 'k1'),
        throwsA(isA<ReparaFailure>()),
      );
    });
  });
}
