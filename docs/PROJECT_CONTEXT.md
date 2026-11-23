---
status: INITIALIZED
mode: brownfield
generated: 2026-11-16
packs: [stack-flutter]
---
# Project context

## Summary
Repara: citizen app to report urban problems (`pubspec.yaml:2`). This repo is the Flutter frontend only. The backend is a separate Spring (Java 21) app in another repository; the app talks to it through an HTTP client when built without `MOCK_MODE` and with `API_BASE_URL` (ADR-007), and runs on mock data otherwise (debug default without `API_BASE_URL`, and explicit `MOCK_MODE=true` demo builds). Nothing has been run against the real backend yet (NOT RUN). UI copy is pt-BR; domain identifiers are Portuguese (demanda, categoria, coordenada). The map (tela 02) shows real tiles (MapTiler Streets v2 when `MAP_TILE_KEY` is set; trocado de Pastel para Streets v2 por decisao do usuario em 2026-11-19 (pastel ficou sem vida), OSM demo otherwise), centered on the user's GPS position, with clustered pins, a demand sheet and address search; demands stay mock. The app opens on Entrar on every cold start and has 3 tabs (Mapa, Meus protocolos, Conta). "Continuar sem conta" only passes the screen (in-memory `AcessoController`); the device session itself (anonymous, persisted in secure storage) is created on demand by the first authenticated call. The Google button is enabled only outside mock mode with `GOOGLE_CLIENT_ID` set. Redesign phase A (spec `docs/specs/2026-11-18-redesign-cidadao-mapa.md`, ADR-006) is implemented; phases B to E are not.

## Areas
| Area | Path | Stack (version) | Build / package tool | Pack |
|---|---|---|---|---|
| app | `.` | Flutter 3.47.1 installed locally, Dart `^3.13.1` (`pubspec.yaml:22`) | `flutter` / pub (`pubspec.lock`) | stack-flutter |

No Flutter version pin (no `.fvmrc`); CI uses `channel: stable`. Platform folders: android, ios, web, windows, macos, linux.

## Architecture
- Entry: `lib/main.dart` → `lib/app/bootstrap.dart`. Reads `AppConfig.fromEnvironment`; invalid config or release without `MOCK_MODE=true` shows `lib/app/configuration_error_app.dart`; otherwise `ProviderScope(ReparaApp)`.
- `lib/app/`: `app.dart`, `theme/` (tokens, typography), `router/` (`app_router.dart`, `app_routes.dart`, `route_error_page.dart`).
- `lib/core/`: `config/` (`app_config.dart`, `app_config_providers.dart` with `appConfigProvider`, overridden by the bootstrap), `api/` (`ApiConfig`, `ApiClient` over `package:http`, `ApiErro`, `falha_de_api.dart` mapping `internalCode` to `ReparaFailure`, `api_providers.dart`), `session/` (`SessionStore`, `SecureSessionStore` on `flutter_secure_storage`, `SessionManager`, `AuthenticatedClient`, `session_providers.dart`, `uuid_v4.dart`), `formatting/` (coordinates, tracking code normalize/format/mask `RPR-…XT`, date), `widgets/` (status_chip, app_error_view, surface_card, flow_top_bar, step_progress, demo_badge, copy_code_button, ...).
- `lib/dev/design_system_gallery.dart`: route `/dev/design-system`, registered only when `kDebugMode`.
- `lib/features/<feature>/{domain,data,application,presentation}`:
  - `demands`: domain entities (incl. `DemandaSemelhante`), `failures/repara_failure.dart`, abstract `repositories/repara_repository.dart` (categorias, nearby, `demandaDetalhe`, similar, register with `chaveIdempotencia`, `acompanhamento`, `minhasOcorrencias`); `data/mock/` (mock repository with in-memory registry, fixtures, scenarios); `data/http/http_repara_repository.dart` and `data/api/` (DTOs with validated `fromJson`); `application/` (Riverpod controllers/providers).
  - `map`: `application/` (`MapOriginController`, `MapOriginState`: aguardando, no usuário, em demonstração; one location read per open or action; `MapSearchController`; `mapClockProvider`); `data/map_tile_source.dart` (`MapTileSource`: MapTiler raster with key and `@2x`, or OSM demo fallback; `http.Client` wrapper for the failure notice, no redirects; disk cache off), `data/maptiler_geocoding_source.dart` (only place with the geocoding URL and key); `domain/` (pure `agrupamento.dart` clustering, `geocoding_source.dart`, `map_projection.dart`, `MapRegion`; demo region constant `regiaoDemonstracao` is in `demands/data/mock/demo_layout.dart`); `presentation/pages/map_page.dart` (chips, search, CTA, floating cards, demand sheet), `widgets/repara_map_view.dart` (`ReparaMapView` on `flutter_map`, normal and selection modes), `demand_marker.dart`, `cluster_marker.dart`, `user_location_puck.dart`, `category_icon.dart` (`CategoriaGlyph`), `category_filter_chips.dart`, `demand_sheet.dart`, `map_search_field.dart`, `map_search_results.dart`, `map_location_states.dart`. The adjust-pin page uses `ReparaMapView` in selection mode (`StylizedMapCanvas` is gone).
  - `account`: `AcessoController` (in-memory pass-through of Entrar, no token), `ContaController` (anonymous or linked, `GET /me`) and `SaidaController` (logout), `domain/` (`ContaRepository`, `GoogleIdTokenGateway`, `VinculoGoogle`), `data/http_conta_repository.dart`, `entrar_page.dart` (`/entrar`), `account_page.dart` (`/conta`). The `google_sign_in` adapter is task T18, in progress.
  - `report`: capture (02, 1 to 5 photos with local validation), details (03, description up to 2000 chars), adjust-pin (limit 90 m from the GPS reading), similar demands (04, mock mode only), protocol/success (05, message chosen by the returned status). `application/` holds `ReportDraftController`, `ReportSubmissionController` (generation token, re-entrancy guard, idempotency key lifecycle) and providers; `data/` holds the camera/GPS/gallery interfaces and the real adapters behind thin gateways (`camera`, `geolocator`, `image_picker`).
  - `tracking`: `AcompanhamentoDemanda` (derived steps from `statusOcorrencia`/`statusDemanda`, no queue or organ), `MeusRegistrosController` (paginated by cursor; replaces the removed in-memory `MeusProtocolosController`), pages `my_protocols_page` (with "Consultar código") and `protocol_detail_page` (06).
