import 'package:flutter/foundation.dart'
    show FlutterError, FlutterErrorDetails, kDebugMode, visibleForTesting;
import 'package:flutter/widgets.dart' show GlobalKey, NavigatorState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:repara/app/router/app_routes.dart';
import 'package:repara/app/router/app_shell.dart';
import 'package:repara/app/router/route_error_page.dart';
import 'package:repara/dev/design_system_gallery.dart';
import 'package:repara/features/account/application/account_providers.dart';
import 'package:repara/features/account/application/acesso_controller.dart';
import 'package:repara/features/account/presentation/pages/account_page.dart';
import 'package:repara/features/account/presentation/pages/entrar_page.dart';
import 'package:repara/features/map/application/localizacao_perguntada_controller.dart';
import 'package:repara/features/map/presentation/pages/location_prompt_page.dart';
import 'package:repara/features/map/presentation/pages/map_page.dart';
import 'package:repara/features/report/presentation/pages/adjust_pin_page.dart';
import 'package:repara/features/report/presentation/pages/capture_page.dart';
import 'package:repara/features/report/presentation/pages/details_page.dart';
import 'package:repara/features/report/presentation/pages/similar_demands_page.dart';
import 'package:repara/features/report/presentation/pages/success_page.dart';
import 'package:repara/features/tracking/presentation/pages/my_protocols_page.dart';
import 'package:repara/features/tracking/presentation/pages/protocol_detail_page.dart';

export 'package:repara/app/router/app_routes.dart';

/// Provides the app-wide [GoRouter].
///
/// Each `ProviderScope` (app or test) gets a lazily built router, so tests
/// can override it with a fresh instance per scenario.
///
/// The router is gated by the session access (T18): until the person passes
/// the "Entrar" screen every location redirects to it. The access is read from
/// the provider only when a navigation is resolved; no listener is needed
/// because "Continuar sem conta" sets the access and then navigates.
final appRouterProvider = Provider<GoRouter>(
  (ref) => buildAppRouter(
    acessoLiberado: () =>
        ref.read(acessoControllerProvider) != AcessoSessao.naoIniciado,
    localizacaoPerguntada: () => ref.read(localizacaoPerguntadaProvider),
  ),
);

/// Reports a routing error only when a location actually matched.
///
/// An unknown location also reaches `errorBuilder` with an error (go_router's
/// "no routes for location" exception); that is expected and must not be
/// reported as a programming error. A matched location with an error is a real
/// failure, so it is forwarded to [FlutterError.reportError] instead of being
/// swallowed. Error details are never rendered by the UI.
@visibleForTesting
void reportMatchedRouteError(Object? error, String? fullPath) {
  if (error == null) {
    return;
  }
  if (fullPath == null || fullPath.isEmpty) {
    return;
  }
  FlutterError.reportError(
    FlutterErrorDetails(exception: error, library: 'repara.router'),
  );
}

