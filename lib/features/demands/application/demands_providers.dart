import 'dart:async';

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

/// Espera [Duration] e completa. Usada pelas consultas em intervalos do
/// [NearbyDemandsController.acompanharEnvio].
typedef Esperar = Future<void> Function(Duration duracao);

/// [Esperar] com `Timer`s cancelados quando o container é descartado (a
/// espera em curso nunca completa e a consulta para), para nenhuma espera
/// sobreviver ao app ou a um teste. Não observa nada: nunca é reconstruído, então
/// só o descarte do container cancela. Testes trocam por uma espera imediata.
final esperarProvider = Provider<Esperar>((ref) {
  final timers = <Timer>{};
  ref.onDispose(() {
    for (final timer in timers) {
      timer.cancel();
    }
    timers.clear();
  });
  return (duracao) {
    final pronto = Completer<void>();
    late final Timer timer;
    timer = Timer(duracao, () {
      timers.remove(timer);
      pronto.complete();
    });
    timers.add(timer);
    return pronto.future;
  };
});

/// Provider do controller de demandas próximas.
final nearbyDemandsControllerProvider =
    AsyncNotifierProvider<NearbyDemandsController, NearbyDemandsState>(
      NearbyDemandsController.new,
    );
