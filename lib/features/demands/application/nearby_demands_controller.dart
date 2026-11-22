import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/application/nearby_demands_state.dart';
import 'package:repara/features/demands/data/mock/demo_layout.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/map/application/map_origin_controller.dart';
import 'package:repara/features/map/application/map_origin_state.dart';
import 'package:repara/features/map/domain/map_region.dart';

/// Controller assíncrono para demandas próximas.
///
/// [build] e [reload] usam o mesmo `_load`. [build] observa o centro e o raio
/// da origem do mapa ([mapOriginControllerProvider]), então mudar a origem
/// recarrega as demandas sem chamada manual de [reload]. Com a origem
/// aguardando a localização o estado é [NearbyDemandsLoading] e o repositório
/// não é chamado; em demonstração usa [regiaoDemonstracao].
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
    return generation == _generation ? result : _latest;
  }

  /// Centro e raio das demandas para a origem [origem]; `null` enquanto a
  /// primeira leitura não chegou.
  static ({Coordenada centro, double raioMetros})? _alvoDe(
    MapOriginState origem,
  ) => switch (origem) {
    MapAguardandoLocalizacao() => null,
    MapNoUsuario(:final origem) => (
      centro: origem,
      raioMetros: kRaioDemandasMetros,
    ),
    MapEmDemonstracao() => (
      centro: regiaoDemonstracao.centro,
      raioMetros: kRaioDemandasMetros,
    ),
  };

  Future<NearbyDemandsState> _fetch() async {
    final repository = ref.read(reparaRepositoryProvider);
    final alvo = _alvoDe(ref.read(mapOriginControllerProvider));
    if (alvo == null) {
      // Aguardando a localização: sem chamar o repositório.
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