- State/DI: Riverpod 3 (`AsyncNotifierProvider`, `NotifierProvider`; no `StateProvider`). `reparaRepositoryProvider` returns `MockReparaRepository` when `appConfigProvider.mockMode`, else `HttpReparaRepository` (ADR-007, supersedes ADR-001); `apiClientProvider`, `sessionStoreProvider` (always `SecureSessionStore`), `sessionManagerProvider`, `authenticatedClientProvider`; camera, location and gallery providers use real adapters (ADR-002); `mapTileSourceProvider` (MapTiler when `MAP_TILE_KEY` is set, OSM demo otherwise; tests override it with a fake), `geocodingSourceProvider` (null without a key) and `mapOriginControllerProvider` (ADR-005).
- Routing: go_router with `StatefulShellRoute.indexedStack` (`/` map, `/protocolos` list) and a bottom nav; the report flow (`/report/capture|details|adjust-pin|similar|success`) and `/protocolos/:codigo` open full screen on the root navigator. Steps use push/pop; success has no back (`app_router.dart`).
- Integration with the backend (outside mock mode): `ApiClient` over `http` 1.6.0, device sessions (`POST /session/anonymous`, single-flight rotating refresh, access token in memory, refresh token and `installationId` in `flutter_secure_storage`), multipart `POST /ocorrencia` with `Idempotency-Key`, reads (`/categorias`, `/demandas`, `/demandas/{id}`, `/me/ocorrencias`), lookup `POST /ocorrencia/consulta`, account (`/me`, logout, Google link behind `GOOGLE_CLIENT_ID`). Contract facts: `docs/API_CONTRACT.md`; decisions: ADR-007. No codegen; DTOs are hand written. Not verified against the real backend (NOT RUN). Other HTTP: raster tiles from `api.maptiler.com` (with `MAP_TILE_KEY`) or `tile.openstreetmap.org` (demo fallback, ADR-005/006) and for MapTiler geocoding (typed search text and rounded map center; ADR-006), via `flutter_map` 8.3.2 + `latlong2` 0.10.1 and `http` 1.6.0 (direct). This is the app's first network use; `INTERNET` is in the main manifest. Native plugins: `camera` 0.12.2, `image_picker` 1.2.4, `geolocator` 14.1.2 (`docs/DEPENDENCIES.md`, ADR-002). In mock mode all business data (similarity, protocol code, queue, organ, and the demo demands generated around the map origin) is mock data; since 2026-11-19 (user decision) the UI no longer shows a "Demonstração" badge on it.

