import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/application/nearby_demands_state.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';
import 'package:repara/features/demands/domain/entities/status_ocorrencia.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/map/application/map_origin_controller.dart';
import 'package:repara/features/map/application/map_origin_state.dart';
import 'package:repara/features/map/domain/map_region.dart';

/// Controller assíncrono para demandas próximas.
///
/// [build] e [reload] usam o mesmo `_load`. [build] observa o centro e o raio
/// da origem do mapa ([mapOriginControllerProvider]), então mudar a origem
/// recarrega as demandas sem chamada manual de [reload]. Com a origem
/// aguardando a localização ou sem localização ([MapSemLocalizacao]) o estado
/// é [NearbyDemandsLoading] e o repositório não é chamado; num lugar escolhido
/// ([MapNoLugar]) usa o centro dele.
///
/// Falhas nunca viram [AsyncError]: o estado final é sempre um
/// [NearbyDemandsState], inclusive o de erro:
/// - [ReparaFailure] → [NearbyDemandsError] com a própria falha.
/// - Qualquer outra exceção → [NearbyDemandsError] com
///   [ReparaFailure.desconhecida] (mensagem fixa, segura para a UI); a causa
///   original e o stack trace vão para [FlutterError.reportError] e nunca
///   chegam a um texto renderizado.
///
/// Cada carregamento recebe uma geração. Quando um carregamento mais novo
/// começa, os mais antigos descartam o próprio resultado e adotam o do mais
/// novo, então só a última requisição é exibida, qualquer que seja a ordem em
/// que as respostas chegam.
class NearbyDemandsController extends AsyncNotifier<NearbyDemandsState> {
  /// Geração do carregamento mais recente.
  int _generation = 0;

  /// Resultado do carregamento mais recente. Atribuído de forma síncrona em
  /// `_load`, antes de qualquer continuação assíncrona poder lê-lo.
  late Future<NearbyDemandsState> _latest;

  /// Filtro de categoria ativo (`Categoria.id`; nulo = todas). Sobrevive a
  /// recarregamentos.
  int? _categoriaFiltroId;

  /// Demanda a selecionar quando o próximo carregamento (o da origem nova)
  /// terminar; ver [mostrarDemanda].
  String? _selecaoPendente;

  /// Vez do [acompanharEnvio] vigente; um mais antigo para ao ver outra.
  int _acompanhamento = 0;

  @override
  Future<NearbyDemandsState> build() {
    // Observa só centro e raio da origem do mapa: mudar a leitura (precisão,
    // última posição) sem mudar a origem não recarrega as demandas.
    ref.watch(mapOriginControllerProvider.select(_alvoDe));
    return _load();
  }

  /// Recarrega as demandas da origem atual do mapa, passando por loading.
  Future<void> reload() async {
    state = const AsyncData(NearbyDemandsLoading());
    final result = await _load();
    if (!ref.mounted) return;
    state = AsyncData(result);
  }

  /// Intervalos entre as consultas de [acompanharEnvio]: crescentes, cerca de
  /// 80 s no total, 6 consultas no primeiro minuto (o limite da consulta é
  /// 15/min por aparelho).
  static const List<Duration> intervalosAposEnvio = [
    Duration(seconds: 2),
    Duration(seconds: 3),
    Duration(seconds: 5),
    Duration(seconds: 8),
    Duration(seconds: 12),
    Duration(seconds: 20),
    Duration(seconds: 30),
  ];

