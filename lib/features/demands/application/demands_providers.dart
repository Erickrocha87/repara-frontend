import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repara/core/config/app_config.dart';
import 'package:repara/core/config/app_config_providers.dart';
import 'package:repara/core/session/session_providers.dart';
import 'package:repara/features/demands/application/nearby_demands_controller.dart';
import 'package:repara/features/demands/application/nearby_demands_state.dart';
import 'package:repara/features/demands/data/http/http_repara_repository.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/demanda_detalhe.dart';
import 'package:repara/features/demands/domain/repositories/repara_repository.dart';

/// Provider que expõe o [MockScenario] derivado do [AppConfig].
final mockScenarioProvider = Provider<MockScenario>((ref) {
  return ref.watch(appConfigProvider).mockScenario;
});

/// Provider que cria o [ReparaRepository].
///
/// Em modo mock (`mockMode`), o [MockReparaRepository] com o [MockScenario]
/// ativo (ADR-001). Fora do modo mock, o [HttpReparaRepository]: dados mock
/// nunca aparecem como reais.
final reparaRepositoryProvider = Provider<ReparaRepository>((ref) {
  if (!ref.watch(appConfigProvider).mockMode) {
    return HttpReparaRepository(
      cliente: ref.watch(authenticatedClientProvider),
    );
  }
  final scenario = ref.watch(mockScenarioProvider);
  return MockReparaRepository(scenario: scenario);
});

/// Categorias de ocorrência (tela Detalhes do fluxo de registro).
///
/// `autoDispose`: cada abertura da tela busca de novo, e "Tentar novamente"
/// basta invalidar o provider. Falhas chegam como `ReparaFailure`.
///
/// `retry` nulo: o Riverpod 3 repetiria sozinho, com espera crescente, e a UI
/// ficaria em "carregando" em vez de mostrar o erro com "Tentar novamente"
/// (Detalhes e seletor de categoria tratam o erro na tela).
final categoriasProvider = FutureProvider.autoDispose<List<Categoria>>((ref) {
  return ref.watch(reparaRepositoryProvider).categorias();
}, retry: (_, _) => null);

/// Detalhe de uma demanda (ficha do mapa), por id.
///
/// `autoDispose`: cada abertura da ficha busca de novo; "Tentar novamente"
/// invalida o provider. `retry` nulo pelo mesmo motivo de [categoriasProvider].
final demandaDetalheProvider = FutureProvider.autoDispose
    .family<DemandaDetalhe, String>((ref, id) {
      return ref.watch(reparaRepositoryProvider).demandaDetalhe(id);
    }, retry: (_, _) => null);

/// Provider do controller de demandas próximas.
final nearbyDemandsControllerProvider =
    AsyncNotifierProvider<NearbyDemandsController, NearbyDemandsState>(
      NearbyDemandsController.new,
    );
