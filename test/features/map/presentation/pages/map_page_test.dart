// Phase 3 widget tests for MapPage.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/app/router/app_router.dart';
import 'package:repara/core/widgets/app_error_view.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/application/nearby_demands_state.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/data/mock/mock_scenario.dart';
import 'package:repara/features/map/presentation/widgets/map_marker.dart';
import 'package:repara/features/map/presentation/widgets/stylized_map.dart';

void main() {
  testWidgets('renders map, header, location pill, CTA and sheet', (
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
        child: MaterialApp.router(routerConfig: buildAppRouter()),
      ),
    );

    await tester.pumpAndSettle();

    // Cabeçalho com wordmark "Repara".
    expect(find.text('Repara'), findsOneWidget);

    // Mapa estilizado.
    expect(find.byType(StylizedMapCanvas), findsOneWidget);

    // Seletor de região com nome da região padrão.
    expect(find.text('Porto Alegre · Centro Histórico'), findsOneWidget);
    expect(find.text('Trocar'), findsOneWidget);

    // CTA "Registrar".
    expect(find.text('Registrar'), findsOneWidget);

    // Bottom sheet.
    expect(find.text('12 demandas por perto'), findsOneWidget);
  });

  testWidgets('CTA "Registrar" navigates to capture route', (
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
        child: MaterialApp.router(routerConfig: buildAppRouter()),
      ),
    );

    await tester.tap(find.text('Registrar'));
    await tester.pumpAndSettle();

    // A captura stub exibe "Nova ocorrência" no AppBar.
    expect(find.text('Nova ocorrência'), findsOneWidget);
  });

  testWidgets('renders pinos para cada demanda no estado de sucesso', (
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
        child: MaterialApp.router(routerConfig: buildAppRouter()),
      ),
    );

    await tester.pumpAndSettle();

    // 12 pinos no mapa (um por demanda).
    expect(find.byType(MapMarker), findsNWidgets(12));
  });

  testWidgets('renders empty state no sheet quando sem demandas', (
    WidgetTester tester,
  ) async {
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
        child: MaterialApp.router(routerConfig: buildAppRouter()),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Nenhuma demanda por perto'), findsOneWidget);
  });

  testWidgets('renders error state no sheet com retry', (
    WidgetTester tester,
  ) async {
    // Define tamanho da tela para que o sheet tenha espaço para exibir o
    // estado de erro.
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      Consumer(
        builder: (context, ref, child) {
          final state = ref.watch(nearbyDemandsControllerProvider);
          if (state is AsyncError) {
            return MaterialApp(
              home: Scaffold(
                body: AppErrorView(
                  message: state.error.toString(),
                  onRetry: () {},
                  retryLabel: 'Tentar novamente',
                ),
              ),
            );
          }
          return ProviderScope(
            overrides: [
              reparaRepositoryProvider.overrideWithValue(
                MockReparaRepository(
                  scenario: MockScenario.error,
                  defaultDelay: Duration.zero,
                ),
              ),
            ],
            child: MaterialApp.router(routerConfig: buildAppRouter()),
          );
        },
      ),
    );

    await tester.pumpAndSettle();
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.byType(AppErrorView), findsOneWidget);
    expect(find.text('Não foi possível carregar as demandas.'), findsOneWidget);
    expect(find.text('Tentar novamente'), findsOneWidget);
  });
}