  /// Depois de um envio aceito (código [codigo], [status] devolvido no `201`),
  /// mostra no mapa a demanda criada ou somada assim que ela existir.
  ///
  /// O backend decide a demanda de forma assíncrona depois do `201`
  /// (`RECEBIDA` → `PROCESSANDO` → `ASSOCIADA`/`NOVA_DEMANDA`/`EM_REVISAO`):
  /// recarregar só ao sair do Protocolo pode chegar antes de ela existir. Com
  /// o [status] ainda pendente, consulta a ocorrência
  /// (`ReparaRepository.acompanhamento`) depois de cada um dos
  /// [intervalosAposEnvio] e, quando o status sai de pendente, atualiza as
  /// demandas sem passar por loading. Com o [status] já decidido não faz
  /// nada: o recarregamento ao sair do Protocolo basta.
  ///
  /// Só um acompanhamento fica ativo: chamar de novo substitui o anterior.
  /// Desiste ao esgotar os intervalos (sem atualizar: a demanda aparece no
  /// próximo recarregamento), com o controller descartado, numa
  /// recusa definitiva da consulta (não encontrado, limite excedido, acesso
  /// negado, requisição inválida: um 404 conta para o bloqueio do aparelho)
  /// ou num erro inesperado (reportado, sem o código). Outras falhas (rede,
  /// servidor) passam para a próxima consulta. Nunca lança.
  Future<void> acompanharEnvio({
    required String codigo,
    required StatusOcorrencia status,
  }) async {
    if (!_pendente(status)) return;
    // Só um acompanhamento por vez (a cota da consulta é por aparelho): um
    // envio novo substitui o anterior, e a atualização dele traz também a
    // demanda do anterior, se já existir.
    final vez = ++_acompanhamento;
    bool vigente() => ref.mounted && vez == _acompanhamento;
    final esperar = ref.read(esperarProvider);
    for (final intervalo in intervalosAposEnvio) {
      await esperar(intervalo);
      if (!vigente()) return;
      final StatusOcorrencia atual;
      try {
        atual =
            (await ref.read(reparaRepositoryProvider).acompanhamento(codigo))
                .statusOcorrencia;
      } on ReparaFailure catch (falha) {
        if (falha.ehNaoEncontrado ||
            falha.ehLimiteExcedido ||
            falha.ehAcessoNegado ||
            falha.ehRequisicaoInvalida) {
          return;
        }
        continue;
      } catch (error, stackTrace) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stackTrace,
            library: 'repara demands',
            context: ErrorDescription(
              'while waiting for a submitted report to be processed',
            ),
          ),
        );
        return;
      }
      if (!vigente()) return;
      if (_pendente(atual)) continue;
      await _atualizarSemPiscar();
      return;
    }
  }

  /// O matching ainda não decidiu. Um status desconhecido no `201` também
  /// conta (a tela de Protocolo o trata como "vamos verificar").
  static bool _pendente(StatusOcorrencia status) => switch (status) {
    StatusOcorrencia.recebida ||
    StatusOcorrencia.processando ||
    StatusOcorrencia.desconhecido => true,
    StatusOcorrencia.associada ||
    StatusOcorrencia.novaDemanda ||
    StatusOcorrencia.emRevisao => false,
  };

  /// Recarrega sem passar por [NearbyDemandsLoading]: os pinos atuais ficam
  /// na tela até a resposta chegar. A seleção é mantida se a demanda continua
  /// visível. Uma falha não troca dados na tela por erro (é uma atualização
  /// em segundo plano).
  Future<void> _atualizarSemPiscar() async {
    final result = await _load();
    if (!ref.mounted) return;
    final atual = state.value;
    if (result is NearbyDemandsError &&
        (atual is NearbyDemandsSuccess || atual is NearbyDemandsEmpty)) {
      return;
    }
    state = AsyncData(_manterSelecao(atual, result));
  }

  /// [depois] com a seleção de [antes], se a demanda selecionada continua
  /// visível e [depois] não trouxe outra (ex.: uma seleção pendente).
  static NearbyDemandsState _manterSelecao(
    NearbyDemandsState? antes,
    NearbyDemandsState depois,
  ) {
    if (antes is! NearbyDemandsSuccess || depois is! NearbyDemandsSuccess) {
      return depois;
    }
    final id = antes.selectedId;
    if (id == null ||
        depois.selectedId != null ||
        !depois.visiveis.any((d) => d.id == id)) {
      return depois;
    }
    return NearbyDemandsSuccess(
      demands: depois.demands,
      selectedId: id,
      categoriaFiltroId: depois.categoriaFiltroId,
    );
  }

  /// Seleciona uma demanda pelo [id] sem recarregar os dados.
  ///
  /// Só tem efeito quando o estado atual é [NearbyDemandsSuccess] e [id] é de
  /// uma demanda carregada (um id desconhecido é ignorado, sem seleção
  /// pendurada). Se a demanda não passa no filtro de categoria ativo, o filtro
  /// volta para "Todas" para o pino ser desenhado e focado.
  void selectDemanda(String id) {
    final current = state.value;
    if (current is! NearbyDemandsSuccess) return;
    DemandaProxima? alvo;
    for (final d in current.demands) {
      if (d.id == id) alvo = d;
    }
    if (alvo == null) return;
    final filtro = current.categoriaFiltroId;
    final visivel = filtro == null || alvo.categoria.id == filtro;
    if (!visivel) _categoriaFiltroId = null;
    state = AsyncData(
      NearbyDemandsSuccess(
        demands: current.demands,
        selectedId: id,
        categoriaFiltroId: visivel ? filtro : null,
      ),
    );
  }

  /// "Ver no mapa" do acompanhamento (AC-10): seleciona a demanda [id].
  ///
  /// Carregada: igual a [selectDemanda]. Sem ela e com o mapa sem a posição
  /// do usuário ([MapSemLocalizacao] ou [MapNoLugar]): busca a posição da
  /// demanda (`demandaDetalhe`), abre o mapa nesse lugar
  /// (`MapOriginController.escolherLugar`) e a seleciona quando as demandas
  /// de lá chegarem. Com a posição do usuário nada muda (o mapa só é aberto).
  /// Falha ao buscar a demanda: o mapa fica como está (erro inesperado vai
  /// para [FlutterError.reportError], sem coordenada).
  Future<void> mostrarDemanda(String id) async {
    final current = state.value;
    if (current is NearbyDemandsSuccess &&
        current.demands.any((d) => d.id == id)) {
      selectDemanda(id);
      return;
    }
    final origem = ref.read(mapOriginControllerProvider);
    if (origem is! MapSemLocalizacao && origem is! MapNoLugar) return;
    final Coordenada posicao;
    try {
      posicao = (await ref.read(reparaRepositoryProvider).demandaDetalhe(id))
          .posicao;
    } on ReparaFailure {
      return;
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'repara demands',
          context: ErrorDescription('while opening a demand on the map'),
        ),
      );
      return;
    }
    if (!ref.mounted) return;
    final antes = _alvoDe(ref.read(mapOriginControllerProvider));
    _selecaoPendente = id;
    ref.read(mapOriginControllerProvider.notifier).escolherLugar(posicao);
    if (_alvoDe(ref.read(mapOriginControllerProvider)) == antes) {
      // Mesma origem: nada recarrega. Com o carregamento desse lugar ainda
      // em andamento, a seleção fica pendente e é aplicada quando ele
      // terminar; senão, seleciona no que já está carregado.
      final agora = state;
      if (agora.isLoading || agora.value is NearbyDemandsLoading) return;
      _selecaoPendente = null;
      selectDemanda(id);
    }
  }

  /// Limpa a seleção (fechar a ficha da demanda), mantendo dados e filtro.
  ///
  /// Só tem efeito com uma seleção ativa em [NearbyDemandsSuccess].
  void limparSelecao() {
    final current = state.value;
    if (current is! NearbyDemandsSuccess || current.selectedId == null) return;
    state = AsyncData(
      NearbyDemandsSuccess(
        demands: current.demands,
        categoriaFiltroId: current.categoriaFiltroId,
      ),
    );
  }

  /// Filtra por categoria (`Categoria.id`; nulo = todas), sem novo pedido ao
  /// repositório (AC-8). A escolha vale também para os próximos carregamentos.
  /// A seleção some se a demanda selecionada sair do filtro.
  void selecionarCategoria(int? categoriaId) {
    _categoriaFiltroId = categoriaId;
    final current = state.value;
    if (current is! NearbyDemandsSuccess) return;
    final novo = NearbyDemandsSuccess(
      demands: current.demands,
      categoriaFiltroId: categoriaId,
    );
    final selecionada = current.selectedId;
    final continuaVisivel =
        selecionada != null && novo.visiveis.any((d) => d.id == selecionada);
    state = AsyncData(
      continuaVisivel
          ? NearbyDemandsSuccess(
              demands: current.demands,
              selectedId: selecionada,
              categoriaFiltroId: categoriaId,
            )
          : novo,
    );
  }

  Future<NearbyDemandsState> _load() {
    final generation = ++_generation;
    return _latest = _settle(generation, _fetch());
  }

  Future<NearbyDemandsState> _settle(
    int generation,
    Future<NearbyDemandsState> request,
  ) async {
    final result = await request;
    if (generation != _generation) return _latest;
    return _aplicarSelecaoPendente(result);
  }

  /// Seleciona a demanda pendente de [mostrarDemanda] no resultado do
  /// carregamento mais novo (o filtro volta para "Todas" se a esconderia).
  NearbyDemandsState _aplicarSelecaoPendente(NearbyDemandsState result) {
    final id = _selecaoPendente;
    if (id == null || result is NearbyDemandsLoading) return result;
    _selecaoPendente = null;
    if (result is! NearbyDemandsSuccess) return result;
    DemandaProxima? alvo;
    for (final d in result.demands) {
      if (d.id == id) alvo = d;
    }
    if (alvo == null) return result;
    final filtro = result.categoriaFiltroId;
    final visivel = filtro == null || alvo.categoria.id == filtro;
    if (!visivel) _categoriaFiltroId = null;
    return NearbyDemandsSuccess(
      demands: result.demands,
      selectedId: id,
      categoriaFiltroId: visivel ? filtro : null,
    );
  }

  /// Centro e raio das demandas para a origem [origem]; `null` enquanto a
  /// primeira leitura não chegou ou sem localização (sem pedido).
  static ({Coordenada centro, double raioMetros})? _alvoDe(
    MapOriginState origem,
  ) => switch (origem) {
    MapAguardandoLocalizacao() => null,
    MapNoUsuario(:final origem) => (
      centro: origem,
      raioMetros: kRaioDemandasMetros,
    ),
    MapNoLugar(:final centro) => (
      centro: centro,
      raioMetros: kRaioDemandasMetros,
    ),
    MapSemLocalizacao() => null,
  };

  Future<NearbyDemandsState> _fetch() async {
    final repository = ref.read(reparaRepositoryProvider);
    final alvo = _alvoDe(ref.read(mapOriginControllerProvider));
    if (alvo == null) {
      // Aguardando a localização ou sem localização: sem chamar o
      // repositório.
      return const NearbyDemandsLoading();
    }

    try {
      final demands = await repository.demandasProximas(
        centro: alvo.centro,
        raioMetros: alvo.raioMetros,
      );

      // AC-4: o mapa só mostra demandas não encerradas.
      final naoEncerradas = List<DemandaProxima>.unmodifiable(
        demands.where(
          (d) =>
              d.status == StatusDemanda.aberta ||
              d.status == StatusDemanda.emAndamento,
        ),
      );
      return naoEncerradas.isEmpty
          ? const NearbyDemandsEmpty()
          : NearbyDemandsSuccess(
              demands: naoEncerradas,
              categoriaFiltroId: _categoriaFiltroId,
            );
    } on ReparaFailure catch (failure) {
      return NearbyDemandsError(failure: failure);
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'repara demands',
          context: ErrorDescription('while loading nearby demands'),
        ),
      );
      return const NearbyDemandsError(
        failure: ReparaFailure.desconhecida(
          message: 'Ocorreu um erro inesperado. Tente novamente.',
        ),
      );
    }
  }
}