## Conventions to preserve
- pt-BR UI strings and error messages (`lib/core/config/app_config.dart`).
- Strict analyzer: strict-casts/inference/raw-types, extra lints (`prefer_final_locals`, `omit_local_variable_types`, `directives_ordering`, `unawaited_futures`, ...) in `analysis_options.yaml`.
- Typed failures at the data boundary (`ReparaFailure`); explicit loading/empty/error states (`nearby_demands_state.dart`).
- Tests mirror `lib/` under `test/`; shared helper `test/helpers/pump_app.dart`; mocktail for mocks.
- Mock data must never be shown as real: a build without mock mode and without `API_BASE_URL` (the release default) refuses to start (`ConfigurationErrorApp`); the real repository is chosen whenever `mockMode` is false.
- Messages shown for API failures are app-owned pt-BR text chosen by `internalCode`; never the server's `message`, URL, body, token, coordinate, e-mail or full tracking code (ADR-007).

## Commands
| Area | Purpose | Command | Defined in |
|---|---|---|---|
| app | install | `flutter pub get` | CI workflow |
| app | run | `flutter run [--dart-define=MOCK_SCENARIO=empty\|error\|slow]` | `README.md` |
| app | demo release | `flutter build apk --release --dart-define=MOCK_MODE=true` | `app_config.dart` |
| app | run on Android emulator against the local backend | `flutter run --dart-define=MOCK_MODE=false --dart-define=API_BASE_URL=http://10.0.2.2:8090` | `app_config.dart`, spec 2026-11-22 |
| app | run on a physical Android device against the local backend | `adb reverse tcp:8090 tcp:8090`, then `flutter run --dart-define=MOCK_MODE=false --dart-define=API_BASE_URL=http://localhost:8090` | spec 2026-11-22 (NOT RUN) |
| app | real release | `flutter build apk --release --dart-define=API_BASE_URL=https://<host>` (https only; `GOOGLE_CLIENT_ID` for Google) | `app_config.dart` |
| app | format | `dart format --output=none --set-exit-if-changed .` | `.harness/quality.conf` |
| app | lint | `flutter analyze` | `.harness/quality.conf` |
| app | test | `flutter test` | `.harness/quality.conf` |
| repo | gates | `bash .claude/harness/quality.sh` | `.claude/harness/` |

CI: `.github/workflows/flutter-quality.yml` (pub get, format check, analyze, test, `git diff --check`).

## Testing
`flutter_test` + `mocktail`; tests mirror `lib/` under `test/` (app, core, features/{demands,map,report,tracking}, dev, `widget_test.dart`); hardware and map tiles are faked via `test/helpers/fakes/` (`FakeTileProvider`, `FakeLocationService`); `pumpApp` and `report_flow_scenarios` override both by default, so the suite makes no network request (AC-20). The full report flow is covered by `test/helpers/report_flow_scenarios.dart`, run by `test/integration_like/report_flow_test.dart` (in the gates) and `integration_test/report_flow_test.dart` (NOT RUN: needs a device or Windows Developer Mode). Manual device checks: `docs/DEVICE_CHECKLIST.md` (none executed yet).

## Environments and configuration
Compile-time `--dart-define` only, no `.env`. Variables: `MOCK_MODE` (bool; when defined it always wins; default `!kReleaseMode` and `API_BASE_URL` empty), `API_BASE_URL` (backend base, ignored in mock mode; http or https with host, no userinfo, query or fragment; `http` only outside release and only for `10.0.2.2`, `localhost`, `127.0.0.1`; invalid value is an `AppConfigError`), `GOOGLE_CLIENT_ID` (optional, public Web client id used as `serverClientId`; without it the Google button is disabled), `MOCK_SCENARIO` (`success|empty|error|slow`; default `success`; invalid value throws `AppConfigError`), `MAP_TILE_KEY` (optional MapTiler key; without it the OSM demo tiles are used; validated, never logged), `GEOCODING_KEY` (optional; falls back to `MAP_TILE_KEY`; without any key the search is hidden). Keys are public once compiled; never commit them (ADR-006). Run: `flutter run --dart-define=MAP_TILE_KEY=<key>`.

