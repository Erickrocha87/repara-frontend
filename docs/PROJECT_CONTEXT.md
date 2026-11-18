---
status: INITIALIZED
mode: brownfield
generated: 2026-11-16
packs: [stack-flutter]
---
# Project context

## Summary
Repara: citizen app to report urban problems (`pubspec.yaml:2`). This repo is the Flutter frontend only. The backend is a separate Java app that does not exist yet (`docs/IMPLEMENTATION_PROGRESS.md`, `README.md`); the app runs on mock data. UI copy is pt-BR; domain identifiers are Portuguese (demanda, categoria, coordenada). The map (tela 01) shows real OpenStreetMap tiles, demo only, centered on the user's GPS position; demands stay mock.

## Areas
| Area | Path | Stack (version) | Build / package tool | Pack |
|---|---|---|---|---|
| app | `.` | Flutter 3.47.1 installed locally, Dart `^3.13.1` (`pubspec.yaml:22`) | `flutter` / pub (`pubspec.lock`) | stack-flutter |

No Flutter version pin (no `.fvmrc`); CI uses `channel: stable`. Platform folders: android, ios, web, windows, macos, linux.

## Architecture
- Entry: `lib/main.dart` → `lib/app/bootstrap.dart`. Reads `AppConfig.fromEnvironment`; invalid config or release without `MOCK_MODE=true` shows `lib/app/configuration_error_app.dart`; otherwise `ProviderScope(ReparaApp)`.
- `lib/app/`: `app.dart`, `theme/` (tokens, typography), `router/` (`app_router.dart`, `app_routes.dart`, `route_error_page.dart`).
- `lib/core/`: `config/app_config.dart`, `formatting/` (coordinates, protocol code masking, date), `widgets/` (status_chip, app_error_view, surface_card, flow_top_bar, step_progress, demo_badge, copy_code_button, ...).
- `lib/dev/design_system_gallery.dart`: route `/dev/design-system`, registered only when `kDebugMode`.
- `lib/features/<feature>/{domain,data,application,presentation}`:
  - `demands`: domain entities (incl. `DemandaSemelhante`), `failures/repara_failure.dart`, abstract `repositories/repara_repository.dart` (nearby, similar, register, `acompanhamento`); `data/mock/` (mock repository with in-memory registry, fixtures, scenarios); `application/` (Riverpod controllers/providers).
  - `map`: `application/` (`MapOriginController`, `MapOriginState`: aguardando, no usuário, em demonstração; one location read per open or action); `data/map_tile_source.dart` (`MapTileSource`, OSM tiles, demo only; `http.Client` wrapper for the failure notice; disk cache off); `domain/` (pure `map_projection.dart`, `MapRegion`; demo region constant `regiaoDemonstracao` is in `demands/data/mock/demo_layout.dart`); `presentation/pages/map_page.dart`, `widgets/repara_map_view.dart` (`ReparaMapView`, on `flutter_map`), `map_location_states.dart` (permission card), `latlng.dart`. `StylizedMapCanvas` is used only by the adjust-pin page.
  - `report`: capture (02), details (03), adjust-pin, similar demands (04), protocol/success (05). `application/` holds `ReportDraftController`, `ReportSubmissionController` (generation token, re-entrancy guard) and providers; `data/` holds the camera/GPS/gallery interfaces and the real adapters behind thin gateways (`camera`, `geolocator`, `image_picker`).
  - `tracking`: `AcompanhamentoDemanda` mock read model, in-memory `MeusProtocolosController`, pages `my_protocols_page` and `protocol_detail_page` (06).
- State/DI: Riverpod 3 (`AsyncNotifierProvider`, `NotifierProvider`; no `StateProvider`). `reparaRepositoryProvider` returns `MockReparaRepository` (ADR-001); camera, location and gallery providers use real adapters (ADR-002); `mapTileSourceProvider` (OSM, tests override it with a fake) and `mapOriginControllerProvider` (ADR-005).
- Routing: go_router with `StatefulShellRoute.indexedStack` (`/` map, `/protocolos` list) and a bottom nav; the report flow (`/report/capture|details|adjust-pin|similar|success`) and `/protocolos/:codigo` open full screen on the root navigator. Steps use push/pop; success has no back (`app_router.dart`).
- Integration: no backend, no API client, DTO, auth, persistence or codegen. HTTP only for raster tiles from `tile.openstreetmap.org` (demo only, ADR-005), via `flutter_map` 8.3.2 + `latlong2` 0.10.1 and `http` 1.6.0 (direct). This is the app's first network use; `INTERNET` is in the main manifest. Native plugins: `camera` 0.12.2, `image_picker` 1.2.4, `geolocator` 14.1.2 (`docs/DEPENDENCIES.md`, ADR-002). All business data (similarity, protocol code, queue, organ, and the demo demands generated around the map origin) is labeled mock (`DemoBadge`).

## Conventions to preserve
- pt-BR UI strings and error messages (`lib/core/config/app_config.dart`).
- Strict analyzer: strict-casts/inference/raw-types, extra lints (`prefer_final_locals`, `omit_local_variable_types`, `directives_ordering`, `unawaited_futures`, ...) in `analysis_options.yaml`.
- Typed failures at the data boundary (`ReparaFailure`); explicit loading/empty/error states (`nearby_demands_state.dart`).
- Tests mirror `lib/` under `test/`; shared helper `test/helpers/pump_app.dart`; mocktail for mocks.
- Mock data must never be shown as real: release builds refuse to start without explicit `MOCK_MODE=true`.

