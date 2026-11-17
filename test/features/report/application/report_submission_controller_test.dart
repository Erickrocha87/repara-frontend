import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/demanda_semelhante.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/demands/domain/repositories/repara_repository.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/application/report_submission_controller.dart';
import 'package:repara/features/report/application/report_submission_state.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';
import 'package:repara/features/tracking/application/meus_protocolos_controller.dart';
import 'package:repara/features/tracking/application/tracking_providers.dart';
import 'package:repara/features/tracking/domain/acompanhamento_demanda.dart';

/// Repositório espião: conta chamadas e responde por `Completer`s, sem atrasos
/// reais.
class _SpyRepository implements ReparaRepository {
  final List<Completer<List<DemandaSemelhante>>> semelhantesPedidos = [];
  final List<Completer<ResultadoEnvio>> envioPedidos = [];
  final List<NovaOcorrenciaDraft> draftsEnviados = [];
  final List<String?> idsExistentes = [];

  @override
  Future<List<DemandaSemelhante>> demandasSemelhantes(
    NovaOcorrenciaDraft draft,
  ) {
    final c = Completer<List<DemandaSemelhante>>();
    semelhantesPedidos.add(c);
    return c.future;
  }

  @override
  Future<ResultadoEnvio> registrarOcorrencia(
    NovaOcorrenciaDraft draft, {
    String? demandaExistenteId,
  }) {
    draftsEnviados.add(draft);
    idsExistentes.add(demandaExistenteId);
    final c = Completer<ResultadoEnvio>();
    envioPedidos.add(c);
    return c.future;
  }

  @override
  Future<List<DemandaProxima>> demandasProximas({
    required Coordenada centro,
    double raioMetros = 2000,
  }) => throw UnimplementedError();

  @override
  Future<List<Categoria>> categorias() => throw UnimplementedError();

  @override
  Future<AcompanhamentoDemanda> acompanhamento(String codigo) =>
      throw UnimplementedError();
}

/// Store de protocolos cuja gravação falha, para provar que o erro não é
/// engolido depois de `Enviado`.
class _MeusQueFalha extends MeusProtocolosController {
  @override
  void adicionar(String codigo) => throw StateError('store indisponível');
}

