// Phase 3 widget tests for NearbyDemandsSheet.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/core/widgets/app_empty_view.dart';
import 'package:repara/core/widgets/app_error_view.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/data/mock/mock_scenario.dart';
import 'package:repara/features/map/presentation/widgets/demand_card.dart';
import 'package:repara/features/map/presentation/widgets/nearby_demands_sheet.dart';

void main() {
  testWidgets('renders loading then 12 demand cards on success', (
    WidgetTester tester,
  ) async {
    // Define o tamanho da tela e envolve em MediaQuery para que o ListView
    // dentro do sheet tenha espaço para renderizar todos os 12 cards.
    tester.view.physicalSize = const Size(390, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(390, 2000)),
        child: ProviderScope(
          overrides: [
            reparaRepositoryProvider.overrideWithValue(
              MockReparaRepository(
                scenario: MockScenario.success,
                defaultDelay: Duration.zero,
              ),
            ),
          ],
          child: MaterialApp(
            theme: ThemeData.light(),
            home: Scaffold(
              body: NearbyDemandsSheet(
                isExpanded: true,
                onToggleExpanded: () {},
                onDemandTap: (_) {},
                onRetry: () {},
              ),
            ),
          ),
        ),
      ),
    );

    // Aguarda o microtask do controller completar.
    await tester.pumpAndSettle();

    expect(find.byType(DemandCard), findsNWidgets(12));
    expect(find.text('12 demandas por perto'), findsOneWidget);
  });

  testWidgets('renders empty state', (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          reparaRepositoryProvider.overrideWithValue(
            MockReparaRepository(
              scenario: MockScenario.empty,
              defaultDelay: Duration.zero,
            ),
          ),
        ],
        child: MaterialApp(
          theme: ThemeData.light(),
          home: Scaffold(
            body: NearbyDemandsSheet(
              isExpanded: true,
              onToggleExpanded: () {},
              onDemandTap: (_) {},
              onRetry: () {},
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.byType(AppEmptyView), findsOneWidget);
    expect(find.text('Nenhuma demanda por perto'), findsOneWidget);
  });

  testWidgets('renders error state with retry button', (
    WidgetTester tester,
  ) async {
    // Define tamanho da tela para que o sheet tenha espaço para exibir o
    // estado de erro.
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          reparaRepositoryProvider.overrideWithValue(
            MockReparaRepository(
              scenario: MockScenario.error,
              defaultDelay: Duration.zero,
            ),
          ),
        ],
        child: MaterialApp(
          theme: ThemeData.light(),
          home: Scaffold(
            body: NearbyDemandsSheet(
              isExpanded: true,
              onToggleExpanded: () {},
              onDemandTap: (_) {},
              onRetry: () {},
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.byType(AppErrorView), findsOneWidget);
    expect(find.text('Não foi possível carregar as demandas.'), findsOneWidget);
    expect(find.text('Tentar novamente'), findsOneWidget);
  });

  testWidgets('toggle expanded switches header text', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          reparaRepositoryProvider.overrideWithValue(
            MockReparaRepository(
              scenario: MockScenario.success,
              defaultDelay: Duration.zero,
            ),
          ),
        ],
        child: MaterialApp(
          theme: ThemeData.light(),
          home: Scaffold(
            body: NearbyDemandsSheet(
              isExpanded: false,
              onToggleExpanded: () {},
              onDemandTap: (_) {},
              onRetry: () {},
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Ver lista'), findsOneWidget);
    expect(find.text('Ver menos'), findsNothing);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          reparaRepositoryProvider.overrideWithValue(
            MockReparaRepository(
              scenario: MockScenario.success,
              defaultDelay: Duration.zero,
            ),
          ),
        ],
        child: MaterialApp(
          theme: ThemeData.light(),
          home: Scaffold(
            body: NearbyDemandsSheet(
              isExpanded: true,
              onToggleExpanded: () {},
              onDemandTap: (_) {},
              onRetry: () {},
            ),
          ),
        ),
      ),
    );

    expect(find.text('Ver menos'), findsOneWidget);
    expect(find.text('Ver lista'), findsNothing);
  });

  testWidgets('card tap calls onDemandTap', (WidgetTester tester) async {
    String? tappedId;
    // Define o tamanho da tela para que o ListView tenha espaço para todos
    // os cards.
    tester.view.physicalSize = const Size(390, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(390, 2000)),
        child: ProviderScope(
          overrides: [
            reparaRepositoryProvider.overrideWithValue(
              MockReparaRepository(
                scenario: MockScenario.success,
                defaultDelay: Duration.zero,
              ),
            ),
          ],
          child: MaterialApp(
            theme: ThemeData.light(),
            home: Scaffold(
              body: NearbyDemandsSheet(
                isExpanded: true,
                onToggleExpanded: () {},
                onDemandTap: (demand) => tappedId = demand.id,
                onRetry: () {},
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    await tester.tap(find.byType(DemandCard).first);
    expect(tappedId, kFixturesDemandas.first.id);
  });
}
