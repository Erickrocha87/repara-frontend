import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/application/nearby_demands_state.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/data/mock/mock_scenario.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';

ProviderContainer _makeContainer(MockScenario scenario) {
  return ProviderContainer(
    overrides: [
      reparaRepositoryProvider.overrideWithValue(
        MockReparaRepository(scenario: scenario, defaultDelay: Duration.zero),
      ),
    ],
  );
}

/// Aguarda o controller completar seu estado final após build() + microtask.
Future<NearbyDemandsState?> _waitForState(ProviderContainer container) async {
  // Inicia a leitura do provider (dispara build).
  container.read(nearbyDemandsControllerProvider);
  // Aguarda microtask de _fetchDemands completar.
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
  return container.read(nearbyDemandsControllerProvider).value;
}

void main() {
  group('NearbyDemandsController', () {
    test('load → success: NearbyDemandsSuccess com 12 demandas', () async {
      final container = _makeContainer(MockScenario.success);
      addTearDown(container.dispose);

      final state = await _waitForState(container);
      expect(state, isA<NearbyDemandsSuccess>());
      expect((state! as NearbyDemandsSuccess).demands, hasLength(12));
      expect((state as NearbyDemandsSuccess).selectedId, isNull);
    });

    test('load → empty: NearbyDemandsEmpty', () async {
      final container = _makeContainer(MockScenario.empty);
      addTearDown(container.dispose);

      final state = await _waitForState(container);
      expect(state, isA<NearbyDemandsEmpty>());
    });

    test('load → error: NearbyDemandsError com ReparaFailure', () async {
      final container = _makeContainer(MockScenario.error);
      addTearDown(container.dispose);

      final state = await _waitForState(container);
      expect(state, isA<NearbyDemandsError>());
      expect((state! as NearbyDemandsError).failure, isA<ReparaFailure>());
    });

    test(
      'ReparaFailure preservada — mensagem não vazia, sem stack trace',
      () async {
        final container = _makeContainer(MockScenario.error);
        addTearDown(container.dispose);

        final state = await _waitForState(container);
        final failure = (state! as NearbyDemandsError).failure;
        expect(failure.message, isNotEmpty);
        expect(failure.message, isNot(contains('#0')));
      },
    );

    test('selectDemanda — atualiza selectedId sem recarregar dados', () async {
      final container = _makeContainer(MockScenario.success);
      addTearDown(container.dispose);

      await _waitForState(container);

      container
          .read(nearbyDemandsControllerProvider.notifier)
          .selectDemanda('d-001');

      final state = container.read(nearbyDemandsControllerProvider).value;
      expect(state, isA<NearbyDemandsSuccess>());
      expect((state! as NearbyDemandsSuccess).selectedId, 'd-001');
      expect((state as NearbyDemandsSuccess).demands, hasLength(12));
    });

    test('selectDemanda — sem efeito em estado Empty', () async {
      final container = _makeContainer(MockScenario.empty);
      addTearDown(container.dispose);

      await _waitForState(container);

      container
          .read(nearbyDemandsControllerProvider.notifier)
          .selectDemanda('d-001');

      final state = container.read(nearbyDemandsControllerProvider).value;
      expect(state, isA<NearbyDemandsEmpty>());
    });

    test('reload — recarrega e retorna para Success', () async {
      final container = _makeContainer(MockScenario.success);
      addTearDown(container.dispose);

      await _waitForState(container);

      await container.read(nearbyDemandsControllerProvider.notifier).reload();

      final state = container.read(nearbyDemandsControllerProvider).value;
      expect(state, isA<NearbyDemandsSuccess>());
    });

    test('selectedId é limpo após reload', () async {
      final container = _makeContainer(MockScenario.success);
      addTearDown(container.dispose);

      await _waitForState(container);

      // Seleciona uma demanda
      container
          .read(nearbyDemandsControllerProvider.notifier)
          .selectDemanda('d-001');

      // Recarrega
      await container.read(nearbyDemandsControllerProvider.notifier).reload();

      final state = container.read(nearbyDemandsControllerProvider).value;
      // Após reload, novo NearbyDemandsSuccess sem selectedId
      expect(state, isA<NearbyDemandsSuccess>());
      expect((state! as NearbyDemandsSuccess).selectedId, isNull);
    });
  });
}
