import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/data/mock/mock_scenario.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/tracking/domain/acompanhamento_demanda.dart';

void main() {
  const local = Coordenada(latitude: -23.5505, longitude: -46.6333);
  final buraco = kFixturesCategorias.first;
  final inicio = DateTime(2026, 11, 17, 10);
  late DateTime agora;

  NovaOcorrenciaDraft draft() => NovaOcorrenciaDraft(
    categoria: buraco,
    localizacao: local,
    descricao: 'texto livre secreto',
    criadoEm: inicio,
  );

  MockReparaRepository repo(
    MockScenario scenario, {
    Duration slowDelay = Duration.zero,
    int primeiroNumero = 1,
  }) => MockReparaRepository(
    scenario: scenario,
    defaultDelay: Duration.zero,
    slowDelay: slowDelay,
    agora: () => agora,
    primeiroNumero: primeiroNumero,
  );

  setUp(() => agora = inicio);

  group('código conhecido', () {
    test('ocorrência nova: aberta, 1 relato, 0 dias', () async {
      final r = repo(MockScenario.success);
      final envio = await r.registrarOcorrencia(draft());

      final a = await r.acompanhamento(envio.codigoRastreio);

      expect(a.codigo, envio.codigoRastreio);
      expect(a.demandaId, envio.demandaId);
      expect(a.categoria, buraco);
      expect(a.status, StatusDemanda.aberta);
      expect(a.etapaAtual, EtapaAcompanhamento.aberta);
      expect(a.relatos, 1);
      expect(a.diasEmAberto, 0);
      expect(a.criadaEm, inicio);
    });

    test('somado a existente: mostra a demanda existente (A-3)', () async {
      final r = repo(MockScenario.success);
      final semelhantes = await r.demandasSemelhantes(draft());
      final alvo = semelhantes.first; // demo-sim-001: 3 relatos, 2 dias
      final envio = await r.registrarOcorrencia(
        draft(),
        demandaExistenteId: alvo.id,
      );

      final a = await r.acompanhamento(envio.codigoRastreio);

      expect(a.demandaId, alvo.id);
      expect(a.relatos, alvo.relatos + 1);
      expect(a.diasEmAberto, alvo.criadaHaDias);
      expect(a.criadaEm, inicio.subtract(Duration(days: alvo.criadaHaDias)));
      expect(a.etapaAtual, EtapaAcompanhamento.confirmada);
      expect(a.status, StatusDemanda.aberta);
    });

    test(
      'demanda de fixture (14 dias) está encaminhada = emAndamento',
      () async {
        final r = repo(MockScenario.success);
        final d001 = kFixturesDemandas.first;
        final semelhantes = await r.demandasSemelhantes(
          NovaOcorrenciaDraft(
            categoria: d001.categoria,
            localizacao: d001.posicaoMapa,
            descricao: 'texto livre',
            criadoEm: inicio,
          ),
        );
        final fixture = semelhantes.firstWhere((s) => s.id == d001.id);
        final envio = await r.registrarOcorrencia(
          NovaOcorrenciaDraft(
            categoria: d001.categoria,
            localizacao: d001.posicaoMapa,
            descricao: 'texto livre',
            criadoEm: inicio,
          ),
          demandaExistenteId: fixture.id,
        );

        final a = await r.acompanhamento(envio.codigoRastreio);

        expect(a.diasEmAberto, 14);
        expect(a.etapaAtual, EtapaAcompanhamento.encaminhada);
        expect(a.status, StatusDemanda.emAndamento);
      },
    );

    test('é determinístico: duas consultas dão o mesmo resultado', () async {
      final r = repo(MockScenario.success);
      final envio = await r.registrarOcorrencia(draft());

      final a = await r.acompanhamento(envio.codigoRastreio);
      final b = await r.acompanhamento(envio.codigoRastreio);

      expect(b.posicaoNaFila, a.posicaoNaFila);
      expect(b.etapaAtual, a.etapaAtual);
      expect(b.diasEmAberto, a.diasEmAberto);
    });

    test('posicaoNaFila deriva do número do código, de 1 a 9', () async {
      final r = repo(MockScenario.success);
      final posicoes = <int>[];
      for (var i = 0; i < 10; i++) {
        final envio = await r.registrarOcorrencia(draft());
        posicoes.add(
          (await r.acompanhamento(envio.codigoRastreio)).posicaoNaFila,
        );
      }
      // Números 1..10 -> (n % 9) + 1.
      expect(posicoes, [2, 3, 4, 5, 6, 7, 8, 9, 1, 2]);
    });

    test(
      'scenario empty também acompanha (só a lista de próximas some)',
      () async {
        final r = repo(MockScenario.empty);
        final envio = await r.registrarOcorrencia(draft());
        final a = await r.acompanhamento(envio.codigoRastreio);
        expect(a.codigo, envio.codigoRastreio);
      },
    );
  });

  group('dias em aberto e etapas (relógio injetado)', () {
    Future<AcompanhamentoDemanda> comDias(int dias) async {
      agora = inicio;
      final r = repo(MockScenario.success);
      final envio = await r.registrarOcorrencia(draft());
      agora = inicio.add(Duration(days: dias, hours: 3));
      return r.acompanhamento(envio.codigoRastreio);
    }

    test('0 dia é aberta; só a primeira etapa foi alcançada', () async {
      final a = await comDias(0);
      expect(a.diasEmAberto, 0);
      expect(a.etapaAtual, EtapaAcompanhamento.aberta);
      expect(a.timeline.map((p) => p.alcancada), [true, false, false, false]);
    });

    test('1 dia é confirmada', () async {
      final a = await comDias(1);
      expect(a.diasEmAberto, 1);
      expect(a.etapaAtual, EtapaAcompanhamento.confirmada);
      expect(a.status, StatusDemanda.aberta);
    });

    test('6 dias ainda é confirmada; 7 é encaminhada', () async {
      expect((await comDias(6)).etapaAtual, EtapaAcompanhamento.confirmada);
      final a = await comDias(7);
      expect(a.etapaAtual, EtapaAcompanhamento.encaminhada);
      expect(a.status, StatusDemanda.emAndamento);
    });

    test('29 dias é encaminhada; 30 é resolvida', () async {
      expect((await comDias(29)).etapaAtual, EtapaAcompanhamento.encaminhada);
      final a = await comDias(30);
      expect(a.etapaAtual, EtapaAcompanhamento.resolvida);
      expect(a.status, StatusDemanda.resolvida);
    });

    test('a timeline tem as 4 etapas em ordem, com datas e órgão só nas '
        'alcançadas', () async {
      final a = await comDias(8); // encaminhada
      expect(a.timeline.map((p) => p.etapa), EtapaAcompanhamento.values);
      expect(a.timeline.map((p) => p.alcancada), [true, true, true, false]);

      expect(a.timeline[0].data, a.criadaEm);
      expect(a.timeline[0].orgao, isNull);
      expect(a.timeline[1].data, a.criadaEm.add(const Duration(days: 1)));
      expect(a.timeline[1].orgao, isNotNull);
      expect(a.timeline[2].data, a.criadaEm.add(const Duration(days: 7)));
      expect(a.timeline[2].orgao, isNotNull);
      expect(a.timeline[3].data, isNull);
      expect(a.timeline[3].orgao, isNull);
    });

    test('a timeline é imutável', () async {
      final a = await comDias(0);
      expect(() => a.timeline.add(a.timeline.first), throwsUnsupportedError);
    });
  });

  group('falhas', () {
    test('código desconhecido vira ReparaFailure sem vazar o código', () async {
      final r = repo(MockScenario.success);
      await r.registrarOcorrencia(draft());

      await expectLater(
        r.acompanhamento('REP-DEMO-999999'),
        throwsA(
          isA<ReparaFailure>().having(
            (f) => f.message,
            'message',
            allOf(contains('protocolo'), isNot(contains('999999'))),
          ),
        ),
      );
    });

    test('cenário error falha mesmo com código conhecido', () async {
      final r = repo(MockScenario.error);
      await expectLater(
        r.acompanhamento('REP-DEMO-000001'),
        throwsA(
          isA<ReparaFailure>().having(
            (f) => f.message,
            'message',
            contains('acompanhamento'),
          ),
        ),
      );
    });

    testWidgets('slow só responde depois do atraso injetado', (tester) async {
      final r = repo(MockScenario.slow, slowDelay: const Duration(seconds: 2));
      String? envio;
      unawaited(
        r.registrarOcorrencia(draft()).then((e) => envio = e.codigoRastreio),
      );
      await tester.pump(const Duration(seconds: 2));
      expect(envio, isNotNull);

      AcompanhamentoDemanda? resultado;
      unawaited(r.acompanhamento(envio!).then((a) => resultado = a));
      await tester.pump(const Duration(seconds: 1));
      expect(resultado, isNull);

      await tester.pump(const Duration(seconds: 1));
      expect(resultado, isNotNull);
    });
  });

  group('privacidade', () {
    test(
      'toString mascara o código e não traz coordenadas nem texto',
      () async {
        final r = repo(MockScenario.success);
        final envio = await r.registrarOcorrencia(draft());
        final a = await r.acompanhamento(envio.codigoRastreio);

        final texto = a.toString();
        expect(texto, isNot(contains(envio.codigoRastreio)));
        expect(texto, contains('REP-…'));
        expect(texto, isNot(contains('-23.55')));
        expect(texto, isNot(contains('secreto')));
      },
    );

    test('o read model não expõe coordenadas', () {
      // Garantia estrutural: nenhum campo de AcompanhamentoDemanda é Coordenada.
      final a = AcompanhamentoDemanda(
        codigo: 'REP-DEMO-000001',
        demandaId: 'x',
        categoria: buraco,
        status: StatusDemanda.aberta,
        relatos: 1,
        criadaEm: inicio,
        diasEmAberto: 0,
        posicaoNaFila: 1,
        etapaAtual: EtapaAcompanhamento.aberta,
        timeline: const [],
      );
      expect(a.toString(), isNot(contains('latitude')));
    });
  });

  group('calcularDiasEmAberto', () {
    test('conta dias inteiros com o relógio injetado', () {
      expect(
        AcompanhamentoDemanda.calcularDiasEmAberto(
          criadaEm: DateTime(2026, 11, 1, 12),
          agora: DateTime(2026, 11, 4, 11),
        ),
        2,
      );
      expect(
        AcompanhamentoDemanda.calcularDiasEmAberto(
          criadaEm: DateTime(2026, 11, 1, 12),
          agora: DateTime(2026, 11, 4, 12),
        ),
        3,
      );
    });

    test('nunca é negativo', () {
      expect(
        AcompanhamentoDemanda.calcularDiasEmAberto(
          criadaEm: DateTime(2026, 11, 5),
          agora: DateTime(2026, 11, 1),
        ),
        0,
      );
    });
  });
}
