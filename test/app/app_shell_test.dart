// Testes do shell (T6, AC-6): bottom nav "Mapa" / "Meus protocolos", estado dos
// ramos preservado e fluxo de registro / detalhe de protocolo em tela cheia.
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/app/router/app_router.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/data/mock/mock_scenario.dart';
import 'package:repara/features/map/presentation/pages/map_page.dart';
import 'package:repara/features/map/presentation/widgets/demand_card.dart';
import 'package:repara/features/map/presentation/widgets/map_marker.dart';
import 'package:repara/features/map/presentation/widgets/nearby_demands_sheet.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';
import 'package:repara/features/report/presentation/pages/capture_page.dart';
import 'package:repara/features/report/presentation/pages/success_page.dart';
import 'package:repara/features/tracking/presentation/pages/my_protocols_page.dart';
import 'package:repara/features/tracking/presentation/pages/protocol_detail_page.dart';

import '../helpers/test_screen.dart';

Future<void> _pump(
  WidgetTester tester, {
  String initialLocation = AppRoutes.map,
  Size screen = kPhoneScreen,
  double textScale = 1.0,
  List<Override> overrides = const <Override>[],
}) async {
  useTestScreen(tester, size: screen, textScale: textScale);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...overrides,
        reparaRepositoryProvider.overrideWithValue(
          MockReparaRepository(
            scenario: MockScenario.success,
            defaultDelay: Duration.zero,
          ),
        ),
      ],
      child: MaterialApp.router(
        routerConfig: buildAppRouter(initialLocation: initialLocation),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Se a aba [tab] anuncia "selecionado" na árvore de semântica.
bool _isSelected(WidgetTester tester, Finder tab) =>
    tester.getSemantics(tab).getSemanticsData().flagsCollection.isSelected ==
    Tristate.isTrue;

final _nav = find.byType(NavigationBar);
final _mapTab = find.widgetWithText(NavigationDestination, 'Mapa');
final _protocolsTab = find.widgetWithText(
  NavigationDestination,
  'Meus protocolos',
);

void main() {
  testWidgets('abre no mapa com a bottom nav e a aba Mapa selecionada', (
    WidgetTester tester,
  ) async {
    await _pump(tester);

    expect(find.byType(MapPage), findsOneWidget);
    expect(_nav, findsOneWidget);
    expect(_mapTab, findsOneWidget);
    expect(_protocolsTab, findsOneWidget);
    expect(_isSelected(tester, _mapTab), isTrue);
    expect(_isSelected(tester, _protocolsTab), isFalse);
  });

  testWidgets('trocar para Meus protocolos seleciona a aba e mostra o vazio', (
    WidgetTester tester,
  ) async {
    await _pump(tester);

    await tester.tap(_protocolsTab);
    await tester.pumpAndSettle();

    expect(find.byType(MyProtocolsPage), findsOneWidget);
    expect(find.text('Nenhum protocolo ainda'), findsOneWidget);
    expect(_nav, findsOneWidget);
    expect(_isSelected(tester, _protocolsTab), isTrue);
    expect(_isSelected(tester, _mapTab), isFalse);
  });

  testWidgets('abas têm alvo de toque de pelo menos 48 dp', (
    WidgetTester tester,
  ) async {
    await _pump(tester);

    for (final tab in [_mapTab, _protocolsTab]) {
      final size = tester.getSize(tab);
      expect(size.width, greaterThanOrEqualTo(ReparaSizes.minTouchTarget));
      expect(size.height, greaterThanOrEqualTo(ReparaSizes.minTouchTarget));
    }
  });

  testWidgets('trocar de aba e voltar preserva a região e a seleção do mapa', (
    WidgetTester tester,
  ) async {
    await _pump(tester);

    // Região diferente da padrão.
    await tester.tap(find.text('Trocar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Porto Alegre · Bela Vista'));
    await tester.pumpAndSettle();

    // Seleciona o pino do topo da pilha (o último, sempre tocável).
    final marker = tester.widgetList<MapMarker>(find.byType(MapMarker)).last;
    final id = marker.demand.id;
    final rect = tester.getRect(find.byWidget(marker));
    await tester.tapAt(rect.topLeft + const Offset(24, 21));
    await tester.pumpAndSettle();
    bool isSelected() => tester
        .widget<MapMarker>(
          find.byWidgetPredicate((w) => w is MapMarker && w.demand.id == id),
        )
        .selected;
    expect(isSelected(), isTrue);

    await tester.tap(_protocolsTab);
    await tester.pumpAndSettle();
    expect(find.byType(MyProtocolsPage), findsOneWidget);

    await tester.tap(_mapTab);
    await tester.pumpAndSettle();

    expect(find.text('Porto Alegre · Bela Vista'), findsOneWidget);
    expect(find.text('Porto Alegre · Centro Histórico'), findsNothing);
    expect(isSelected(), isTrue);
  });

  testWidgets('tocar na aba atual mantém a região e a seleção do mapa', (
    WidgetTester tester,
  ) async {
    await _pump(tester);

    await tester.tap(find.text('Trocar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Porto Alegre · Bela Vista'));
    await tester.pumpAndSettle();

    final marker = tester.widgetList<MapMarker>(find.byType(MapMarker)).last;
    final id = marker.demand.id;
    final rect = tester.getRect(find.byWidget(marker));
    await tester.tapAt(rect.topLeft + const Offset(24, 21));
    await tester.pumpAndSettle();
    bool isSelected() => tester
        .widget<MapMarker>(
          find.byWidgetPredicate((w) => w is MapMarker && w.demand.id == id),
        )
        .selected;
    expect(isSelected(), isTrue);

    await tester.tap(_mapTab);
    await tester.pumpAndSettle();

    expect(find.byType(MapPage), findsOneWidget);
    expect(_isSelected(tester, _mapTab), isTrue);
    expect(find.text('Porto Alegre · Bela Vista'), findsOneWidget);
    expect(find.text('Porto Alegre · Centro Histórico'), findsNothing);
    expect(isSelected(), isTrue);
  });

  testWidgets('tocar na aba Meus protocolos já ativa permanece nela', (
    WidgetTester tester,
  ) async {
    await _pump(tester, initialLocation: AppRoutes.protocolos);

    await tester.tap(_protocolsTab);
    await tester.pumpAndSettle();

    expect(find.byType(MyProtocolsPage), findsOneWidget);
    expect(_isSelected(tester, _protocolsTab), isTrue);
  });

  testWidgets(
    'captura abre em tela cheia, sem a nav, e voltar restaura o mapa',
    (WidgetTester tester) async {
      await _pump(tester);

      await tester.tap(find.byKey(MapPage.registerCtaKey));
      await tester.pumpAndSettle();

      expect(find.byType(CapturePage), findsOneWidget);
      expect(_nav, findsNothing);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(find.byType(CapturePage), findsNothing);
      expect(find.byType(MapPage), findsOneWidget);
      expect(_nav, findsOneWidget);
    },
  );

  for (final route in [
    AppRoutes.reportCapture,
    AppRoutes.reportDetails,
    AppRoutes.reportSimilar,
  ]) {
    testWidgets('rota $route não mostra a bottom nav', (
      WidgetTester tester,
    ) async {
      await _pump(tester, initialLocation: route);

      expect(_nav, findsNothing);
    });
  }

  testWidgets(
    'rota ${AppRoutes.reportSuccess} com resultado não mostra a nav',
    (WidgetTester tester) async {
      await _pump(
        tester,
        initialLocation: AppRoutes.reportSuccess,
        overrides: [
          resultadoEnvioProvider.overrideWithValue(
            ResultadoEnvio(
              codigoRastreio: 'REP-DEMO-000001',
              registradoEm: DateTime(2026, 11, 17),
              demandaId: 'demo-dem-000001',
              relatosTotais: 1,
              somadoAExistente: false,
            ),
          ),
        ],
      );

      expect(find.byType(SuccessPage), findsOneWidget);
      expect(_nav, findsNothing);
    },
  );

  testWidgets('/protocolos/:codigo abre em tela cheia, sem a nav', (
    WidgetTester tester,
  ) async {
    await _pump(tester, initialLocation: AppRoutes.protocolo('RP-123'));

    expect(find.byType(ProtocolDetailPage), findsOneWidget);
    // A tela 06 real (T17) substitui o placeholder da T6: o código não existe
    // no mock, então mostra o erro curado, sempre em tela cheia.
    expect(find.text('Acompanhamento'), findsOneWidget);
    expect(
      find.textContaining('Não encontramos um protocolo com este código'),
      findsOneWidget,
    );
    expect(_nav, findsNothing);
  });

  testWidgets('/protocolos abre a aba Meus protocolos com a nav', (
    WidgetTester tester,
  ) async {
    await _pump(tester, initialLocation: AppRoutes.protocolos);

    expect(find.byType(MyProtocolsPage), findsOneWidget);
    expect(_nav, findsOneWidget);
    expect(_isSelected(tester, _protocolsTab), isTrue);
  });

  group('360x640, textScale 1.0', () {
    testWidgets('mapa com a nav: cabeçalho e o primeiro card inteiro no sheet '
        'colapsado', (WidgetTester tester) async {
      await _pump(tester, screen: kSmallPhoneScreen);

      expect(tester.takeException(), isNull);
      final list = tester.getRect(find.byType(ListView));
      final card = tester.getRect(find.byType(DemandCard).first);
      expect(card.top, greaterThanOrEqualTo(list.top));
      expect(card.bottom, lessThanOrEqualTo(list.bottom));
      expect(find.text('12 demandas por perto'), findsOneWidget);
      expect(find.text('Ver lista'), findsOneWidget);
    });
  });

  group('360x640, textScale 1.3', () {
    testWidgets('mapa: sem overflow e sheet acima da nav', (
      WidgetTester tester,
    ) async {
      await _pump(tester, screen: kSmallPhoneScreen, textScale: 1.3);

      expect(tester.takeException(), isNull);
      final nav = tester.getRect(_nav);
      expect(nav.bottom, kSmallPhoneScreen.height);
      expect(nav.height, ReparaSizes.bottomNavHeight);

      // Sem dupla subtração nem sheet escondido atrás da nav: o sheet termina
      // exatamente no topo da nav.
      final sheet = tester.getRect(find.byType(NearbyDemandsSheet));
      expect(sheet.bottom, closeTo(nav.top, 0.5));
      expect(
        tester.getRect(find.byKey(MapPage.registerCtaKey)).bottom,
        lessThanOrEqualTo(sheet.top),
      );
    });

    testWidgets('Meus protocolos: sem overflow', (WidgetTester tester) async {
      await _pump(
        tester,
        initialLocation: AppRoutes.protocolos,
        screen: kSmallPhoneScreen,
        textScale: 1.3,
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Nenhum protocolo ainda'), findsOneWidget);
    });
  });
}