## Risks and known issues
- Gates (`bash .claude/harness/quality.sh --skip build`) pass with an empty `.harness/quality.baseline`. The `build` gate is not configured.
- Not verified on a physical device or on iOS (no Xcode on Windows): camera, GPS, gallery, permission dialogs, flash (the `camera` plugin cannot report whether a flash exists, so 3 modes are always shown: AC-10 limitation), lifecycle release, temp-file deletion, map tiles in the release APK, map gestures and the map's location flow. See `docs/DEVICE_CHECKLIST.md` (section 11 for the map).
- Map tiles (ADR-005): OSM standard tiles are for dev and demo only. The OSMF policy forbids heavy use and distribution without agreement; the keyed provider is MapTiler (ADR-006), so release builds must pass `MAP_TILE_KEY`. Each tile request reveals the viewed area and the device IP to OSMF. Disk cache is off (`DisabledMapCachingProvider`) and tile errors are never logged.
- Map `User-Agent` carries `com.example.repara` (Q8): the tile server may refuse it (403). Device check pending.
- MapTiler (ADR-006): the key is extractable from the APK (origin restriction does not protect a native client): quota cap and alerts, dedicated keys, rotation and a backend proxy for production are open. Free-plan logo and tappable attribution links are pending (no link package approved). Release without `MAP_TILE_KEY` ships OSM demo tiles (OSMF policy). `streets-v2` (switched from Pastel by user decision on 2026-11-19) is NOT yet verified with a real request; the Pastel id was verified with a real request before the switch. Nothing verified on a device.
- Map UI: attribution is always visible; the CTA is hidden while a sheet is open. First GPS fix may take up to 20 s; the map waits in "Obtendo sua localização…" until then. The ficha opening/closing re-centers the camera without animation (small shift, device check pending).
- Entrar shows on every cold start (the pass-through flag is in memory; spec Q5, skipping it when a session is stored, is not implemented). The device session itself persists in secure storage. Google sign-in depends on T18 (adapter in progress) and on a real `GOOGLE_CLIENT_ID` (not provisioned; the backend answers `503 LOGIN_GOOGLE_INDISPONIVEL` without its own).
- Integration (2026-11-22, spec `2026-11-22-integracao-frontend-backend`, T0 to T17 implemented, T18 in progress, T19 docs): everything is tested with `MockClient`/fakes only. NOT RUN: any call to the real backend, emulator or device runs, Google sign-in, `Content-Length` on `/consulta` and `/nonce` with `IOClient`, secure storage on devices, release refusing `http`. Everything `RT` in `docs/API_CONTRACT.md` stays unverified. Known limitation M4 of the 2026-11-22 security review (ADR-007). Remaining: device validation, real `GOOGLE_CLIENT_ID`, definitive `applicationId`, backend items (M4, V10/T14b moving earlier reports into the account, account deletion), and the manager panel (deferred). "Levar os registros anteriores" stays disabled (no route).
- Phases B to E of the old redesign plan are superseded by the integration spec for what concerns the API; "Encaminhada" is no longer a step (it does not exist in the backend).
- Gate note: `lib/main.dart` was reset to HEAD during the redesign work (it had a user pre-existing change that matched formatting only or was lost; check with the owner).
- Privacy latent risk: `LatLng.toString` (latlong2) prints the coordinate. The user's point must never reach logs, semantics or routes (`MapNoUsuario.toString` already omits it).
- Open product/risk items: R-10 (overlapping map pins; the demo layout is spaced for zoom >= 16 by AC-17, device check pending), R-11 (map sheet in extreme sizes), R-12 (user without a location cannot proceed; "choose on map" was not implemented), `applicationId` is still `com.example.repara`, `android:allowBackup` is default, iOS release builds need `BYPASS_PERMISSION_LOCATION_ALWAYS=1` (ADR-002/DEPENDENCIES.md), protocol codes in the mock are sequential (ADR-004 backend requirements), web/desktop are not targets for capture.
- Stale/legacy: `.opencode/`, `opencode.json`, `tool/quality.*` likely superseded by `.claude/harness`; `.github/modernize/java-upgrade/` is unrelated.
- Very new SDK floor (Dart ^3.13.1, Flutter >=3.47) with no version pin.

## Unknowns and questions
- Backend staging/production base URLs, TLS and proxy (`X-Forwarded-For`): UNKNOWN. Endpoints, auth and error envelope are documented in `docs/API_CONTRACT.md` (from the backend contract; `RT` facts unverified).
- Production tile provider, key, terms and price: UNKNOWN (Q2, release). `flutter_map`/`latlong2` vulnerability audit and maintenance activity: UNKNOWN (no pub.dev access; see `docs/DEPENDENCIES.md`).
- Should the legacy OpenCode files be removed? Should `integration_test` run in CI (needs a device/emulator)?
- Plan source of truth: `docs/IMPLEMENTATION_SPEC.md` (updated for the 6-screen prototype), progress in `docs/IMPLEMENTATION_PROGRESS.md`, task detail in `docs/specs/2026-11-16-prototipo-fluxo-completo.md`.

<!-- keep: everything below this line survives /harness-init refresh -->
## Team notes
