import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repara/core/config/app_config.dart';
import 'package:repara/features/demands/application/nearby_demands_controller.dart';
import 'package:repara/features/demands/application/nearby_demands_state.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/repositories/repara_repository.dart';

/// Provider que expõe o [MockScenario] derivado do [AppConfig] compilado.
///
/// Lido via [AppConfig.fromEnvironment] em vez de um provider de config
/// separado — a configuração é compile-time e imutável em runtime.
final mockScenarioProvider = Provider<MockScenario>((ref) {
  return AppConfig.fromEnvironment().mockScenario;
});

/// Provider que cria o [ReparaRepository] com o [MockScenario] ativo.
///
/// Recria automaticamente quando [mockScenarioProvider] muda. Hoje a única
/// implementação é a mock (ver ADR-001 em `docs/DECISIONS.md`).
final reparaRepositoryProvider = Provider<ReparaRepository>((ref) {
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

/// Provider do controller de demandas próximas.
final nearbyDemandsControllerProvider =
    AsyncNotifierProvider<NearbyDemandsController, NearbyDemandsState>(
      NearbyDemandsController.new,
    );
