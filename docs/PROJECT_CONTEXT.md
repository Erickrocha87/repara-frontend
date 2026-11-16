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
- `lib/core/`: `config/app_config.dart`, `formatting/`, `widgets/` (shared widgets: status_chip, app_error_view, surface_card, ...).
- `lib/dev/design_system_gallery.dart`: route `/dev/design-system`, registered only when `kDebugMode`.
- `lib/features/<feature>/{domain,data,application,presentation}`:
  - `demands`: domain entities, `failures/repara_failure.dart`, abstract `repositories/repara_repository.dart`; `data/mock/` (mock repository, fixtures, scenarios); `application/` (Riverpod controllers/providers).
  - `map`: `domain/` (regions), `presentation/pages/map_page.dart` + `widgets/`.
  - `report`: `domain/` drafts/results; presentation pages capture/details/review/success are Phase 0 stubs (`app_router.dart`).
- State/DI: Riverpod 3 (`AsyncNotifierProvider`, `NotifierProvider`; no `StateProvider`). `reparaRepositoryProvider` returns `MockReparaRepository` (`lib/features/demands/application/demands_providers.dart`).
- Routing: go_router; `/` MapPage with nested `report/capture|details|review|success`. Report steps use push/pop (not `go`); SuccessPage has no back button (comments in `app_router.dart`).
- Integration: none yet. No HTTP client, persistence, auth, or codegen.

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
`flutter_test` + `mocktail`; 33 test files mirroring `lib/` (app, core, features/{demands,map,report}, dev, `widget_test.dart`). `integration_test` is a dev dependency but no `integration_test/` directory exists. Dry run 2026-11-16: 190 passed, 2 failed.

## Environments and configuration
Compile-time `--dart-define` only, no `.env`. Variables: `MOCK_MODE` (bool; default `!kReleaseMode`), `MOCK_SCENARIO` (`success|empty|error|slow`; default `success`; invalid value throws `AppConfigError`). No secrets found.

## Risks and known issues
- Quality dry run (2026-11-16): format PASS, whitespace PASS, **lint FAIL** (21 issues, 1 warning, in uncommitted Phase 3 map code and tests), **test FAIL** (2 error-state tests: `map_page_test.dart` "renders error state no sheet com retry", `nearby_demands_sheet_test.dart` "renders error state with retry button"). Both baselined in `.harness/quality.baseline`.
- Phase 3 (map screen) work is uncommitted; `docs/specs/` untracked.
- Stale/legacy: `README.md` is the generic OpenCode harness text; `docs/IMPLEMENTATION_PROGRESS.md` says "no git" though git exists; `.opencode/`, `opencode.json`, `tool/quality.*` likely superseded by `.claude/harness`; `.github/modernize/java-upgrade/` is unrelated.
- Very new SDK floor (Dart ^3.13.1, Flutter >=3.47) with no version pin.

## Unknowns and questions
- Backend base URLs, auth, endpoints, error envelope: UNKNOWN (`docs/API_CONTRACT.md` is an empty template; no HTTP code exists).
- Is `integration_test` intended to be used? Should the legacy OpenCode files be removed?
- Plan source of truth: `docs/IMPLEMENTATION_SPEC.md`, progress in `docs/IMPLEMENTATION_PROGRESS.md` (Phases 0-2 done, Phase 3 map next).

<!-- keep: everything below this line survives /harness-init refresh -->
## Team notes
