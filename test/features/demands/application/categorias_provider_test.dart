import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/data/mock/mock_scenario.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';

void main() {
  ProviderContainer container(MockScenario scenario) {
    final c = ProviderContainer(
      overrides: [
        reparaRepositoryProvider.overrideWithValue(
          MockReparaRepository(scenario: scenario, defaultDelay: Duration.zero),
        ),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  group('categoriasProvider', () {
    test('sucesso devolve as categorias', () async {
      final c = container(MockScenario.success);
      expect(await c.read(categoriasProvider.future), isNotEmpty);
    });

    test('falha vira erro na primeira tentativa, sem retry automático (a UI '
        'mostra "Tentar novamente")', () async {
      final c = container(MockScenario.error);
      final sub = c.listen(categoriasProvider, (_, _) {});
      await expectLater(
        c.read(categoriasProvider.future),
        throwsA(isA<ReparaFailure>()),
      );
      expect(c.read(categoriasProvider), isA<AsyncError<Object?>>());
      sub.close();
    });
  });
}
