import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';

/// Estado selado do controller de demandas próximas.
///
/// Implementado como sealed class manual — sem dependência de freezed.
sealed class NearbyDemandsState {
  const NearbyDemandsState();
}

/// Estado de carregamento inicial ou recarregamento em progresso.
final class NearbyDemandsLoading extends NearbyDemandsState {
  const NearbyDemandsLoading();
}

/// Estado de sucesso com a lista de demandas e seleção opcional.
///
/// [demands] são as demandas não encerradas (ABERTA e EM_ANDAMENTO, AC-4) da
/// região, sem filtro de categoria. [visiveis] aplica o filtro de categoria
/// ([categoriaFiltroId], seleção única; nulo = todas, AC-8) e é o que o mapa
/// desenha.
final class NearbyDemandsSuccess extends NearbyDemandsState {
  const NearbyDemandsSuccess({
    required this.demands,
    this.selectedId,
    this.categoriaFiltroId,
  });

  final List<DemandaProxima> demands;
  final String? selectedId;

  /// `Categoria.id` do filtro ativo; nulo = todas as categorias.
  final int? categoriaFiltroId;

  /// Demandas que passam no filtro de categoria.
  List<DemandaProxima> get visiveis {
    final id = categoriaFiltroId;
    if (id == null) return demands;
    return List.unmodifiable(demands.where((d) => d.categoria.id == id));
  }

  /// Há demandas na região, mas nenhuma na categoria filtrada ("Nenhuma
  /// demanda de CATEGORIA por perto"). Diferente de [NearbyDemandsEmpty],
  /// que é "nenhuma demanda na região".
  bool get semDemandaNaCategoria =>
      categoriaFiltroId != null && visiveis.isEmpty;
}

/// Estado de lista vazia — nenhuma demanda não encerrada na região.
final class NearbyDemandsEmpty extends NearbyDemandsState {
  const NearbyDemandsEmpty();
}

/// Estado de erro com a falha tipada preservada para exibição ao usuário.
final class NearbyDemandsError extends NearbyDemandsState {
  const NearbyDemandsError({required this.failure});

  final ReparaFailure failure;
}
