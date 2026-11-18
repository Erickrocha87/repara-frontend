---
status: INITIALIZED
mode: brownfield
generated: 2026-11-16
packs: [stack-flutter]
---
# Project context

## Summary
Repara: citizen app to report urban problems (`pubspec.yaml:2`). This repo is the Flutter frontend only. The backend is a separate Java app that does not exist yet (`docs/IMPLEMENTATION_PROGRESS.md`, `README.md`); the app runs on mock data. UI copy is pt-BR; domain identifiers are Portuguese (demanda, categoria, coordenada).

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
  - `map`: `domain/` (regions, pure `map_projection.dart`), `presentation/pages/map_page.dart` + `widgets/`.
  - `report`: capture (02), details (03), adjust-pin, similar demands (04), protocol/success (05). `application/` holds `ReportDraftController`, `ReportSubmissionController` (generation token, re-entrancy guard) and providers; `data/` holds the camera/GPS/gallery interfaces and the real adapters behind thin gateways (`camera`, `geolocator`, `image_picker`).
  - `tracking`: `AcompanhamentoDemanda` mock read model, in-memory `MeusProtocolosController`, pages `my_protocols_page` and `protocol_detail_page` (06).
- State/DI: Riverpod 3 (`AsyncNotifierProvider`, `NotifierProvider`; no `StateProvider`). `reparaRepositoryProvider` returns `MockReparaRepository` (ADR-001); camera, location and gallery providers use real adapters (ADR-002).
- Routing: go_router with `StatefulShellRoute.indexedStack` (`/` map, `/protocolos` list) and a bottom nav; the report flow (`/report/capture|details|adjust-pin|similar|success`) and `/protocolos/:codigo` open full screen on the root navigator. Steps use push/pop; success has no back (`app_router.dart`).
- Integration: none with a backend. No HTTP client, persistence, auth, or codegen. Native plugins: `camera` 0.12.2, `image_picker` 1.2.4, `geolocator` 14.1.2 (`docs/DEPENDENCIES.md`, ADR-002). All business data (similarity, protocol code, queue, organ) is labeled mock (`DemoBadge`).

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
`flutter_test` + `mocktail`; tests mirror `lib/` under `test/` (app, core, features/{demands,map,report,tracking}, dev, `widget_test.dart`); hardware is faked via `test/helpers/fakes/`. The full report flow is covered by `test/helpers/report_flow_scenarios.dart`, run by `test/integration_like/report_flow_test.dart` (in the gates) and `integration_test/report_flow_test.dart` (NOT RUN: needs a device or Windows Developer Mode). Manual device checks: `docs/DEVICE_CHECKLIST.md` (none executed yet).

## Environments and configuration
Compile-time `--dart-define` only, no `.env`. Variables: `MOCK_MODE` (bool; default `!kReleaseMode`), `MOCK_SCENARIO` (`success|empty|error|slow`; default `success`; invalid value throws `AppConfigError`). No secrets found.

## Risks and known issues
- Gates (`bash .claude/harness/quality.sh --skip build`) pass with an empty `.harness/quality.baseline`. The `build` gate is not configured.
- Not verified on a physical device or on iOS (no Xcode on Windows): camera, GPS, gallery, permission dialogs, flash (the `camera` plugin cannot report whether a flash exists, so 3 modes are always shown: AC-10 limitation), lifecycle release, temp-file deletion. See `docs/DEVICE_CHECKLIST.md`.
- Open product/risk items: R-10 (overlapping map pins), R-11 (map sheet in extreme sizes), R-12 (user without a location cannot proceed; "choose on map" was not implemented), `applicationId` is still `com.example.repara`, `android:allowBackup` is default, iOS release builds need `BYPASS_PERMISSION_LOCATION_ALWAYS=1` (ADR-002/DEPENDENCIES.md), protocol codes in the mock are sequential (ADR-004 backend requirements), web/desktop are not targets for capture.
- Stale/legacy: `README.md` is the generic OpenCode harness text; `.opencode/`, `opencode.json`, `tool/quality.*` likely superseded by `.claude/harness`; `.github/modernize/java-upgrade/` is unrelated.
- Very new SDK floor (Dart ^3.13.1, Flutter >=3.47) with no version pin.

## Unknowns and questions
- Backend base URLs, auth, endpoints, error envelope: UNKNOWN (`docs/API_CONTRACT.md` is an empty template; no HTTP code exists).
- Should the legacy OpenCode files be removed? Should `integration_test` run in CI (needs a device/emulator)?
- Plan source of truth: `docs/IMPLEMENTATION_SPEC.md` (updated for the 6-screen prototype), progress in `docs/IMPLEMENTATION_PROGRESS.md`, task detail in `docs/specs/2026-11-16-prototipo-fluxo-completo.md`.

<!-- keep: everything below this line survives /harness-init refresh -->
## Team notes
