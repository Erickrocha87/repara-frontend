import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:repara/core/api/api_providers.dart';
import 'package:repara/core/config/app_config.dart';
import 'package:repara/core/config/app_config_providers.dart';
import 'package:repara/core/session/session_providers.dart';
import 'package:repara/core/session/session_store.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/data/http/http_repara_repository.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';

import '../../../core/session/session_test_support.dart';

ProviderContainer _container(AppConfig config) {
  final container = ProviderContainer(
    overrides: [
      appConfigProvider.overrideWithValue(config),
      httpClientProvider.overrideWithValue(
        MockClient((_) async => erroResposta(500, null)),
      ),
      sessionStoreProvider.overrideWithValue(InMemorySessionStore()),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  group('reparaRepositoryProvider', () {
    test('modo mock usa o MockReparaRepository', () {
      final container = _container(
        const AppConfig(mockMode: true, mockScenario: MockScenario.success),
      );
      expect(
        container.read(reparaRepositoryProvider),
        isA<MockReparaRepository>(),
      );
    });

    test('fora do modo mock usa o HttpReparaRepository', () {
      final container = _container(
        AppConfig(
          mockMode: false,
          mockScenario: MockScenario.success,
          apiBaseUrl: kBaseTeste,
        ),
      );
      final repo = container.read(reparaRepositoryProvider);
      expect(repo, isA<HttpReparaRepository>());
      expect(repo, isNot(isA<MockReparaRepository>()));
    });
  });
}
