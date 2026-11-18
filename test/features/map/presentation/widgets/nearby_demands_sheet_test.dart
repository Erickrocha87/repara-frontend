// Phase 3 widget tests for NearbyDemandsSheet.
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/core/widgets/app_empty_view.dart';
import 'package:repara/core/widgets/app_error_view.dart';
import 'package:repara/core/widgets/app_skeleton.dart';
import 'package:repara/core/widgets/demo_badge.dart';
import 'package:repara/core/widgets/primary_button.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/data/mock/mock_scenario.dart';
import 'package:repara/features/map/presentation/widgets/demand_card.dart';
import 'package:repara/features/map/presentation/widgets/nearby_demands_sheet.dart';

import '../../../../helpers/map_overrides.dart';
import '../../../../helpers/test_screen.dart';

void main() {
  testWidgets('renders loading then 12 demand cards on success', (
    WidgetTester tester,
  ) async {
    // A lista pré-constrói todos os cards, mesmo fora da área visível.
    useTestScreen(tester);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          origemDeTeste(),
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
              onRegister: () {},
            ),
          ),
        ),
      ),
    );

    // Aguarda o microtask do controller completar.
    await tester.pumpAndSettle();

    expect(find.byType(DemandCard, skipOffstage: false), findsNWidgets(12));
    expect(find.text('12 demandas por perto'), findsOneWidget);
  });

  testWidgets('o cabeçalho tem o selo Demonstração (AC-15)', (
    WidgetTester tester,
  ) async {
    useTestScreen(tester);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          origemDeTeste(),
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
              onRegister: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(NearbyDemandsSheet),
        matching: find.byType(DemoBadge),
      ),
      findsOneWidget,
    );
    expect(find.text('Demonstração'), findsOneWidget);
  });

  testWidgets(
    'loading com MockScenario.slow mostra skeleton antes do sucesso',
    (WidgetTester tester) async {
      useTestScreen(tester);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            origemDeTeste(),
            reparaRepositoryProvider.overrideWithValue(
              MockReparaRepository(
                scenario: MockScenario.slow,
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
                onRegister: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(AppSkeleton), findsWidgets);
      expect(find.byType(DemandCard), findsNothing);

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(find.byType(AppSkeleton), findsNothing);
      expect(find.byType(DemandCard, skipOffstage: false), findsNWidgets(12));
    },
  );

  testWidgets('sheet has surface fill, top-only radius and sheet shadow', (
    WidgetTester tester,
  ) async {
    useTestScreen(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          origemDeTeste(),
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
              onRegister: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final decoration =
        tester
                .widget<DecoratedBox>(find.byKey(NearbyDemandsSheet.surfaceKey))
                .decoration
            as BoxDecoration;
    expect(decoration.color, ReparaColors.surface);
    expect(
      decoration.borderRadius,
      const BorderRadius.vertical(top: Radius.circular(ReparaRadii.xl)),
    );
    expect(decoration.boxShadow, ReparaShadows.sheet);
  });

  testWidgets('renders empty state', (WidgetTester tester) async {
    useTestScreen(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          origemDeTeste(),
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
              onRegister: () {},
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
    useTestScreen(tester);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          origemDeTeste(),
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
              onRegister: () {},
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.byType(AppErrorView), findsOneWidget);
    expect(find.text('Não foi possível carregar as demandas.'), findsOneWidget);
    expect(
      find.text(
        'Não foi possível carregar as demandas próximas. '
        'Verifique sua conexão e tente novamente.',
      ),
      findsOneWidget,
    );
    expect(find.text('Tentar novamente'), findsOneWidget);
    expect(find.textContaining('ReparaFailure'), findsNothing);
    expect(find.textContaining('Exception'), findsNothing);
  });

  testWidgets('error retry button invokes onRetry', (
    WidgetTester tester,
  ) async {
    useTestScreen(tester);

    var retries = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          origemDeTeste(),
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
              onRetry: () => retries++,
              onRegister: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tentar novamente'));
    await tester.pump();

    expect(retries, 1);
  });

  testWidgets('empty state CTA is enabled and invokes onRegister', (
    WidgetTester tester,
  ) async {
    useTestScreen(tester);

    var registers = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          origemDeTeste(),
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
              onRegister: () => registers++,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    const cta = ValueKey('empty-register-cta');
    expect(tester.widget<PrimaryButton>(find.byKey(cta)).onPressed, isNotNull);

    await tester.tap(find.byKey(cta));
    await tester.pump();

    expect(registers, 1);
  });

  testWidgets('toggle expanded switches header text', (
    WidgetTester tester,
  ) async {
    useTestScreen(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          origemDeTeste(),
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
              onRegister: () {},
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
          origemDeTeste(),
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
              onRegister: () {},
            ),
          ),
        ),
      ),
    );

    expect(find.text('Ver menos'), findsOneWidget);
    expect(find.text('Ver lista'), findsNothing);
  });

  group('handle', () {
    Future<void> pumpSheet(
      WidgetTester tester, {
      required bool isExpanded,
      required VoidCallback onToggle,
    }) {
      useTestScreen(tester);
      return tester.pumpWidget(
        ProviderScope(
          overrides: [
            origemDeTeste(),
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
                isExpanded: isExpanded,
                onToggleExpanded: onToggle,
                onDemandTap: (_) {},
                onRetry: () {},
                onRegister: () {},
              ),
            ),
          ),
        ),
      );
    }

    const handle = ValueKey('sheet-handle');

    testWidgets('has a touch target of at least 48 dp', (tester) async {
      await pumpSheet(tester, isExpanded: false, onToggle: () {});
      await tester.pumpAndSettle();

      final size = tester.getSize(find.byKey(handle));
      expect(size.height, greaterThanOrEqualTo(48));
      expect(size.width, greaterThanOrEqualTo(48));
    });

    testWidgets('dragging up while collapsed requests expansion', (
      tester,
    ) async {
      var toggles = 0;
      await pumpSheet(tester, isExpanded: false, onToggle: () => toggles++);
      await tester.pumpAndSettle();

      await tester.drag(find.byKey(handle), const Offset(0, -80));
      await tester.pumpAndSettle();

      expect(toggles, 1);
    });

    testWidgets('dragging down while expanded requests collapse', (
      tester,
    ) async {
      var toggles = 0;
      await pumpSheet(tester, isExpanded: true, onToggle: () => toggles++);
      await tester.pumpAndSettle();

      await tester.drag(find.byKey(handle), const Offset(0, 80));
      await tester.pumpAndSettle();

      expect(toggles, 1);
    });

    testWidgets('dragging in the already reached direction does nothing', (
      tester,
    ) async {
      var toggles = 0;
      await pumpSheet(tester, isExpanded: false, onToggle: () => toggles++);
      await tester.pumpAndSettle();
      await tester.drag(find.byKey(handle), const Offset(0, 80));
      await tester.pumpAndSettle();

      await pumpSheet(tester, isExpanded: true, onToggle: () => toggles++);
      await tester.pumpAndSettle();
      await tester.drag(find.byKey(handle), const Offset(0, -80));
      await tester.pumpAndSettle();

      expect(toggles, 0);
    });

    testWidgets('exposes an accessible button that toggles the sheet', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      var toggles = 0;
      await pumpSheet(tester, isExpanded: false, onToggle: () => toggles++);
      await tester.pumpAndSettle();

      final node = tester.getSemantics(find.byKey(handle));
      expect(node.label, 'Expandir lista de demandas');
      expect(node.flagsCollection.isButton, isTrue);
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);

      tester.semantics.tap(
        find.semantics.byLabel('Expandir lista de demandas'),
      );
      await tester.pump();
      expect(toggles, 1);

      await pumpSheet(tester, isExpanded: true, onToggle: () {});
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.byKey(handle)).label,
        'Recolher lista de demandas',
      );
      semantics.dispose();
    });
  });

  testWidgets('card tap calls onDemandTap', (WidgetTester tester) async {
    String? tappedId;
    useTestScreen(tester);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          origemDeTeste(),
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
              onRegister: () {},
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
