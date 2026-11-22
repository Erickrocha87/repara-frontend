// Smoke tests: app boots at '/', the 'Registrar' CTA reaches the
// capture screen and can come back, and every report flow and protocols route
// resolves to its page.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/app/router/app_router.dart';
import 'package:repara/features/map/presentation/pages/map_page.dart';
import 'package:repara/features/report/presentation/pages/capture_page.dart';
import 'package:repara/features/tracking/presentation/pages/my_protocols_page.dart';
import 'package:repara/features/tracking/presentation/pages/protocol_detail_page.dart';

import 'helpers/pump_app.dart';

void main() {
  testWidgets('boots at the map route with the app title', (
    WidgetTester tester,
  ) async {
    await pumpApp(tester);
    await tester.pump();

    expect(find.byType(MapPage), findsOneWidget);
    await unmountApp(tester);
  });

  testWidgets(
    "'Registrar' opens the capture screen and 'Cancelar' returns to the map",
    (WidgetTester tester) async {
      await pumpApp(tester);

      await tester.tap(find.byKey(MapPage.registerCtaKey));
      await tester.pumpAndSettle();

      expect(find.byType(CapturePage), findsOneWidget);
      expect(find.text('Nova ocorrência'), findsOneWidget);

      // A captura tem "Cancelar" no lugar da seta de voltar.
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(find.byType(MapPage), findsOneWidget);
      expect(find.byType(CapturePage), findsNothing);
      await unmountApp(tester);
    },
  );

  testWidgets('report flow routes resolve to their stub pages', (
    WidgetTester tester,
  ) async {
    const routesByPage = <(String, Type)>[
      (AppRoutes.reportCapture, CapturePage),
      // Detalhes sem foto/localização no rascunho troca a tela pela captura
      // (guarda do T11); a tela em si é coberta por details_page_test.dart.
      (AppRoutes.reportDetails, CapturePage),
      // Duplicidade sem rascunho completo troca a tela pela captura (guarda
      // AC-19); a tela em si é coberta por similar_demands_page_test.dart.
      (AppRoutes.reportSimilar, CapturePage),
      // Protocolo sem resultado de envio vai ao mapa (AC-19); a tela em si é
      // coberta por success_page_test.dart.
      (AppRoutes.reportSuccess, MapPage),
      (AppRoutes.protocolos, MyProtocolsPage),
      ('/protocolos/RP-1', ProtocolDetailPage),
    ];
    for (final (route, pageType) in routesByPage) {
      // Unmount the previous tree first: Riverpod keeps an already-created
      // overridden provider alive when ProviderScope overrides are updated
      // in place, so a fresh ProviderScope per route is required for the
      // override's create function (fresh router) to actually run.
      await tester.pumpWidget(const SizedBox());
      await pumpApp(
        tester,
        overrides: [
          appRouterProvider.overrideWith(
            (ref) => buildAppRouter(initialLocation: route),
          ),
        ],
      );
      await tester.pump();

      expect(find.byType(pageType), findsOneWidget, reason: 'route $route');
    }
    await unmountApp(tester);
  });
}
