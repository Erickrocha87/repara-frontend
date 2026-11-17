import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/application/nearby_demands_state.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';

/// Controller assíncrono para demandas próximas.
///
/// [build] e [reload] usam o mesmo `_load`. [build] observa
/// [selectedRegionProvider], então trocar a região recarrega as demandas sem
/// chamada manual de [reload].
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

  @override
  Future<NearbyDemandsState> build() {
    // Observa a região para recarregar quando ela mudar.
    ref.watch(selectedRegionProvider);
    return _load();
  }

  /// Recarrega as demandas da região selecionada, passando por loading.
  Future<void> reload() async {
    state = const AsyncData(NearbyDemandsLoading());
    final result = await _load();
    if (!ref.mounted) return;
    state = AsyncData(result);
  }

  /// Seleciona uma demanda pelo [id] sem recarregar os dados.
  ///
  /// Só tem efeito quando o estado atual é [NearbyDemandsSuccess].
  void selectDemanda(String id) {
    final current = state.value;
    if (current is NearbyDemandsSuccess) {
      state = AsyncData(
        NearbyDemandsSuccess(demands: current.demands, selectedId: id),
      );
    }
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

  Future<NearbyDemandsState> _fetch() async {
    final region = ref.read(selectedRegionProvider);
    final repository = ref.read(reparaRepositoryProvider);

    try {
      final demands = await repository.demandasProximas(
        centro: region.centro,
        raioMetros: region.raioMetros,
      );

      return demands.isEmpty
          ? const NearbyDemandsEmpty()
          : NearbyDemandsSuccess(demands: demands);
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
