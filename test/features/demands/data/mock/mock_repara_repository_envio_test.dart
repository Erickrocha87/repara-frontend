import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/data/mock/mock_scenario.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_semelhante.dart';
import 'package:repara/features/demands/domain/entities/status_ocorrencia.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/map/domain/map_projection.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';

void main() {
  // Longe de Porto Alegre: prova que o mock é relativo ao local do rascunho.
  const local = Coordenada(latitude: -23.5505, longitude: -46.6333);
  final buraco = kFixturesCategorias.first; // raio 50 m
  final poste = kFixturesCategorias[2]; // raio 30 m
  final agora = DateTime(2026, 11, 17, 10);

  NovaOcorrenciaDraft draft({Categoria? categoria, Coordenada? onde = local}) =>
      NovaOcorrenciaDraft(
        categoria: categoria ?? buraco,
        localizacao: onde,
        descricao: 'texto livre secreto',
        criadoEm: agora,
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

  group('demandasSemelhantes', () {
    test('success gera 2 relativas ao rascunho, por distância', () async {
      final lista = await repo(MockScenario.success)
          .demandasSemelhantes(draft());

      expect(lista, hasLength(2));
      expect(lista[0].distanciaMetros, closeTo(12, 0.1));
      expect(lista[1].distanciaMetros, closeTo(38, 0.1));
      expect(lista[0].criadaHaDias, 2);
      expect(lista[1].criadaHaDias, 6);
      expect(lista[0].semelhanca, Semelhanca.alta);
      expect(lista[1].semelhanca, Semelhanca.media);
      expect(lista[0].maisProximo, isTrue);
      expect(lista[1].maisProximo, isFalse);
      expect(lista.every((s) => s.relatos >= 1), isTrue);
    });

    test(
      'respeita o raio da categoria (poste de 30 m: só a de 12 m)',
      () async {
        final lista = await repo(MockScenario.success)
            .demandasSemelhantes(draft(categoria: poste));
        expect(lista, hasLength(1));
        expect(lista.single.distanciaMetros, closeTo(12, 0.1));
      },
    );

    test('mesma categoria e só ativas: fixtures filtradas', () async {
      // d-013 é esgoto RESOLVIDO; d-004 é esgoto ativo. Rascunho sobre d-013.
      final esgoto = kFixturesCategorias[1];
      final sobreResolvida = kFixtureDemandaForaDoRaio.posicaoMapa;
      final lista = await repo(MockScenario.success)
          .demandasSemelhantes(draft(categoria: esgoto, onde: sobreResolvida));
      expect(lista.map((s) => s.id), isNot(contains('d-013')));
      expect(lista.map((s) => s.id), everyElement(startsWith('demo-sim-')));

      // Sobre d-004 (esgoto ativo, raio 100): a fixture entra, na frente.
      final d004 = kFixturesDemandas.firstWhere((d) => d.id == 'd-004');
      final comFixture = await repo(
        MockScenario.success,
      ).demandasSemelhantes(draft(categoria: esgoto, onde: d004.posicaoMapa));
      expect(comFixture.first.id, 'd-004');
      expect(comFixture.first.semelhanca, Semelhanca.alta);
      final distancias = comFixture.map((s) => s.distanciaMetros).toList();
      expect(distancias, orderedEquals([...distancias]..sort()));
    });

    test('fixture de outra categoria não entra', () async {
      final d001 = kFixturesDemandas.first; // buraco
      final lista = await repo(MockScenario.success)
          .demandasSemelhantes(draft(categoria: poste, onde: d001.posicaoMapa));
      expect(lista.map((s) => s.id), isNot(contains('d-001')));
    });

    test('empty devolve lista vazia', () async {
      expect(
        await repo(MockScenario.empty).demandasSemelhantes(draft()),
        isEmpty,
      );
    });

    test('error lança ReparaFailure.dadosIndisponiveis em pt-BR', () async {
      await expectLater(
        repo(MockScenario.error).demandasSemelhantes(draft()),
        throwsA(
          isA<ReparaFailure>().having(
            (f) => f.message,
            'message',
            contains('demandas parecidas'),
          ),
        ),
      );
    });

    testWidgets('slow só responde depois do atraso injetado', (tester) async {
      final r = repo(MockScenario.slow, slowDelay: const Duration(seconds: 2));
      List<DemandaSemelhante>? lista;
      unawaited(r.demandasSemelhantes(draft()).then((l) => lista = l));

      await tester.pump(const Duration(seconds: 1));
      expect(lista, isNull);

      await tester.pump(const Duration(seconds: 1));
      expect(lista, hasLength(2));
    });

    test('rascunho sem categoria ou local falha em vez de adivinhar', () async {
      await expectLater(
        repo(MockScenario.success).demandasSemelhantes(draft(onde: null)),
        throwsA(isA<ReparaFailure>()),
      );
    });
  });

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

  group('registrarOcorrencia', () {
    test('código Crockford de 8 caracteres determinístico e único', () async {
      final r = repo(MockScenario.success, primeiroNumero: 42);
      final a = await registrar(r, draft());
      final b = await registrar(r, draft());
      expect(a.codigoRastreio, '0000001A');
      expect(b.codigoRastreio, '0000001B');
      expect(a.registradoEm, agora);
    });

    test('mesma chave de idempotência devolve o mesmo resultado, sem '
        'registrar de novo (replay)', () async {
      final r = repo(MockScenario.success);
      final a = await r.registrarOcorrencia(draft(), chaveIdempotencia: 'k');
      final b = await r.registrarOcorrencia(draft(), chaveIdempotencia: 'k');
      expect(b, a);
      expect(r.registros, hasLength(1));

      final c = await r.registrarOcorrencia(draft(), chaveIdempotencia: 'k2');
      expect(c.codigoRastreio, isNot(a.codigoRastreio));
      expect(r.registros, hasLength(2));
    });

    test('falha não guarda a chave: a nova tentativa registra', () async {
      final r = repo(MockScenario.error);
      await expectLater(
        r.registrarOcorrencia(draft(), chaveIdempotencia: 'k'),
        throwsA(isA<ReparaFailure>()),
      );
      expect(r.registros, isEmpty);
    });

    test('nova demanda: status NOVA_DEMANDA, relatosTotais 1', () async {
      final res = await registrar(repo(MockScenario.success), draft());
      expect(res.statusOcorrencia, StatusOcorrencia.novaDemanda);
      expect(res.somadoAExistente, isFalse);
      expect(res.relatosTotais, 1);
      expect(res.demandaId, startsWith('demo-dem-'));
    });

    test('somar: demanda existente, relatos + 1, e acumula', () async {
      final r = repo(MockScenario.success);
      final semelhantes = await r.demandasSemelhantes(draft());
      final alvo = semelhantes.first;

      final um = await registrar(r, draft(), demandaExistenteId: alvo.id);
      expect(um.somadoAExistente, isTrue);
      expect(um.statusOcorrencia, StatusOcorrencia.associada);
      expect(um.demandaId, alvo.id);
      expect(um.relatosTotais, alvo.relatos + 1);

      final dois = await registrar(r, draft(), demandaExistenteId: alvo.id);
      expect(dois.relatosTotais, alvo.relatos + 2);
      expect(dois.codigoRastreio, isNot(um.codigoRastreio));

      final denovo = await r.demandasSemelhantes(draft());
      expect(denovo.first.relatos, alvo.relatos + 2);
    });

    test('somar a demanda desconhecida falha e não registra', () async {
      final r = repo(MockScenario.success);
      await expectLater(
        registrar(r, draft(), demandaExistenteId: 'inexistente'),
        throwsA(isA<ReparaFailure>()),
      );
      expect(r.registros, isEmpty);
    });

    test('error lança ReparaFailure.envioFalhou e não registra', () async {
      final r = repo(MockScenario.error);
      await expectLater(registrar(r, draft()), throwsA(isA<ReparaFailure>()));
      expect(r.registros, isEmpty);
    });

    test('rascunho incompleto falha', () async {
      await expectLater(
        registrar(repo(MockScenario.success), draft(onde: null)),
        throwsA(isA<ReparaFailure>()),
      );
    });

    test('guarda registro em memória com coordenada aproximada', () async {
      final r = repo(MockScenario.success, primeiroNumero: 7);
      const exata = Coordenada(latitude: -23.550512, longitude: -46.633378);
      final res = await registrar(r, draft(onde: exata));

      final registro = r.registroPorCodigo(res.codigoRastreio);
      expect(registro, isNotNull);
      expect(registro!.demandaId, res.demandaId);
      expect(registro.categoria, buraco);
      expect(registro.relatos, 1);
      expect(registro.criadaEm, agora);
      expect(registro.registradoEm, agora);
      expect(registro.somadoAExistente, isFalse);
      expect(registro.coordenadaAproximada.latitude, -23.551);
      expect(registro.coordenadaAproximada.longitude, -46.633);
      expect(r.registros.keys, [res.codigoRastreio]);
      expect(r.registroPorCodigo('7K2MQ9XT'), isNull);
    });

    test('registro somado usa a data da demanda existente', () async {
      final r = repo(MockScenario.success);
      final alvo = (await r.demandasSemelhantes(draft())).first;
      final res = await registrar(r, draft(), demandaExistenteId: alvo.id);
      final registro = r.registroPorCodigo(res.codigoRastreio)!;
      expect(
        registro.criadaEm,
        agora.subtract(Duration(days: alvo.criadaHaDias)),
      );
      // O momento do relato não é a data da demanda.
      expect(registro.registradoEm, agora);
    });

    test('somar só precisa de relatos e idade guardados, sem a posição '
        'da busca', () async {
      // `_conhecidas` guarda só relatos e idade (sem coordenada). A soma ainda
      // usa os relatos e a idade da busca, mesmo com outro local no envio.
      final r = repo(MockScenario.success);
      final alvo = (await r.demandasSemelhantes(draft())).first;
      const outroLocal = Coordenada(latitude: -10, longitude: -50);

      final res = await registrar(
        r,
        draft(onde: outroLocal),
        demandaExistenteId: alvo.id,
      );

      expect(res.relatosTotais, alvo.relatos + 1);
      final registro = r.registroPorCodigo(res.codigoRastreio)!;
      expect(
        registro.criadaEm,
        agora.subtract(Duration(days: alvo.criadaHaDias)),
      );
    });

    test('registros é imutável por fora', () async {
      final r = repo(MockScenario.success);
      await registrar(r, draft());
      expect(() => r.registros.clear(), throwsUnsupportedError);
    });
  });

  group('privacidade', () {
    test('toString não expõe coordenadas nem texto livre', () async {
      final r = repo(MockScenario.success);
      final res = await registrar(r, draft());
      final registro = r.registroPorCodigo(res.codigoRastreio)!;
      final semelhante = (await r.demandasSemelhantes(draft())).first;

      for (final texto in [
        registro.toString(),
        res.toString(),
        semelhante.toString(),
        draft().toString(),
      ]) {
        expect(texto, isNot(contains('-23.55')));
        expect(texto, isNot(contains('-46.63')));
        expect(texto, isNot(contains('secreto')));
      }
    });

    test('toString mascara o código de protocolo', () async {
      final r = repo(MockScenario.success, primeiroNumero: 123);
      final res = await registrar(r, draft());
      final registro = r.registroPorCodigo(res.codigoRastreio)!;

      for (final texto in [registro.toString(), res.toString()]) {
        expect(texto, contains('RPR-…3V'));
        expect(texto, isNot(contains('0000003V')));
      }
    });
  });

  test('distanciaMetros da projeção confere com o gerado', () {
    // Sanidade do cálculo usado pelo mock.
    final ponto = coordinateAtOffset(
      origin: local,
      eastMeters: 0,
      northMeters: 12,
    );
    expect(distanceMeters(local, ponto), closeTo(12, 0.01));
  });
}