void main() {
  const categoria = Categoria(
    id: 1,
    codigo: 'BURACO',
    nome: 'Buraco na Via',
    raioMatchingMetros: 50,
  );
  const gps = Coordenada(latitude: -23.5505, longitude: -46.6333);
  final agora = DateTime(2026, 11, 17, 9);
  final resultado = ResultadoEnvio(
    codigoRastreio: 'REP-DEMO-000001',
    registradoEm: agora,
    demandaId: 'demo-dem-000001',
    relatosTotais: 1,
    somadoAExistente: false,
  );
  const semelhante = DemandaSemelhante(
    id: 'demo-sim-001',
    distanciaMetros: 12,
    relatos: 3,
    criadaHaDias: 2,
    semelhanca: Semelhanca.alta,
    maisProximo: true,
  );

  late _SpyRepository repo;
  late ProviderContainer container;

  void preencherRascunho({bool completo = true}) {
    final draft = container.read(reportDraftControllerProvider.notifier)
      ..definirCategoria(categoria)
      ..definirDescricao('Buraco fundo');
    if (completo) {
      draft
        ..definirFoto(Uint8List.fromList([1, 2, 3]))
        ..definirLocalizacao(gps, 5);
    }
  }

  ReportSubmissionState estado() =>
      container.read(reportSubmissionControllerProvider);
  ReportSubmissionController ctrl() =>
      container.read(reportSubmissionControllerProvider.notifier);

  setUp(() {
    repo = _SpyRepository();
    container = ProviderContainer(
      overrides: [
        reparaRepositoryProvider.overrideWithValue(repo),
        reportClockProvider.overrideWithValue(() => agora),
      ],
    );
    addTearDown(container.dispose);
  });

  test('estado inicial é ocioso', () {
    expect(estado(), isA<EnvioOcioso>());
    expect(container.read(resultadoEnvioProvider), isNull);
  });

  group('carregarSemelhantes', () {
    test('ocioso -> carregando -> prontos, com o draft do rascunho', () async {
      preencherRascunho();
      final f = ctrl().carregarSemelhantes();
      expect(estado(), isA<CarregandoSemelhantes>());

      repo.semelhantesPedidos.single.complete([semelhante]);
      await f;

      final s = estado();
      expect(s, isA<SemelhantesProntos>());
      expect((s as SemelhantesProntos).semelhantes, [semelhante]);
    });

    test('rascunho incompleto falha sem chamar o repositório', () async {
      preencherRascunho(completo: false);
      await ctrl().carregarSemelhantes();

      final s = estado();
      expect(s, isA<FalhaEnvio>());
      expect((s as FalhaEnvio).etapa, EtapaEnvio.carregandoSemelhantes);
      expect(repo.semelhantesPedidos, isEmpty);
    });

    test('ReparaFailure vira FalhaEnvio e retry repete a busca', () async {
      preencherRascunho();
      final f = ctrl().carregarSemelhantes();
      repo.semelhantesPedidos.single.completeError(
        const ReparaFailure.dadosIndisponiveis(message: 'Sem conexão.'),
      );
      await f;

      final falha = estado() as FalhaEnvio;
      expect(falha.falha.message, 'Sem conexão.');
      expect(falha.etapa, EtapaEnvio.carregandoSemelhantes);

      final retry = ctrl().tentarNovamente();
      expect(estado(), isA<CarregandoSemelhantes>());
      repo.semelhantesPedidos.last.complete([semelhante]);
      await retry;
      expect(estado(), isA<SemelhantesProntos>());
      expect(repo.semelhantesPedidos, hasLength(2));
      expect(repo.envioPedidos, isEmpty);
    });

    test('retry da busca que volta vazia registra como novo (regra única no '
        'controller)', () async {
      preencherRascunho();
      final f = ctrl().carregarSemelhantes();
      repo.semelhantesPedidos.single.completeError(
        const ReparaFailure.dadosIndisponiveis(message: 'Sem conexão.'),
      );
      await f;

      final retry = ctrl().tentarNovamente();
      repo.semelhantesPedidos.last.complete(const []);
      await Future<void>.delayed(Duration.zero);
      expect(estado(), isA<Enviando>());
      expect(repo.idsExistentes, [null]);

      repo.envioPedidos.single.complete(resultado);
      await retry;
      expect(estado(), isA<Enviado>());
    });

    test('segunda chamada durante a busca é ignorada', () async {
      preencherRascunho();
      final a = ctrl().carregarSemelhantes();
      final b = ctrl().carregarSemelhantes();
      expect(repo.semelhantesPedidos, hasLength(1));
      repo.semelhantesPedidos.single.complete(const []);
      await Future.wait([a, b]);
    });

    test('exceção inesperada vira falha desconhecida curada', () async {
      preencherRascunho();
      final f = ctrl().carregarSemelhantes();
      repo.semelhantesPedidos.single.completeError(
        StateError('detalhe -23.55'),
      );
      await f;

      final falha = (estado() as FalhaEnvio).falha;
      expect(falha.message, isNot(contains('StateError')));
      expect(falha.message, isNot(contains('-23.55')));
    });
  });

  group('enviar', () {
    test('sucesso guarda o resultado e NÃO limpa o rascunho', () async {
      preencherRascunho();
      final f = ctrl().enviar();
      expect(estado(), isA<Enviando>());

      repo.envioPedidos.single.complete(resultado);
      await f;

      expect(estado(), isA<Enviado>());
      expect(container.read(resultadoEnvioProvider), resultado);
      expect(container.read(reportDraftControllerProvider).completo, isTrue);
      final draft = repo.draftsEnviados.single;
      expect(draft.categoria, categoria);
      expect(draft.localizacao, gps);
      expect(draft.descricao, 'Buraco fundo');
      expect(draft.criadoEm, agora);
      expect(draft.foto, isNotNull);
    });

    test('dois toques chamam o repositório UMA vez', () async {
      preencherRascunho();
      final a = ctrl().enviar();
      final b = ctrl().enviar();

      repo.envioPedidos.single.complete(resultado);
      await Future.wait([a, b]);

      expect(repo.envioPedidos, hasLength(1));
      expect(repo.draftsEnviados, hasLength(1));
    });

    test('depois de enviado, novo envio não chama o repositório', () async {
      preencherRascunho();
      final f = ctrl().enviar();
      repo.envioPedidos.single.complete(resultado);
      await f;

      await ctrl().enviar();
      expect(repo.envioPedidos, hasLength(1));
    });

    group('Meus protocolos (A-7)', () {
      List<String> meus() => container.read(meusProtocolosProvider);

      test('o envio concluído guarda o código, e só ele', () async {
        preencherRascunho();
        expect(meus(), isEmpty);
        final f = ctrl().enviar();
        expect(meus(), isEmpty, reason: 'ainda enviando');
        repo.envioPedidos.single.complete(resultado);
        await f;
        expect(meus(), ['REP-DEMO-000001']);
      });

      test('falha não guarda; retry com sucesso guarda uma vez', () async {
        preencherRascunho();
        final f = ctrl().enviar();
        repo.envioPedidos.single.completeError(
          const ReparaFailure.envioFalhou(message: 'Falhou.'),
        );
        await f;
        expect(meus(), isEmpty);

        final retry = ctrl().tentarNovamente();
        repo.envioPedidos.last.complete(resultado);
        await retry;
        await ctrl().enviar();
        expect(meus(), ['REP-DEMO-000001']);
      });

      test(
        'o código sobrevive a reiniciar (SuccessPage limpa o envio)',
        () async {
          preencherRascunho();
          final f = ctrl().enviar();
          repo.envioPedidos.single.complete(resultado);
          await f;

          ctrl().reiniciar();
          expect(container.read(resultadoEnvioProvider), isNull);
          expect(meus(), ['REP-DEMO-000001']);
        },
      );

      test('envio cancelado por reiniciar não guarda código', () async {
        preencherRascunho();
        final f = ctrl().enviar();
        ctrl().reiniciar();
        repo.envioPedidos.single.complete(resultado);
        await f;
        expect(meus(), isEmpty);
      });

      test('o mesmo código enviado de novo na sessão fica uma vez só (o '
          'contains do store, não só a guarda de ocupado)', () async {
        preencherRascunho();
        final primeiro = ctrl().enviar();
        repo.envioPedidos.last.complete(resultado);
        await primeiro;
        expect(meus(), ['REP-DEMO-000001']);

        // Libera a guarda de ocupado e repete o envio com o MESMO código.
        ctrl().reiniciar();
        final segundo = ctrl().enviar();
        repo.envioPedidos.last.complete(resultado);
        await segundo;

        expect(repo.envioPedidos, hasLength(2));
        expect(estado(), isA<Enviado>());
        expect(meus(), ['REP-DEMO-000001']);
      });

      test('falha ao guardar o código não é engolida: vira falha visível, '
          'não Enviado', () async {
        container = ProviderContainer(
          overrides: [
            reparaRepositoryProvider.overrideWithValue(repo),
            reportClockProvider.overrideWithValue(() => agora),
            meusProtocolosProvider.overrideWith(_MeusQueFalha.new),
          ],
        );
        addTearDown(container.dispose);
        preencherRascunho();

        final f = ctrl().enviar();
        repo.envioPedidos.single.complete(resultado);
        await f;

        expect(estado(), isA<FalhaEnvio>());
        expect(container.read(resultadoEnvioProvider), isNull);
      });
    });

    group('cancelarBusca (geração)', () {
      test('cancela a busca da geração dada', () async {
        preencherRascunho();
        final f = ctrl().carregarSemelhantes();
        final geracao = ctrl().geracao;
        expect(estado(), isA<CarregandoSemelhantes>());

        ctrl().cancelarBusca(geracao);
        expect(estado(), isA<EnvioOcioso>());

        repo.semelhantesPedidos.single.complete([semelhante]);
        await f;
        expect(estado(), isA<EnvioOcioso>());
      });

      test('geração velha não cancela a busca de uma operação nova', () async {
        preencherRascunho();
        final velha = ctrl().carregarSemelhantes();
        final geracaoVelha = ctrl().geracao;
        ctrl().reiniciar();
        final nova = ctrl().carregarSemelhantes();
        expect(ctrl().geracao, isNot(geracaoVelha));

        ctrl().cancelarBusca(geracaoVelha);
        expect(estado(), isA<CarregandoSemelhantes>());

        repo.semelhantesPedidos.first.complete([semelhante]);
        repo.semelhantesPedidos.last.complete([semelhante]);
        await Future.wait([velha, nova]);
        expect(estado(), isA<SemelhantesProntos>());
      });

      test('busca já concluída não é reiniciada', () async {
        preencherRascunho();
        final f = ctrl().carregarSemelhantes();
        final geracao = ctrl().geracao;
        repo.semelhantesPedidos.single.complete([semelhante]);
        await f;

        ctrl().cancelarBusca(geracao);
        expect(estado(), isA<SemelhantesProntos>());
      });
    });

    test('envia com demandaExistenteId', () async {
      preencherRascunho();
      final f = ctrl().enviar(demandaExistenteId: 'demo-sim-001');
      repo.envioPedidos.single.complete(resultado);
      await f;
      expect(repo.idsExistentes.single, 'demo-sim-001');
    });

    test('falha preserva o rascunho e o retry repete o mesmo pedido', () async {
      preencherRascunho();
      final f = ctrl().enviar(demandaExistenteId: 'demo-sim-001');
      repo.envioPedidos.single.completeError(
        const ReparaFailure.envioFalhou(message: 'Falhou.'),
      );
      await f;

      final falha = estado() as FalhaEnvio;
      expect(falha.etapa, EtapaEnvio.enviando);
      expect(falha.falha.message, 'Falhou.');
      expect(container.read(reportDraftControllerProvider).completo, isTrue);
      expect(container.read(resultadoEnvioProvider), isNull);

      final retry = ctrl().tentarNovamente();
      expect(estado(), isA<Enviando>());
      repo.envioPedidos.last.complete(resultado);
      await retry;

      expect(estado(), isA<Enviado>());
      expect(repo.envioPedidos, hasLength(2));
      expect(repo.idsExistentes, ['demo-sim-001', 'demo-sim-001']);
    });

    test('rascunho incompleto não chama o repositório', () async {
      preencherRascunho(completo: false);
      await ctrl().enviar();
      expect(estado(), isA<FalhaEnvio>());
      expect(repo.envioPedidos, isEmpty);
    });

    test(
      'retry depois de rascunho incompleto repete a demanda escolhida',
      () async {
        preencherRascunho(completo: false);
        await ctrl().enviar(demandaExistenteId: 'demo-sim-001');
        expect((estado() as FalhaEnvio).etapa, EtapaEnvio.enviando);
        expect(repo.envioPedidos, isEmpty);

        // O usuário completa o rascunho e tenta de novo.
        container.read(reportDraftControllerProvider.notifier)
          ..definirFoto(Uint8List.fromList([1, 2, 3]))
          ..definirLocalizacao(gps, 5);
        final retry = ctrl().tentarNovamente();
        repo.envioPedidos.single.complete(resultado);
        await retry;

        expect(repo.idsExistentes, ['demo-sim-001']);
        expect(estado(), isA<Enviado>());
      },
    );

    test('enviar durante a busca de semelhantes é ignorado', () async {
      preencherRascunho();
      final busca = ctrl().carregarSemelhantes();
      await ctrl().enviar(demandaExistenteId: 'demo-sim-001');

      expect(estado(), isA<CarregandoSemelhantes>());
      expect(repo.envioPedidos, isEmpty);

      repo.semelhantesPedidos.single.complete([semelhante]);
      await busca;
      expect(estado(), isA<SemelhantesProntos>());
    });

    test('reiniciar durante o envio não ressuscita Enviado (resultado '
        'descartado só na UI)', () async {
      preencherRascunho();
      final f = ctrl().enviar();
      expect(estado(), isA<Enviando>());

      ctrl().reiniciar();
      expect(estado(), isA<EnvioOcioso>());

      // O repositório já havia recebido o pedido (limitação documentada).
      expect(repo.envioPedidos, hasLength(1));
      repo.envioPedidos.single.complete(resultado);
      await f;

      expect(estado(), isA<EnvioOcioso>());
      expect(container.read(resultadoEnvioProvider), isNull);
    });

    test('reiniciar e enviar de novo: a primeira resposta, que chega depois, '
        'NÃO sobrescreve a segunda', () async {
      preencherRascunho();
      final primeiro = ctrl().enviar();
      ctrl().reiniciar();
      final segundo = ctrl().enviar();
      expect(estado(), isA<Enviando>());
      expect(repo.envioPedidos, hasLength(2));

      final resultadoSegundo = ResultadoEnvio(
        codigoRastreio: 'REP-DEMO-000002',
        registradoEm: agora,
        demandaId: 'demo-dem-000002',
        relatosTotais: 1,
        somadoAExistente: false,
      );
      // A primeira resposta chega com a segunda ainda em voo: é descartada e
      // não tira o estado de Enviando.
      repo.envioPedidos.first.complete(resultado);
      await primeiro;
      expect(estado(), isA<Enviando>());

      repo.envioPedidos.last.complete(resultadoSegundo);
      await segundo;

      final atual = estado();
      expect(atual, isA<Enviado>());
      expect((atual as Enviado).resultado.codigoRastreio, 'REP-DEMO-000002');
      expect(container.read(meusProtocolosProvider), [
        'REP-DEMO-000002',
      ], reason: 'o código velho não entra em Meus protocolos');
    });

    test('falha tardia de um envio cancelado também é descartada', () async {
      preencherRascunho();
      final f = ctrl().enviar();
      ctrl().reiniciar();
      repo.envioPedidos.single.completeError(
        const ReparaFailure.envioFalhou(message: 'Falhou.'),
      );
      await f;
      expect(estado(), isA<EnvioOcioso>());
    });

    test('exceção inesperada vira falha desconhecida curada', () async {
      preencherRascunho();
      final f = ctrl().enviar();
      repo.envioPedidos.single.completeError(StateError('boom'));
      await f;
      final falha = (estado() as FalhaEnvio).falha;
      expect(falha.message, isNot(contains('boom')));
    });
  });

  group('atalhos', () {
    test('0 semelhantes: registra como novo (etapa pulada)', () async {
      preencherRascunho();
      final f = ctrl().carregarSemelhantesOuRegistrar();
      repo.semelhantesPedidos.single.complete(const []);
      await Future<void>.delayed(Duration.zero);
      expect(estado(), isA<Enviando>());
      expect(repo.idsExistentes, [null]);

      repo.envioPedidos.single.complete(resultado);
      await f;
      expect(estado(), isA<Enviado>());
    });

    test('reiniciar durante a busca: busca vazia que termina depois NÃO '
        'registra a ocorrência abandonada', () async {
      preencherRascunho();
      final f = ctrl().carregarSemelhantesOuRegistrar();
      expect(estado(), isA<CarregandoSemelhantes>());

      ctrl().reiniciar();
      repo.semelhantesPedidos.single.complete(const []);
      await f;

      expect(repo.envioPedidos, isEmpty);
      expect(estado(), isA<EnvioOcioso>());
      expect(container.read(resultadoEnvioProvider), isNull);
    });

    test('busca cancelada que falha depois não troca o estado', () async {
      preencherRascunho();
      final f = ctrl().carregarSemelhantesOuRegistrar();
      ctrl().reiniciar();
      repo.semelhantesPedidos.single.completeError(
        const ReparaFailure.dadosIndisponiveis(message: 'Sem conexão.'),
      );
      await f;
      expect(estado(), isA<EnvioOcioso>());
    });

    test(
      'reentrada rápida: a busca velha é descartada e a nova vale',
      () async {
        preencherRascunho();
        final velha = ctrl().carregarSemelhantesOuRegistrar();
        ctrl().reiniciar();
        final nova = ctrl().carregarSemelhantesOuRegistrar();
        expect(repo.semelhantesPedidos, hasLength(2));
        expect(estado(), isA<CarregandoSemelhantes>());

        // A velha termina vazia primeiro: não registra e não tira o spinner da
        // busca nova, que ainda está em andamento.
        repo.semelhantesPedidos.first.complete(const []);
        await velha;
        expect(estado(), isA<CarregandoSemelhantes>());
        expect(repo.envioPedidos, isEmpty);

        repo.semelhantesPedidos.last.complete([semelhante]);
        await nova;
        final s = estado();
        expect(s, isA<SemelhantesProntos>());
        expect((s as SemelhantesProntos).semelhantes, [semelhante]);
        expect(repo.envioPedidos, isEmpty);
      },
    );

    test('com semelhantes: para em prontos, sem enviar', () async {
      preencherRascunho();
      final f = ctrl().carregarSemelhantesOuRegistrar();
      repo.semelhantesPedidos.single.complete([semelhante]);
      await f;
      expect(estado(), isA<SemelhantesProntos>());
      expect(repo.envioPedidos, isEmpty);
    });

    test('registrarComoNovo envia sem demandaExistenteId', () async {
      preencherRascunho();
      final f = ctrl().registrarComoNovo();
      repo.envioPedidos.single.complete(resultado);
      await f;
      expect(repo.idsExistentes, [null]);
    });

    test(
      'tentarNovamente sem falha não faz nada; reiniciar volta a ocioso',
      () {
        unawaited(ctrl().tentarNovamente());
        expect(estado(), isA<EnvioOcioso>());

        ctrl().reiniciar();
        expect(estado(), isA<EnvioOcioso>());
      },
    );
  });

  test('toString dos estados não expõe dados do rascunho', () async {
    preencherRascunho();
    final f = ctrl().enviar();
    repo.envioPedidos.single.complete(resultado);
    await f;

    final texto = estado().toString();
    // O código é a única credencial de consulta: só aparece mascarado.
    expect(texto, contains('REP-…01'));
    expect(texto, isNot(contains('REP-DEMO-000001')));
    expect(texto, isNot(contains('-23.55')));
    expect(texto, isNot(contains('Buraco fundo')));
  });
}