## Commands
| Area | Purpose | Command | Defined in |
|---|---|---|---|
| app | install | `flutter pub get` | CI workflow |
| app | run | `flutter run [--dart-define=MOCK_SCENARIO=empty\|error\|slow]` | `README.md` |
| app | demo release | `flutter build apk --release --dart-define=MOCK_MODE=true` | `app_config.dart` |
| app | format | `dart format --output=none --set-exit-if-changed .` | `.harness/quality.conf` |
| app | lint | `flutter analyze` | `.harness/quality.conf` |
| app | test | `flutter test` | `.harness/quality.conf` |
| repo | gates | `bash .claude/harness/quality.sh` | `.claude/harness/` |

CI: `.github/workflows/flutter-quality.yml` (pub get, format check, analyze, test, `git diff --check`).

## Testing
`flutter_test` + `mocktail`; tests mirror `lib/` under `test/` (app, core, features/{demands,map,report,tracking}, dev, `widget_test.dart`); hardware and map tiles are faked via `test/helpers/fakes/` (`FakeTileProvider`, `FakeLocationService`); `pumpApp` and `report_flow_scenarios` override both by default, so the suite makes no network request (AC-20). The full report flow is covered by `test/helpers/report_flow_scenarios.dart`, run by `test/integration_like/report_flow_test.dart` (in the gates) and `integration_test/report_flow_test.dart` (NOT RUN: needs a device or Windows Developer Mode). Manual device checks: `docs/DEVICE_CHECKLIST.md` (none executed yet).

## Environments and configuration
Compile-time `--dart-define` only, no `.env`. Variables: `MOCK_MODE` (bool; default `!kReleaseMode`), `MOCK_SCENARIO` (`success|empty|error|slow`; default `success`; invalid value throws `AppConfigError`). No secrets found.

## Risks and known issues
- Gates (`bash .claude/harness/quality.sh --skip build`) pass with an empty `.harness/quality.baseline`. The `build` gate is not configured.
- Not verified on a physical device or on iOS (no Xcode on Windows): camera, GPS, gallery, permission dialogs, flash (the `camera` plugin cannot report whether a flash exists, so 3 modes are always shown: AC-10 limitation), lifecycle release, temp-file deletion, map tiles in the release APK, map gestures and the map's location flow. See `docs/DEVICE_CHECKLIST.md` (section 11 for the map).
- Map tiles (ADR-005): OSM standard tiles are for dev and demo only. The OSMF policy forbids heavy use and distribution without agreement; production needs a keyed provider (Q2 leaves it for release). Each tile request reveals the viewed area and the device IP to OSMF. Disk cache is off (`DisabledMapCachingProvider`) and tile errors are never logged.
- Map `User-Agent` carries `com.example.repara` (Q8): the tile server may refuse it (403). Device check pending.
- Map UI: attribution is always visible, but with the sheet expanded on tight screens the "Registrar" CTA is hidden (decision to confirm). First GPS fix may take up to 20 s; the map waits in "Obtendo sua localização…" until then.
- Privacy latent risk: `LatLng.toString` (latlong2) prints the coordinate. The user's point must never reach logs, semantics or routes (`MapNoUsuario.toString` already omits it).
- Open product/risk items: R-10 (overlapping map pins; the demo layout is spaced for zoom >= 16 by AC-17, device check pending), R-11 (map sheet in extreme sizes), R-12 (user without a location cannot proceed; "choose on map" was not implemented), `applicationId` is still `com.example.repara`, `android:allowBackup` is default, iOS release builds need `BYPASS_PERMISSION_LOCATION_ALWAYS=1` (ADR-002/DEPENDENCIES.md), protocol codes in the mock are sequential (ADR-004 backend requirements), web/desktop are not targets for capture.
- Stale/legacy: `README.md` is the generic OpenCode harness text; `.opencode/`, `opencode.json`, `tool/quality.*` likely superseded by `.claude/harness`; `.github/modernize/java-upgrade/` is unrelated.
- Very new SDK floor (Dart ^3.13.1, Flutter >=3.47) with no version pin.

## Unknowns and questions
- Backend base URLs, auth, endpoints, error envelope: UNKNOWN (`docs/API_CONTRACT.md` is an empty template; no API client exists).
- Production tile provider, key, terms and price: UNKNOWN (Q2, release). `flutter_map`/`latlong2` vulnerability audit and maintenance activity: UNKNOWN (no pub.dev access; see `docs/DEPENDENCIES.md`).
- Should the legacy OpenCode files be removed? Should `integration_test` run in CI (needs a device/emulator)?
- Plan source of truth: `docs/IMPLEMENTATION_SPEC.md` (updated for the 6-screen prototype), progress in `docs/IMPLEMENTATION_PROGRESS.md`, task detail in `docs/specs/2026-11-16-prototipo-fluxo-completo.md`.

<!-- keep: everything below this line survives /harness-init refresh -->
## Team notes
