import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/application/nearby_demands_state.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';

/// Controller assíncrono para demandas próximas.
///
/// [build] aguarda o carregamento das demandas diretamente. Se o repositório
/// lançar uma exceção, o [AsyncNotifier] converte em [AsyncError].
///
/// Regras de erro:
/// - [ReparaFailure] → mapeada para [NearbyDemandsError] via [AsyncError].
/// - [Exception] genérica → convertida para [ReparaFailure.desconhecida]
///   com stack trace preservado; nunca engolida silenciosamente.
class NearbyDemandsController extends AsyncNotifier<NearbyDemandsState> {
  @override
  Future<NearbyDemandsState> build() async {
    final region = ref.read(selectedRegionProvider);
    final repository = ref.read(reparaRepositoryProvider);
    final centro = region.centro;
    final raio = region.raioMetros;

    try {
      final demands = await repository.demandasProximas(
        centro: centro,
        raioMetros: raio,
      );

      return demands.isEmpty
          ? const NearbyDemandsEmpty()
          : NearbyDemandsSuccess(demands: demands);
    } on ReparaFailure catch (failure) {
      return NearbyDemandsError(failure: failure);
    } catch (e) {
      return NearbyDemandsError(
        failure: ReparaFailure.desconhecida(
          message: 'Ocorreu um erro inesperado. Tente novamente.',
        ),
      );
    }
  }

  Future<void> reload() async {
    final region = ref.read(selectedRegionProvider);
    final repository = ref.read(reparaRepositoryProvider);
    final centro = region.centro;
    final raio = region.raioMetros;

    state = const AsyncData(NearbyDemandsLoading());

    try {
      final demands = await repository.demandasProximas(
        centro: centro,
        raioMetros: raio,
      );

      state = AsyncData(
        demands.isEmpty
            ? const NearbyDemandsEmpty()
            : NearbyDemandsSuccess(demands: demands),
      );
    } on ReparaFailure catch (failure) {
      state = AsyncData(NearbyDemandsError(failure: failure));
    } catch (e) {
      state = const AsyncData(
        NearbyDemandsError(
          failure: ReparaFailure.desconhecida(
            message: 'Ocorreu um erro inesperado. Tente novamente.',
          ),
        ),
      );
    }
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
}
