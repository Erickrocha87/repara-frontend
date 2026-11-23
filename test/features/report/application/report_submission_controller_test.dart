import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_detalhe.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/demanda_semelhante.dart';
import 'package:repara/features/demands/domain/entities/status_ocorrencia.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/demands/domain/repositories/repara_repository.dart';
import 'package:repara/features/map/domain/map_projection.dart';
import 'package:repara/features/report/application/report_draft_controller.dart';
import 'package:repara/features/report/application/report_draft_state.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/application/report_submission_controller.dart';
import 'package:repara/features/report/application/report_submission_state.dart';
import 'package:repara/features/report/domain/ajuste_pino.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/report/domain/origem_localizacao.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';
import 'package:repara/features/tracking/application/tracking_providers.dart';
import 'package:repara/features/tracking/domain/acompanhamento_demanda.dart';
import 'package:repara/features/tracking/domain/ocorrencia_resumo.dart';

import '../../../helpers/fotos_para_testes.dart';

/// Repositório espião: conta chamadas e responde por `Completer`s, sem atrasos
/// reais.
class _SpyRepository implements ReparaRepository {
  final List<Completer<List<DemandaSemelhante>>> semelhantesPedidos = [];
  final List<Completer<ResultadoEnvio>> envioPedidos = [];
  final List<NovaOcorrenciaDraft> draftsEnviados = [];
  final List<String?> idsExistentes = [];
  final List<String> chaves = [];
  int paginasPedidas = 0;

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
    required String chaveIdempotencia,
    String? demandaExistenteId,
  }) {
    chaves.add(chaveIdempotencia);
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
  Future<DemandaDetalhe> demandaDetalhe(String id) =>
      throw UnimplementedError();

  @override
  Future<AcompanhamentoDemanda> acompanhamento(String codigo) =>
      throw UnimplementedError();

  @override
  Future<PaginaOcorrencias> minhasOcorrencias({String? cursor}) async {
    paginasPedidas++;
    return PaginaOcorrencias(itens: const []);
  }
}

/// Rascunho montado direto, sem passar pelo clamp de `ajustarLocalizacao`:
/// prova a última guarda do envio contra um pino além do limite.
class _RascunhoPronto extends ReportDraftController {
  _RascunhoPronto(this._estado);

  final ReportDraftState _estado;

  @override
  ReportDraftState build() => _estado;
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
    codigoRastreio: '00000001',
    statusOcorrencia: StatusOcorrencia.recebida,
    registradoEm: agora,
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
  var contadorChave = 0;
  var identidade = 0;

  void preencherRascunho({bool completo = true}) {
    final draft = container.read(reportDraftControllerProvider.notifier)
      ..definirCategoria(categoria)
      ..definirDescricao('Buraco fundo');
    if (completo) {
      draft
        ..adicionarFoto(jpegParaTestes())
        ..definirLocalizacao(gps, 5);
    }
  }

  ReportSubmissionState estado() =>
      container.read(reportSubmissionControllerProvider);
  ReportSubmissionController ctrl() =>
      container.read(reportSubmissionControllerProvider.notifier);

