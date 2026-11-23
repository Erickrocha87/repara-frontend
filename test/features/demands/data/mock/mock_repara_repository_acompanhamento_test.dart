import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/data/mock/mock_scenario.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';
import 'package:repara/features/demands/domain/entities/status_ocorrencia.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';
import 'package:repara/features/tracking/domain/acompanhamento_demanda.dart';
import 'package:repara/features/tracking/domain/etapas_acompanhamento.dart';
import 'package:repara/features/tracking/domain/linha_do_tempo.dart';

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
    int tamanhoPagina = 20,
  }) => MockReparaRepository(
    scenario: scenario,
    defaultDelay: Duration.zero,
    slowDelay: slowDelay,
    agora: () => agora,
    primeiroNumero: primeiroNumero,
    tamanhoPagina: tamanhoPagina,
  );

  // Chave nova a cada chamada (envios distintos).
  var proximaChave = 0;
  Future<ResultadoEnvio> registrar(
    MockReparaRepository r,
    NovaOcorrenciaDraft d, {
    String? demandaExistenteId,
  }) => r.registrarOcorrencia(
    d,
    chaveIdempotencia: 'chave-${proximaChave++}',
    demandaExistenteId: demandaExistenteId,
  );

  setUp(() => agora = inicio);

  group('acompanhamento de código conhecido', () {
    test('ocorrência nova: NOVA_DEMANDA, demanda aberta, minha', () async {
      final r = repo(MockScenario.success);
      final envio = await registrar(r, draft());

      final a = await r.acompanhamento(envio.codigoRastreio);

      expect(a.codigo, envio.codigoRastreio);
      expect(a.demandaId, envio.demandaId);
      expect(a.categoria, buraco);
      expect(a.statusOcorrencia, StatusOcorrencia.novaDemanda);
      expect(a.statusDemanda, StatusDemanda.aberta);
      expect(a.etapa, TipoEtapa.demandaAberta);
      expect(a.criadoEm, inicio);
      expect(a.minha, isTrue);
      expect(a.numeroProtocolo, isNull);
    });

    test(
      'somado a existente: ASSOCIADA e etapa Somado a uma demanda',
      () async {
        final r = repo(MockScenario.success);
        final semelhantes = await r.demandasSemelhantes(draft());
        final alvo = semelhantes.first;
        final envio = await registrar(r, draft(), demandaExistenteId: alvo.id);

        final a = await r.acompanhamento(envio.codigoRastreio);

        expect(a.demandaId, alvo.id);
        expect(a.statusOcorrencia, StatusOcorrencia.associada);
        expect(a.etapa, TipoEtapa.somadoADemanda);
        expect(a.statusDemanda, StatusDemanda.aberta);
      },
    );

    test('é determinístico: duas consultas dão o mesmo resultado', () async {
      final r = repo(MockScenario.success);
      final envio = await registrar(r, draft());

      final a = await r.acompanhamento(envio.codigoRastreio);
      final b = await r.acompanhamento(envio.codigoRastreio);

      expect(b.etapa, a.etapa);
      expect(b.statusDemanda, a.statusDemanda);
      expect(b.passos.length, a.passos.length);
    });

    test('scenario empty também acompanha', () async {
      final r = repo(MockScenario.empty);
      final envio = await registrar(r, draft());
      final a = await r.acompanhamento(envio.codigoRastreio);
      expect(a.codigo, envio.codigoRastreio);
    });
  });

  group('status pelos dias em aberto (relógio injetado)', () {
    Future<AcompanhamentoDemanda> comDias(int dias) async {
      agora = inicio;
      final r = repo(MockScenario.success);
      final envio = await registrar(r, draft());
      agora = inicio.add(Duration(days: dias, hours: 3));
      return r.acompanhamento(envio.codigoRastreio);
    }

    test('menos de 7 dias é ABERTA', () async {
      final a = await comDias(6);
      expect(a.statusDemanda, StatusDemanda.aberta);
      expect(a.etapa, TipoEtapa.demandaAberta);
    });

    test('7 dias é EM_ANDAMENTO, com o evento na linha do tempo', () async {
      final a = await comDias(7);
      expect(a.statusDemanda, StatusDemanda.emAndamento);
      expect(a.etapa, TipoEtapa.emAndamento);
      expect(
        a.linhaDoTempo.map((e) => e.tipo),
        contains(TipoEventoLinhaDoTempo.emAndamento),
      );
    });

    test('30 dias é RESOLVIDA e todas as etapas estão alcançadas', () async {
      final a = await comDias(30);
      expect(a.statusDemanda, StatusDemanda.resolvida);
      expect(a.passos.every((p) => p.alcancada), isTrue);
      expect(a.passos.last.tipo, TipoEtapa.resolvida);
      expect(a.passos.last.data, isNotNull);
    });

    test('nunca expõe fila, órgão ou "Encaminhada" nas etapas', () async {
      final a = await comDias(8);
      expect(a.passos.map((p) => p.tipo.name), isNot(contains('encaminhada')));
      expect(a.toString(), isNot(contains('fila')));
    });

    test('a linha do tempo exposta é imutável', () async {
      final a = await comDias(0);
      expect(
        () => a.linhaDoTempo.add(a.linhaDoTempo.first),
        throwsUnsupportedError,
      );
    });
  });

  group('falhas do acompanhamento', () {
    test(
      'código desconhecido vira a falha curada, sem vazar o código',
      () async {
        final r = repo(MockScenario.success);
        await registrar(r, draft());

        await expectLater(
          r.acompanhamento('7K2MQ9XT'),
          throwsA(
            isA<ReparaFailure>().having(
              (f) => f.message,
              'message',
              allOf(contains('protocolo'), isNot(contains('7K2MQ9XT'))),
            ),
          ),
        );
      },
    );

    test('cenário error falha mesmo com código conhecido', () async {
      final r = repo(MockScenario.error);
      await expectLater(
        r.acompanhamento('00000001'),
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
      unawaited(registrar(r, draft()).then((e) => envio = e.codigoRastreio));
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
        final envio = await registrar(r, draft());
        final a = await r.acompanhamento(envio.codigoRastreio);

        final texto = a.toString();
        expect(texto, isNot(contains(envio.codigoRastreio)));
        expect(texto, contains('RPR-…'));
        expect(texto, isNot(contains('-23.55')));
        expect(texto, isNot(contains('secreto')));
      },
    );
  });

  group('minhasOcorrencias (mesmo contrato do GET /me/ocorrencias)', () {
    test('sem registros devolve página vazia e sem cursor', () async {
      final pagina = await repo(MockScenario.success).minhasOcorrencias();
      expect(pagina.itens, isEmpty);
      expect(pagina.proximoCursor, isNull);
    });

    test('lista do mais recente para o mais antigo, com status', () async {
      final r = repo(MockScenario.success);
      final primeiro = await registrar(r, draft());
      final segundo = await registrar(r, draft());

      final pagina = await r.minhasOcorrencias();

      expect(pagina.itens.map((i) => i.codigo), [
        segundo.codigoRastreio,
        primeiro.codigoRastreio,
      ]);
      expect(pagina.itens.first.statusOcorrencia, StatusOcorrencia.novaDemanda);
      expect(pagina.itens.first.statusDemanda, StatusDemanda.aberta);
      expect(pagina.itens.first.categoria, buraco);
      expect(pagina.itens.first.criadoEm, inicio);
      expect(pagina.proximoCursor, isNull);
    });

    test('pagina com cursor opaco até o fim, sem repetir nem perder', () async {
      final r = repo(MockScenario.success, tamanhoPagina: 2);
      final codigos = <String>[];
      for (var i = 0; i < 5; i++) {
        codigos.add((await registrar(r, draft())).codigoRastreio);
      }

      final vistos = <String>[];
      String? cursor;
      var paginas = 0;
      do {
        final pagina = await r.minhasOcorrencias(cursor: cursor);
        vistos.addAll(pagina.itens.map((i) => i.codigo));
        cursor = pagina.proximoCursor;
        paginas++;
      } while (cursor != null);

      expect(paginas, 3);
      expect(vistos, codigos.reversed.toList());
    });

    test('cursor inválido é requisição inválida', () async {
      final r = repo(MockScenario.success);
      await registrar(r, draft());
      for (final ruim in ['abc', 'mock-x', 'mock--1']) {
        await expectLater(
          r.minhasOcorrencias(cursor: ruim),
          throwsA(
            isA<ReparaFailure>().having(
              (f) => f.ehRequisicaoInvalida,
              'ehRequisicaoInvalida',
              isTrue,
            ),
          ),
          reason: ruim,
        );
      }
    });

    test('cenário error falha com ReparaFailure', () async {
      await expectLater(
        repo(MockScenario.error).minhasOcorrencias(),
        throwsA(isA<ReparaFailure>()),
      );
    });

    test('toString do resumo mascara o código', () async {
      final r = repo(MockScenario.success);
      final envio = await registrar(r, draft());
      final item = (await r.minhasOcorrencias()).itens.single;
      expect(item.toString(), isNot(contains(envio.codigoRastreio)));
    });
  });
}
