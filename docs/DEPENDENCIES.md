# Dependency decision record

This harness intentionally does not replace your `pubspec.yaml`.

Potential baseline choices (confirm existing packages and versions before adding):
- `dio` OR `http`: HTTP client; choose one.
- `flutter_riverpod`: only if Riverpod is selected for state management.
- `go_router`: only if go_router is selected for navigation.
- `flutter_secure_storage`: only if the documented auth flow requires persistent credential storage.
- `mocktail` OR `mockito`: test doubles; choose one.
- `integration_test`: Flutter SDK package for integration tests.

Do not install all candidates automatically. Ask the orchestrator to inspect `pubspec.yaml`, Flutter/Dart versions, and current architecture, then propose a minimal compatible set.

## Resolved for this project (2026-11-11, Phase 0)

Environment: Flutter 3.47.1 · Dart 3.13.1 (stable). Versions below are resolved versions
from `pubspec.lock`, not only `pubspec.yaml` constraints.

| Package | Resolved | Type | Justification |
|---|---|---|---|
| `flutter_riverpod` | 3.5.0 | direct, runtime | State management approved in `docs/IMPLEMENTATION_SPEC.md` §6.1: testable, `AsyncValue`, compile-safe overrides. Pulls transitive `riverpod` 3.5.0. |
| `go_router` | 18.1.4 | direct, runtime | Declarative routing approved in spec §6.1: guards and future deep links. |
| `intl` | 0.20.3 | direct, runtime | Required by `flutter_localizations` for the `pt_BR` locale. |
| `flutter_localizations` | SDK | direct, runtime | `pt_BR` Material localizations (back-button tooltip, etc.). SDK package; registered in `pubspec.yaml` per spec. |
| `cupertino_icons` | 1.0.9 | direct, runtime | Flutter template default; currently unused. Not removed in Phase 0 to keep the diff minimal; removal candidate for a later phase. |
| `flutter_test` | SDK | dev | Unit/widget tests. |
| `flutter_lints` | 6.0.0 | dev | Baseline analysis rules; already present in the template. |
| `mocktail` | 1.0.5 | dev | Approved deviation, see below. |
| `integration_test` | SDK | dev | Registered for later phases; no integration tests yet. |

Assets, not packages: `assets/fonts/Sora.ttf` (SIL OFL) is registered as the `Sora`
font family in the `pubspec.yaml` `fonts:` section and selected with `fontVariations`
in `lib/app/theme/typography.dart` (variable font weight), not installed as a font
package.

Deliberately not added: `dio`/`http` (no backend; no speculative endpoints),
`json_serializable`/`freezed` (no network serialization yet), `flutter_secure_storage`
(no auth flow yet), `camera`/`geolocator` (MVP uses fake capture/location services),
`flutter_map` (styled `CustomPaint` map). See spec §6.1.

## Added 2026-11-16 (T8, ADR-002): hardware packages

Explicitly approved by the user: `camera`, `image_picker`, `geolocator` (and only these). Versions are from `pubspec.lock`; facts below come from the pub cache (README, manifests, podspecs/Package.swift, LICENSE) of those exact versions. Anything not verified locally is UNKNOWN.

| Package | Resolved | Reason | Discarded alternatives | License (local LICENSE file) | Platforms used | Permissions required |
|---|---|---|---|---|---|---|
| `camera` | 0.12.2 (Android `camera_android_camerax` 0.7.6+1, iOS `camera_avfoundation` 0.11.1, `camera_web` 0.3.6) | Live preview, photo capture, flash. Always `enableAudio: false`. | `image_picker` camera source (no in-app preview or flash control); no SDK alternative. | BSD-3-Clause style (Flutter Authors; "Neither the name of Google Inc." clause) | Android (SDK 24+ per README), iOS 13.0+, web; app targets Android and iOS | Android `CAMERA`; iOS `NSCameraUsageDescription` (+ `NSMicrophoneUsageDescription`, see below) |
| `image_picker` | 1.2.4 (`image_picker_android` 0.8.13+25, `image_picker_ios` 0.8.13+15) | Choose a photo from the gallery. Android uses the system photo picker, so no storage permission. | `file_selector` (not a photo picker); `permission_handler` + custom gallery (redundant). | BSD-3-Clause style (Flutter Authors) | Android (minSdk 24 in plugin), iOS 15.0 (Package.swift) | iOS `NSPhotoLibraryUsageDescription`; Android none |
| `geolocator` | 14.1.2 (`geolocator_android` 5.2.1, `geolocator_apple` 2.4.3) | Position, accuracy, permission and service state, open settings. | `location` (fewer states exposed); `permission_handler` (redundant); `geocoding` (not approved, A-6). | MIT (Baseflow) | Android (minSdk `flutter.minSdkVersion`), iOS 11.0 (podspec) | Android `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`; iOS `NSLocationWhenInUseUsageDescription` |