/// Builds the app [GoRouter].
///
/// The app is a [StatefulShellRoute.indexedStack] with two branches (map and
/// "Meus protocolos") behind a bottom nav; switching tabs keeps each branch's
/// state. The report flow routes are nested under the map route, and
/// `/protocolos/:codigo` under the protocols route, but both use the root
/// navigator (`parentNavigatorKey`), so they open full screen without the nav
/// while the shell stays underneath: the stack matches "map → report steps →
/// back to map" and the stub pages get an AppBar-implied back affordance. Full
/// paths are `/report/capture`, `/report/details`, `/report/adjust-pin`,
/// `/report/similar` and `/report/success` (spec §6.3).
///
/// Guards live in the pages: `SimilarDemandsPage` (complete draft) and
/// `SuccessPage` (requires a submission result, else goes to `/`).
///
/// The `/dev/design-system` gallery is registered only when both [kDebugMode]
/// and [includeDesignSystemGallery] are true, so release builds never expose
/// it. [includeDesignSystemGallery] is an explicit test seam; the
/// `kDebugMode` check is the release guard. Unknown locations render
/// [RouteErrorPage] with pt-BR copy instead of go_router's default English
/// error screen (L-5).
///
/// Navigation constraints for the report flow (Phases 4–5), recorded from
/// the independent UI review on 2026-11-11 so they cannot be lost:
/// - step-to-step navigation inside the flow must use push/pop (or a
///   dedicated flow shell), NOT `context.go`: `go()` rebuilds the stack to
///   [map, target], discarding the previous step, which would break "Voltar"
///   between steps (spec §8.3/§8.4);
/// - the final `SuccessPage` has no AppBar back and blocks the automatic pop
///   (spec §6.3/§8.5): "Voltar ao mapa" is an explicit `go('/')` plus draft
///   cleanup, not a back stack.
///
/// [acessoLiberado] (T18) turns on the entry gate: when it returns false every
/// location except `/entrar` redirects to `/entrar`; when true, `/entrar`
/// itself redirects to the map, so the entry is never shown twice and system
/// back from the map does not return to it. A single redirect with those two
/// rules cannot loop. When null (default, used by most tests) there is no
/// gate. Nothing is protected: this only orders the first screens.
///
/// `/localizacao` ("Pedir localização", m12) is a root route outside the
/// shell, reached from "Entrar". Under the gate it needs the access like any
/// other route; once [localizacaoPerguntada] returns true it redirects to the
/// map, so m12 is shown at most once per run.
GoRouter buildAppRouter({
  String initialLocation = AppRoutes.map,
  bool includeDesignSystemGallery = kDebugMode,
  bool Function()? acessoLiberado,
  bool Function()? localizacaoPerguntada,
}) {
  // Navigator raiz: as rotas do fluxo e o detalhe de protocolo o usam
  // (`parentNavigatorKey`) para cobrir o shell em tela cheia, sem a bottom nav.
  final rootNavigatorKey = GlobalKey<NavigatorState>();

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: initialLocation,
    redirect: acessoLiberado == null
        ? null
        : (context, state) {
            final naEntrada = state.matchedLocation == AppRoutes.entrar;
            final liberado = acessoLiberado();
            if (!liberado && !naEntrada) return AppRoutes.entrar;
            if (liberado && naEntrada) return AppRoutes.map;
            final naLocalizacao =
                state.matchedLocation == AppRoutes.localizacao;
            if (naLocalizacao && (localizacaoPerguntada?.call() ?? false)) {
              return AppRoutes.map;
            }
            return null;
          },
    errorBuilder: (context, state) {
      reportMatchedRouteError(state.error, state.fullPath);
      return RouteErrorPage(onGoHome: () => context.go(AppRoutes.map));
    },
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.map,
                name: 'map',
                builder: (context, state) => const MapPage(),
                routes: [
                  GoRoute(
                    parentNavigatorKey: rootNavigatorKey,
                    path: 'report/capture',
                    name: 'report-capture',
                    builder: (context, state) => const CapturePage(),
                  ),
                  GoRoute(
                    parentNavigatorKey: rootNavigatorKey,
                    path: 'report/details',
                    name: 'report-details',
                    builder: (context, state) => const DetailsPage(),
                  ),
                  GoRoute(
                    parentNavigatorKey: rootNavigatorKey,
                    path: 'report/adjust-pin',
                    name: 'report-adjust-pin',
                    builder: (context, state) => const AdjustPinPage(),
                  ),
                  GoRoute(
                    parentNavigatorKey: rootNavigatorKey,
                    path: 'report/similar',
                    name: 'report-similar',
                    builder: (context, state) => const SimilarDemandsPage(),
                  ),
                  GoRoute(
                    parentNavigatorKey: rootNavigatorKey,
                    path: 'report/success',
                    name: 'report-success',
                    builder: (context, state) => const SuccessPage(),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.protocolos,
                name: 'protocolos',
                builder: (context, state) => const MyProtocolsPage(),
                routes: [
                  GoRoute(
                    parentNavigatorKey: rootNavigatorKey,
                    path: ':codigo',
                    name: 'protocolo',
                    builder: (context, state) => ProtocolDetailPage(
                      codigo: state.pathParameters['codigo'] ?? '',
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.conta,
                name: 'conta',
                builder: (context, state) => const AccountPage(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.entrar,
        name: 'entrar',
        builder: (context, state) => const EntrarPage(),
      ),
      GoRoute(
        path: AppRoutes.localizacao,
        name: 'localizacao',
        builder: (context, state) => const LocationPromptPage(),
      ),
      if (kDebugMode && includeDesignSystemGallery)
        GoRoute(
          // Top-level route paths must be absolute; go_router matches this
          // against `AppRoutes.designSystem` (`/dev/design-system`).
          path: AppRoutes.designSystem,
          name: 'design-system',
          builder: (context, state) => const DesignSystemGalleryPage(),
        ),
    ],
  );
}