  setUp(() {
    repo = _SpyRepository();
    contadorChave = 0;
    identidade = 0;
    container = ProviderContainer(
      overrides: [
        reparaRepositoryProvider.overrideWithValue(repo),
        reportClockProvider.overrideWithValue(() => agora),
        chaveIdempotenciaGeradorProvider.overrideWithValue(
          () => 'chave-${++contadorChave}',
        ),
        identidadeEnvioProvider.overrideWithValue(() => identidade),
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
      expect(draft.fotos, isNotEmpty);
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

    group('Meus registros após o envio', () {
      test('o envio concluído recarrega "Meus registros"; falha não', () async {
        final sub = container.listen(meusRegistrosProvider, (_, _) {});
        addTearDown(sub.close);
        await container.read(meusRegistrosProvider.future);
        expect(repo.paginasPedidas, 1);

        preencherRascunho();
        final falho = ctrl().enviar();
        repo.envioPedidos.single.completeError(
          const ReparaFailure.envioFalhou(message: 'Falhou.'),
        );
        await falho;
        await container.read(meusRegistrosProvider.future);
        expect(repo.paginasPedidas, 1, reason: 'falha não recarrega');

        final retry = ctrl().tentarNovamente();
        repo.envioPedidos.last.complete(resultado);
        await retry;
        await container.read(meusRegistrosProvider.future);
        expect(repo.paginasPedidas, 2);
      });

      test('envio cancelado por reiniciar não recarrega a lista', () async {
        final sub = container.listen(meusRegistrosProvider, (_, _) {});
        addTearDown(sub.close);
        await container.read(meusRegistrosProvider.future);

        preencherRascunho();
        final f = ctrl().enviar();
        ctrl().reiniciar();
        repo.envioPedidos.single.complete(resultado);
        await f;
        await container.read(meusRegistrosProvider.future);

        expect(estado(), isA<EnvioOcioso>());
        expect(repo.paginasPedidas, 1);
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
          ..adicionarFoto(jpegParaTestes())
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
      // L1: o segundo envio espera o primeiro (mesma chave) terminar.
      expect(repo.envioPedidos, hasLength(1));

      final resultadoSegundo = ResultadoEnvio(
        codigoRastreio: '00000002',
        statusOcorrencia: StatusOcorrencia.recebida,
        registradoEm: agora,
      );
      // A primeira resposta chega: é descartada e não tira o estado de
      // Enviando; só então o segundo pedido segue ao repositório.
      repo.envioPedidos.first.complete(resultado);
      await primeiro;
      await Future<void>.delayed(Duration.zero);
      expect(estado(), isA<Enviando>());
      expect(repo.envioPedidos, hasLength(2));

      repo.envioPedidos.last.complete(resultadoSegundo);
      await segundo;

      final atual = estado();
      expect(atual, isA<Enviado>());
      expect((atual as Enviado).resultado.codigoRastreio, '00000002');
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

  group('chave de idempotência (AC-20)', () {
    /// Primeira tentativa falha; devolve quando o controller volta a "falha".
    Future<void> falharUmEnvio() async {
      final f = ctrl().enviar();
      repo.envioPedidos.last.completeError(
        const ReparaFailure.servicoIndisponivel(message: 'Indisponível.'),
      );
      await f;
      expect(estado(), isA<FalhaEnvio>());
    }

    test('uma chave por submissão: gerada no envio, UUID por padrão', () async {
      final padrao = ProviderContainer(
        overrides: [
          reparaRepositoryProvider.overrideWithValue(repo),
          reportClockProvider.overrideWithValue(() => agora),
        ],
      );
      addTearDown(padrao.dispose);
      padrao.read(reportDraftControllerProvider.notifier)
        ..definirCategoria(categoria)
        ..definirDescricao('Buraco fundo')
        ..adicionarFoto(jpegParaTestes())
        ..definirLocalizacao(gps, 5);

      final f = padrao
          .read(reportSubmissionControllerProvider.notifier)
          .enviar();
      repo.envioPedidos.single.complete(resultado);
      await f;

      expect(
        repo.chaves.single,
        matches(
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-'
            r'[0-9a-f]{12}$',
          ),
        ),
      );
    });

    test('"Tentar novamente" reutiliza a mesma chave', () async {
      preencherRascunho();
      await falharUmEnvio();

      final retry = ctrl().tentarNovamente();
      repo.envioPedidos.last.completeError(
        const ReparaFailure.semConexao(message: 'Sem rede.'),
      );
      await retry;
      final retry2 = ctrl().tentarNovamente();
      repo.envioPedidos.last.complete(resultado);
      await retry2;

      expect(repo.chaves, ['chave-1', 'chave-1', 'chave-1']);
      expect(contadorChave, 1, reason: 'o gerador foi chamado uma vez só');
    });

    test('reiniciar (sair do fluxo) e reenviar o mesmo rascunho reutiliza a '
        'chave', () async {
      preencherRascunho();
      await falharUmEnvio();

      ctrl().reiniciar();
      final f = ctrl().enviar();
      repo.envioPedidos.last.complete(resultado);
      await f;

      expect(repo.chaves, ['chave-1', 'chave-1']);
    });

    test('envio em voo cancelado por reiniciar e reenviado também reutiliza '
        'a chave (o servidor deduplica)', () async {
      preencherRascunho();
      final primeiro = ctrl().enviar();
      ctrl().reiniciar();
      final segundo = ctrl().enviar();
      // L1: o segundo espera o primeiro terminar (nunca dois uploads em voo).
      expect(repo.envioPedidos, hasLength(1));

      repo.envioPedidos.first.complete(resultado);
      await Future<void>.delayed(Duration.zero);
      expect(repo.envioPedidos, hasLength(2));
      repo.envioPedidos.last.complete(resultado);
      await Future.wait([primeiro, segundo]);

      expect(repo.chaves, ['chave-1', 'chave-1']);
      expect(estado(), isA<Enviado>());
    });

    test('L1: depois de reiniciar, novo envio espera o anterior mesmo que ele '
        'falhe, e usa a mesma chave', () async {
      preencherRascunho();
      final primeiro = ctrl().enviar();
      ctrl().reiniciar();
      final segundo = ctrl().enviar();
      expect(repo.envioPedidos, hasLength(1));
      expect(estado(), isA<Enviando>());

      repo.envioPedidos.first.completeError(
        const ReparaFailure.semConexao(message: 'Sem rede.'),
      );
      await primeiro;
      await Future<void>.delayed(Duration.zero);
      expect(repo.envioPedidos, hasLength(2));
      repo.envioPedidos.last.complete(resultado);
      await segundo;

      expect(repo.chaves, ['chave-1', 'chave-1']);
    });

    test(
      'M1: trocar uma foto por outra do mesmo tamanho gera chave nova',
      () async {
        preencherRascunho();
        await falharUmEnvio();

        final notifier = container.read(reportDraftControllerProvider.notifier);
        // Mesma contagem e tamanho, bytes diferentes (adiciona e depois
        // remove a original: remover a única foto limparia a localização).
        notifier
          ..adicionarFoto(jpegParaTestes(7))
          ..removerFoto(0);
        final retry = ctrl().tentarNovamente();
        repo.envioPedidos.last.complete(resultado);
        await retry;

        expect(repo.chaves, ['chave-1', 'chave-2']);
      },
    );

    test('L2: descartar o rascunho limpa a chave (mesmo conteúdo recriado '
        'recebe chave nova)', () async {
      preencherRascunho();
      await falharUmEnvio();

      container.read(reportDraftControllerProvider.notifier).descartar();
      preencherRascunho();
      final f = ctrl().enviar();
      repo.envioPedidos.last.complete(resultado);
      await f;

      expect(repo.chaves, ['chave-1', 'chave-2']);
    });

    test('item 4: a sessão é garantida antes de ler a identidade; a chave não '
        'gira na nova tentativa', () async {
      container.dispose();
      container = ProviderContainer(
        overrides: [
          reparaRepositoryProvider.overrideWithValue(repo),
          reportClockProvider.overrideWithValue(() => agora),
          chaveIdempotenciaGeradorProvider.overrideWithValue(
            () => 'chave-${++contadorChave}',
          ),
          identidadeEnvioProvider.overrideWithValue(() => identidade),
          // Primeira sessão criada sob demanda: sobe a identidade.
          garantirSessaoEnvioProvider.overrideWithValue(() async {
            if (identidade == 0) identidade = 1;
          }),
        ],
      );
      addTearDown(container.dispose);
      preencherRascunho();

      final f = ctrl().enviar();
      await Future<void>.delayed(Duration.zero);
      repo.envioPedidos.last.completeError(
        const ReparaFailure.semConexao(message: 'Sem rede.'),
      );
      await f;
      final retry = ctrl().tentarNovamente();
      await Future<void>.delayed(Duration.zero);
      repo.envioPedidos.last.complete(resultado);
      await retry;

      expect(repo.chaves, ['chave-1', 'chave-1']);
    });

    group('L3: recusa definitiva descarta a chave; resultado incerto a '
        'mantém', () {
      const descartam = <String, ReparaFailure>{
        'conflito': ReparaFailure.conflito(message: 'x'),
        'requisicaoInvalida': ReparaFailure.requisicaoInvalida(message: 'x'),
        'fotoInvalida': ReparaFailure.fotoInvalida(message: 'x'),
        'localizacaoDeslocada': ReparaFailure.localizacaoDeslocada(
          message: 'x',
        ),
        'acessoNegado': ReparaFailure.acessoNegado(message: 'x'),
        'naoEncontrado': ReparaFailure.naoEncontrado(message: 'x'),
      };
      const mantem = <String, ReparaFailure>{
        'semConexao': ReparaFailure.semConexao(message: 'x'),
        'tempoEsgotado': ReparaFailure.tempoEsgotado(message: 'x'),
        'servidor': ReparaFailure.servidor(message: 'x'),
        'servicoIndisponivel': ReparaFailure.servicoIndisponivel(message: 'x'),
        'limiteExcedido': ReparaFailure.limiteExcedido(
          message: 'x',
          retryAfter: Duration(seconds: 5),
        ),
        'respostaInvalida': ReparaFailure.respostaInvalida(message: 'x'),
      };
      for (final entrada in descartam.entries) {
        test('${entrada.key}: chave nova na próxima tentativa', () async {
          preencherRascunho();
          final f = ctrl().enviar();
          repo.envioPedidos.last.completeError(entrada.value);
          await f;
          final retry = ctrl().tentarNovamente();
          repo.envioPedidos.last.complete(resultado);
          await retry;
          expect(repo.chaves, ['chave-1', 'chave-2']);
        });
      }
      for (final entrada in mantem.entries) {
        test('${entrada.key}: mesma chave na próxima tentativa', () async {
          preencherRascunho();
          final f = ctrl().enviar();
          repo.envioPedidos.last.completeError(entrada.value);
          await f;
          final retry = ctrl().tentarNovamente();
          repo.envioPedidos.last.complete(resultado);
          await retry;
          expect(repo.chaves, ['chave-1', 'chave-1']);
        });
      }
    });

    group('chave nova quando a impressão digital do rascunho muda', () {
      final mudancas = <String, void Function(ReportDraftController)>{
        'descrição': (c) => c.definirDescricao('Buraco fundo e largo'),
        'categoria': (c) => c.definirCategoria(
          const Categoria(id: 2, codigo: 'ESGOTO', nome: 'Esgoto'),
        ),
        'número de fotos': (c) => c.adicionarFoto(jpegParaTestes()),
        'latitude': (c) => c.definirLocalizacao(
          const Coordenada(latitude: -23.5506, longitude: -46.6333),
          5,
        ),
        'longitude': (c) => c.definirLocalizacao(
          const Coordenada(latitude: -23.5505, longitude: -46.6334),
          5,
        ),
      };
      for (final entrada in mudancas.entries) {
        test(entrada.key, () async {
          preencherRascunho();
          await falharUmEnvio();

          entrada.value(container.read(reportDraftControllerProvider.notifier));
          final retry = ctrl().tentarNovamente();
          repo.envioPedidos.last.complete(resultado);
          await retry;

          expect(repo.chaves, ['chave-1', 'chave-2']);
        });
      }

      test('a precisão do GPS não está na impressão: mantém a chave', () async {
        preencherRascunho();
        await falharUmEnvio();

        container
            .read(reportDraftControllerProvider.notifier)
            .definirLocalizacao(gps, 12);
        final retry = ctrl().tentarNovamente();
        repo.envioPedidos.last.complete(resultado);
        await retry;

        expect(repo.chaves, ['chave-1', 'chave-1']);
      });
    });

    test('depois de um sucesso, a próxima submissão usa chave nova', () async {
      preencherRascunho();
      final f = ctrl().enviar();
      repo.envioPedidos.last.complete(resultado);
      await f;

      ctrl().reiniciar();
      final g = ctrl().enviar();
      repo.envioPedidos.last.complete(resultado);
      await g;

      expect(repo.chaves, ['chave-1', 'chave-2']);
    });

    test('identidade da sessão nova (vínculo, logout, sessão nova) gera chave '
        'nova', () async {
      preencherRascunho();
      await falharUmEnvio();

      identidade++;
      final retry = ctrl().tentarNovamente();
      repo.envioPedidos.last.completeError(
        const ReparaFailure.semConexao(message: 'Sem rede.'),
      );
      await retry;
      // Com a mesma identidade nova, a chave nova é reutilizada.
      final retry2 = ctrl().tentarNovamente();
      repo.envioPedidos.last.complete(resultado);
      await retry2;

      expect(repo.chaves, ['chave-1', 'chave-2', 'chave-2']);
    });

    test('rascunho incompleto não gera chave', () async {
      preencherRascunho(completo: false);
      await ctrl().enviar();
      expect(contadorChave, 0);
      expect(repo.chaves, isEmpty);
    });

    test('falha ao gerar a chave vira falha curada, sem chamar o '
        'repositório', () async {
      container = ProviderContainer(
        overrides: [
          reparaRepositoryProvider.overrideWithValue(repo),
          reportClockProvider.overrideWithValue(() => agora),
          chaveIdempotenciaGeradorProvider.overrideWithValue(
            () => throw UnsupportedError('Random.secure() -23.55'),
          ),
        ],
      );
      addTearDown(container.dispose);
      preencherRascunho();

      await ctrl().enviar();

      final falha = (estado() as FalhaEnvio).falha;
      expect(falha.message, isNot(contains('Random')));
      expect(falha.message, isNot(contains('-23.55')));
      expect(repo.envioPedidos, isEmpty);
    });

    test(
      'a chave não aparece em toString dos estados nem do resultado',
      () async {
        preencherRascunho();
        final f = ctrl().enviar();
        repo.envioPedidos.single.complete(resultado);
        await f;

        expect(estado().toString(), isNot(contains('chave-1')));
      },
    );
  });

  group('semelhantes vazias (modo real, AC-22)', () {
    test('0 semelhantes vai direto ao envio, com chave, uma vez só', () async {
      preencherRascunho();
      final f = ctrl().carregarSemelhantesOuRegistrar();
      repo.semelhantesPedidos.single.complete(const []);
      await Future<void>.delayed(Duration.zero);

      expect(estado(), isA<Enviando>());
      expect(repo.envioPedidos, hasLength(1));
      expect(repo.chaves, ['chave-1']);
      expect(repo.idsExistentes, [null]);

      repo.envioPedidos.single.complete(resultado);
      await f;
      expect(estado(), isA<Enviado>());
    });
  });

  group('guarda do pino a 90 m do GPS (AC-23)', () {
    ProviderContainer comPino(double metrosLeste, {OrigemLocalizacao? origem}) {
      final c = ProviderContainer(
        overrides: [
          reparaRepositoryProvider.overrideWithValue(repo),
          reportClockProvider.overrideWithValue(() => agora),
          reportDraftControllerProvider.overrideWith(
            () => _RascunhoPronto(
              ReportDraftState(
                fotos: [jpegParaTestes()],
                categoria: categoria,
                descricao: 'Buraco fundo',
                coordenada: coordinateAtOffset(
                  origin: gps,
                  eastMeters: metrosLeste,
                  northMeters: 0,
                ),
                coordenadaGps: gps,
                precisaoMetros: 5,
                origemLocalizacao: origem ?? OrigemLocalizacao.ajustada,
              ),
            ),
          ),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('o limite do app é 90 m (margem sobre os 100 m do servidor)', () {
      expect(limiteAjustePinoMetros, 90);
    });

    test('pino a 95 m do GPS é bloqueado com mensagem do app, sem chamar o '
        'repositório', () async {
      container = comPino(95);

      await ctrl().enviar();

      final s = estado();
      expect(s, isA<FalhaEnvio>());
      final falha = (s as FalhaEnvio).falha;
      expect(
        falha.toString(),
        startsWith('ReparaFailure.localizacaoDeslocada'),
      );
      expect(falha.message, contains('longe demais'));
      expect(falha.message, isNot(contains('-23.55')));
      expect(repo.envioPedidos, isEmpty);
      expect(s.etapa, EtapaEnvio.enviando);
    });

    test('pino a 85 m do GPS envia normalmente', () async {
      container = comPino(85);

      final f = ctrl().enviar();
      repo.envioPedidos.single.complete(resultado);
      await f;

      expect(estado(), isA<Enviado>());
    });

    test('pino ajustado leva origem ajustada e a leitura original do GPS ao '
        'repositório', () async {
      container = comPino(85);

      final f = ctrl().enviar();
      repo.envioPedidos.single.complete(resultado);
      await f;

      final draft = repo.draftsEnviados.single;
      expect(draft.origemLocalizacao, OrigemLocalizacao.ajustada);
      expect(draft.localizacaoGps, gps);
    });

    test('origem GPS leva o rascunho sem o par do GPS', () async {
      container = comPino(95, origem: OrigemLocalizacao.gps);

      final f = ctrl().enviar();
      repo.envioPedidos.single.complete(resultado);
      await f;

      final draft = repo.draftsEnviados.single;
      expect(draft.origemLocalizacao, OrigemLocalizacao.gps);
      expect(draft.localizacaoGps, isNull);
    });

    test('sem ajuste (origem GPS) a guarda não se aplica', () async {
      container = comPino(95, origem: OrigemLocalizacao.gps);

      final f = ctrl().enviar();
      repo.envioPedidos.single.complete(resultado);
      await f;

      expect(estado(), isA<Enviado>());
    });

    test(
      'o bloqueio não gera chave nem consome tentativa do servidor',
      () async {
        container = comPino(95);
        await ctrl().enviar();
        await ctrl().tentarNovamente();

        expect(repo.chaves, isEmpty);
        expect(repo.envioPedidos, isEmpty);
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
    expect(texto, contains('RPR-…01'));
    expect(texto, isNot(contains('00000001')));
    expect(texto, isNot(contains('-23.55')));
    expect(texto, isNot(contains('Buraco fundo')));
  });
}