Transitive packages added by these (versions from `pubspec.lock`, "required by" from each package's `pubspec.yaml` in the pub cache; licenses only where a local LICENSE file was read, else UNKNOWN). Desktop/web variants are unused on Android/iOS:

| Package | Version | Required by | License |
|---|---|---|---|
| `camera_platform_interface` | 2.15.0 | `camera` | UNKNOWN |
| `cross_file` | 0.3.5+5 | camera / image_picker | UNKNOWN |
| `file_selector_*` (linux, macos, windows, platform_interface 2.7.0) | see lock | `image_picker_*` | UNKNOWN |
| `flutter_plugin_android_lifecycle` | 2.0.35 | Android plugins | UNKNOWN |
| `geolocator_platform_interface` | 4.4.1 | `geolocator` | UNKNOWN |
| `geolocator_web` / `_windows` / `_linux` | see lock (linux 0.2.6) | `geolocator` | UNKNOWN |
| `args` | 2.7.0 | `camera_android_camerax` | BSD-3-Clause style (Dart authors) |
| `stream_transform` | 2.1.2 | `camera_android_camerax`, `camera_avfoundation`, `camera_platform_interface`, `camera_web` | UNKNOWN |
| `plugin_platform_interface` | 2.1.8 | `camera_platform_interface`, `image_picker_platform_interface`, `file_selector_platform_interface`, `geolocator_linux` | UNKNOWN |
| `http` | 1.6.0 | `image_picker_platform_interface`, `file_selector_platform_interface`, `package_info_plus` | UNKNOWN (library only; the app has no HTTP code) |
| `http_parser` 4.1.2, `mime` 2.1.0, `typed_data` 1.4.0 | lock | `http` family (not verified individually) | UNKNOWN |
| `package_info_plus` | 10.2.2 | `geolocator_linux` (desktop only) | UNKNOWN |
| `dbus` 0.7.15, `geoclue` 0.1.1, `gsettings` 0.2.8, `xdg_directories` 1.1.0 | lock | `geolocator_linux` (Linux only) | UNKNOWN |
| `ffi` 2.2.0, `win32` 6.4.0 | lock | `package_info_plus` (desktop only) | UNKNOWN |
| `ffi_leak_tracker` | 0.1.2 | `win32` 6.4.0 | BSD-3-Clause |
| `xml` | 7.0.1 | `dbus` 0.7.15 (Linux only) | MIT |
| `petitparser` | 7.0.2 | `xml` 7.0.1 | MIT |

Vulnerability audit and maintenance activity: UNKNOWN (no pub.dev access in this session).

Native Android (Gradle) dependencies, read from the plugins' `build.gradle` files in the pub cache:

| Dependency | Version | Pulled by | License |
|---|---|---|---|
| `com.google.android.gms:play-services-location` | 21.2.0 | `geolocator_android` 5.2.1 | Android Software Development Kit License (proprietary, Google; Fused Location Provider). License text not read locally; classification per task brief. |
| `androidx.camera:camera-core`, `camera-camera2`, `camera-lifecycle`, `camera-video` | 1.6.2 | `camera_android_camerax` 0.7.6+1 | UNKNOWN (androidx, normally Apache-2.0); `camera-video` comes along although the app never records video |
| `com.google.guava:guava` | 33.5.0-android | `camera_android_camerax` 0.7.6+1 | Apache-2.0 (not read locally) |

There is NO Gradle dependency verification in this repo (no `verification-metadata.xml` checks were configured or verified), so these native artifacts are not checksum/signature-pinned. Resolved transitive Gradle artifacts beyond the list above: UNKNOWN.

SDK compatibility (from each package `pubspec.yaml`): `camera` Dart ^3.12.0 / Flutter >=3.44.0; `image_picker` Dart ^3.11.0 / Flutter >=3.41.0; `geolocator` Dart ^3.5.0. All satisfied by Dart 3.13.1 / Flutter 3.47.1. No major-upgrade changelog needed (new additions, not upgrades). `camera` 0.12.x is the CameraX-based Android implementation; Android lifecycle is not handled by the plugin (README), so T9 must release the controller on `inactive`.

Native configuration:
- Android: `minSdk = flutter.minSdkVersion` is kept; plugins require 23 (camerax), 24 (image_picker_android) and the `camera` README says SDK 24+. Effective `minSdkVersion` in the merged debug manifest is 24 (targetSdk 36), so no override was needed.
- Real permissions of the RELEASE APK (verified 2026-11-17: `flutter build apk --release --dart-define=MOCK_MODE=true` exit 0, `app-release.apk` 48.9MB; merged manifest `build/app/intermediates/merged_manifests/release/processReleaseManifest/AndroidManifest.xml`; `aapt2 dump permissions` of the APK, build-tools 36.0.0):
  - `android.permission.CAMERA`, `android.permission.ACCESS_FINE_LOCATION`, `android.permission.ACCESS_COARSE_LOCATION` (declared by the app).
  - `android.permission.ACCESS_NETWORK_STATE` (transitive from androidx/play-services libraries; exact origin UNKNOWN). DECISION: keep. It is a normal, install-time permission that only reads connectivity state, exposes no personal data, and will be needed once there is a backend. Not declared by the app.
  - `com.example.repara.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` (signature-level, own package, added by androidx).
  - No `INTERNET` in release (only the Flutter debug/profile manifests add it); no `RECORD_AUDIO`, `WRITE_EXTERNAL_STORAGE`, `READ_EXTERNAL_STORAGE`, or `FOREGROUND_SERVICE_LOCATION`. Release also has `minSdkVersion=24`, `targetSdkVersion=36`, and `uses-feature` `camera.any`, `camera`, `camera.autofocus`, `location`, `location.gps` all `required="false"`.
- Merged debug manifest (`flutter build apk --debug`, re-run 2026-11-17 after adding `camera.any`): same permissions plus `INTERNET` (Flutter debug manifest). `uses-feature` `android.hardware.camera.any` is `required="false"` in the merged manifest (the app manifest uses `tools:replace="android:required"` because `camera_android_camerax` declares it as required). `GeolocatorLocationService` is declared with `foregroundServiceType="location"`; the `FOREGROUND_SERVICE_LOCATION` permission is NOT in the merged manifest (contrary to the geolocator README).
- Android manifest merge: `camera_android_camerax` 0.7.6+1 declares `RECORD_AUDIO` and `WRITE_EXTERNAL_STORAGE` (`maxSdkVersion="28"`) in its own `android/src/main/AndroidManifest.xml` (confirmed by reading the pub cache file). `READ_EXTERNAL_STORAGE` also appeared in the earlier debug merge: origem não localizada nos merges; remoção defensiva (possivelmente implícita por WRITE_EXTERNAL_STORAGE). All three are removed with `tools:node="remove"` in the app manifest. `geolocator_android` declares only the location foreground service, not the permission.
- Backup: `android:allowBackup` is not set in the manifest, so it is at the default (true). It must become `false` or get `dataExtractionRules`/`fullBackupContent` rules before any local persistence (drafts, tokens) is added.
- iOS: deployment target stays 15.0 (highest requirement is `image_picker_ios` 15.0). iOS could NOT be built here (Windows): `Info.plist` keys were verified by reading plugin READMEs only. `NSMicrophoneUsageDescription` is included because the `camera` README lists it as required without condition ("O Repara não usa o microfone; a câmera é aberta sem áudio."); `camera_avfoundation` requests the microphone (`CameraPermissionManager.swift#requestAudioPermission`) only when `enableAudio` is true, and its test `CameraPluginCreateCameraTests.swift` asserts no audio request with `enableAudio: false`. T9 must always pass `enableAudio: false` (with a test). No `NSLocationAlways*` keys and none must be added.
- iOS release flag (REQUIRED): every iOS release build must export `BYPASS_PERMISSION_LOCATION_ALWAYS=1` (e.g. `BYPASS_PERMISSION_LOCATION_ALWAYS=1 flutter build ipa`). The project uses SPM and `geolocator_apple` 2.4.3 `darwin/geolocator_apple/Package.swift` reads the environment variable (`== "1"`) and defines the macro. Archiving only through the Xcode GUI does not inherit the variable. After changing the flag run `flutter clean`. There is no iOS release script or CI in the repo (`.github/workflows/` has only `flutter-quality.yml`); recorded as a RELEASE PENDING item, no CI was created. T9 / physical iOS device must confirm that only "Durante o uso" (While Using) appears in the location prompt.

### Deviation: `mocktail`

Spec §Fase 0 originally said "não adicionar biblioteca de mocks" because app-facing
services would be hand-written fakes/spies. On 2026-11-11 the human approved adding
`mocktail` as a dev-only dependency. Hand-written fakes remain the default for
app-facing services (repositories, capture, location); `mocktail` is available for test
doubles where hand-rolling is impractical. No Phase 0 test uses it yet.
