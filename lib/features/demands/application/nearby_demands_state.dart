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
final class NearbyDemandsSuccess extends NearbyDemandsState {
  const NearbyDemandsSuccess({required this.demands, this.selectedId});

  final List<DemandaProxima> demands;
  final String? selectedId;
}

/// Estado de lista vazia — nenhuma demanda encontrada na região.
final class NearbyDemandsEmpty extends NearbyDemandsState {
  const NearbyDemandsEmpty();
}

/// Estado de erro com a falha tipada preservada para exibição ao usuário.
final class NearbyDemandsError extends NearbyDemandsState {
  const NearbyDemandsError({required this.failure});

  final ReparaFailure failure;
}
