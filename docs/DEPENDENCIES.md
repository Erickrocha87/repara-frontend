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

Assets, not packages: `assets/fonts/Figtree-Variable.ttf` (SIL OFL 1.1) is registered as the
`Figtree` font family in the `pubspec.yaml` `fonts:` section (weights 400, 500, 600, 700, 800,
all pointing to the same variable file) and selected with `fontVariations` in
`lib/app/theme/typography.dart` (variable font weight), not installed as a font package.
The license text is in `assets/fonts/OFL-Figtree.txt` (copyright: The Figtree Project Authors,
https://github.com/erikdkennedy/figtree). Source: `ofl/figtree/Figtree[wght].ttf` in
google/fonts (`main`, downloaded 2026-11-19; the static per-weight files are not published
there). Sora was replaced by Figtree on 2026-11-19 (spec `2026-11-18-redesign-cidadao-mapa`,
Q3, approved by the user); `assets/fonts/Sora.ttf` was removed.

Deliberately not added: `dio`/`http` (no backend; no speculative endpoints),
`json_serializable`/`freezed` (no network serialization yet), `flutter_secure_storage`
(no auth flow yet). See spec §6.1. Later reversed: `camera`/`geolocator` were added in T8 (ADR-002, section below) and `flutter_map` (with `latlong2`) in T1 of the real-map spec (ADR-005, "Added 2026-11-17" below); the styled `CustomPaint` map no longer exists.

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
  - No `INTERNET` in release (only the Flutter debug/profile manifests add it). Superseded in part by ADR-005 (`INTERNET` is now declared for the map tiles). No `RECORD_AUDIO`, `WRITE_EXTERNAL_STORAGE`, `READ_EXTERNAL_STORAGE`, or `FOREGROUND_SERVICE_LOCATION`. Release also has `minSdkVersion=24`, `targetSdkVersion=36`, and `uses-feature` `camera.any`, `camera`, `camera.autofocus`, `location`, `location.gps` all `required="false"`.
- Merged debug manifest (`flutter build apk --debug`, re-run 2026-11-17 after adding `camera.any`): same permissions plus `INTERNET` (Flutter debug manifest). `uses-feature` `android.hardware.camera.any` is `required="false"` in the merged manifest (the app manifest uses `tools:replace="android:required"` because `camera_android_camerax` declares it as required). `GeolocatorLocationService` is declared with `foregroundServiceType="location"`; the `FOREGROUND_SERVICE_LOCATION` permission is NOT in the merged manifest (contrary to the geolocator README).
- Android manifest merge: `camera_android_camerax` 0.7.6+1 declares `RECORD_AUDIO` and `WRITE_EXTERNAL_STORAGE` (`maxSdkVersion="28"`) in its own `android/src/main/AndroidManifest.xml` (confirmed by reading the pub cache file). `READ_EXTERNAL_STORAGE` also appeared in the earlier debug merge: origem não localizada nos merges; remoção defensiva (possivelmente implícita por WRITE_EXTERNAL_STORAGE). All three are removed with `tools:node="remove"` in the app manifest. `geolocator_android` declares only the location foreground service, not the permission.
- Backup: `android:allowBackup` was unset (default true) when this was written; since 2026-11-22 (T7) the main manifest sets `android:allowBackup="false"`.
- iOS: deployment target stays 15.0 (highest requirement is `image_picker_ios` 15.0). iOS could NOT be built here (Windows): `Info.plist` keys were verified by reading plugin READMEs only. `NSMicrophoneUsageDescription` is included because the `camera` README lists it as required without condition ("O Repara não usa o microfone; a câmera é aberta sem áudio."); `camera_avfoundation` requests the microphone (`CameraPermissionManager.swift#requestAudioPermission`) only when `enableAudio` is true, and its test `CameraPluginCreateCameraTests.swift` asserts no audio request with `enableAudio: false`. T9 must always pass `enableAudio: false` (with a test). No `NSLocationAlways*` keys and none must be added.
- iOS release flag (REQUIRED): every iOS release build must export `BYPASS_PERMISSION_LOCATION_ALWAYS=1` (e.g. `BYPASS_PERMISSION_LOCATION_ALWAYS=1 flutter build ipa`). The project uses SPM and `geolocator_apple` 2.4.3 `darwin/geolocator_apple/Package.swift` reads the environment variable (`== "1"`) and defines the macro. Archiving only through the Xcode GUI does not inherit the variable. After changing the flag run `flutter clean`. There is no iOS release script or CI in the repo (`.github/workflows/` has only `flutter-quality.yml`); recorded as a RELEASE PENDING item, no CI was created. T9 / physical iOS device must confirm that only "Durante o uso" (While Using) appears in the location prompt.

### Deviation: `mocktail`

Spec §Fase 0 originally said "não adicionar biblioteca de mocks" because app-facing
services would be hand-written fakes/spies. On 2026-11-11 the human approved adding
`mocktail` as a dev-only dependency. Hand-written fakes remain the default for
app-facing services (repositories, capture, location); `mocktail` is available for test
doubles where hand-rolling is impractical. No Phase 0 test uses it yet.

## Added 2026-11-17 (spec `2026-11-17-mapa-real-navegavel` T1, ADR-005): map packages

Explicitly approved by the user (Q1): `flutter_map` and `latlong2` and their transitives, at the versions `flutter pub add flutter_map latlong2` resolved (Flutter 3.47.1 / Dart 3.13.1). No existing package changed version (`pubspec.lock` diff is additions only). Licenses were read from the `LICENSE` file of each exact version in the pub cache. Vulnerability audit and maintenance activity: UNKNOWN (no pub.dev access).

| Package | Resolved | Type | Reason | License (local LICENSE file) |
|---|---|---|---|---|
| `flutter_map` | 8.3.2 (`^8.3.2`) | direct, runtime | Raster tile map in pure Dart widgets, testable with an injected `TileProvider`; no native SDK, no API key. | BSD-3-Clause |
| `latlong2` | 0.10.1 (`^0.10.1`) | direct, runtime | `LatLng` type required by `flutter_map`. Depends only on `intl` (already present). | Apache-2.0 |

Discarded alternatives: `google_maps_flutter` (API key in the binary, billing account, platform view that cannot be widget-tested) and `maplibre_gl` (native SDK, needs a style provider). See the spec's Design section.

New transitive packages (compared `pubspec.lock` before and after; "required by" is from the resolver output and the `pubspec.yaml` of `flutter_map` 8.3.2 where read):

| Package | Version | Required by | License |
|---|---|---|---|
| `dart_earcut` | 1.2.0 | `flutter_map` | MIT (JaffaKetchup) plus ISC notice (Mapbox) |
| `dart_polylabel2` | 1.0.0 | `flutter_map` | BSD-3-Clause style plus ISC notice (Mapbox) |
| `path_provider` | 2.1.6 | `flutter_map` (built-in tile cache; see below) | BSD-3-Clause style (Flutter Authors) |
| `path_provider_android` 2.3.1, `path_provider_foundation` 2.6.0, `path_provider_linux` 2.2.2, `path_provider_windows` 2.3.0, `path_provider_platform_interface` 2.1.3 | lock | `path_provider` | BSD-3-Clause style (Flutter Authors; copyright line read, clause text not read per file) |
| `simple_sparse_list` | 0.1.4 | `unicode` (`flutter pub deps --style=compact`, 2026-11-17) | BSD-3-Clause style (Andrew Mezoni) |
| `unicode` | 1.1.9 | `mgrs_dart` (via `proj4dart`, via `flutter_map`) | BSD-3-Clause style (Andrew Mezoni) |
| `proj4dart` | 3.0.0 | `flutter_map` | MIT |
| `mgrs_dart` | 3.0.0 | `proj4dart` | MIT |
| `wkt_parser` | 2.0.0 | `proj4dart` | MIT |
| `archive` | 4.7.1 | `unicode` | MIT |
| `jni` 1.1.2, `jni_flutter` 1.0.4+1, `jni_util` 1.0.0 | lock | `path_provider_android` 2.3.1 (`jni`, `jni_flutter`); `jni` requires `jni_util` | BSD-3-Clause (Google LLC / Dart authors) |
| `objective_c` | 9.5.0 | `path_provider_foundation` 2.6.0 | BSD-3-Clause style (Dart project authors; read from the `LICENSE` in the pub cache). Has a Dart build hook (`hook/build.dart`) that runs during the macOS/iOS build (native assets). |
| `code_assets` 1.2.1, `hooks` 2.0.2, `record_use` 0.6.0, `pub_semver` 2.2.1, `yaml` 3.1.4 | lock | native-assets chain from `objective_c` (`code_assets`, `hooks`, `pub_semver`); `hooks` requires `record_use`, `pub_semver`, `yaml`. `package_config` 3.0.0 comes from `jni`. | BSD-3-Clause style (Dart authors); `yaml` also carries an MIT notice (Kirill Simonov) |
| `posix` | 6.5.4 | `archive` (via `unicode`) | MIT |

The FFI plugin `jni` also enters `linux/flutter/generated_plugins.cmake` and `windows/flutter/generated_plugins.cmake` (generated files). Desktop is not a target of the app.

`path_provider_android` adds a new Android plugin (JNI-based) to the build; `path_provider_foundation` adds an iOS/macOS plugin. These are native code, but declare no Android permission (to be confirmed by the release APK permission check below).

Disk cache of tiles (read from `flutter_map` 8.3.2 source): `NetworkTileProvider` takes `cachingProvider`; when it is null, `NetworkTileImageProvider` falls back to `BuiltInMapCachingProvider.getOrCreateInstance()` (`lib/src/layer/tile_layer/tile_provider/network/image_provider/image_provider.dart`). On native platforms that cache is file-based, in `getApplicationCacheDirectory()/fm_cache` (`.../caching/built_in/impl/native/native.dart`); on web it is a no-op. So **tiles ARE cached on disk by default** on Android and iOS, honoring HTTP cache headers, and the cache can be cleared by the OS. To keep tiles in memory only, pass `cachingProvider: const DisabledMapCachingProvider()` to `NetworkTileProvider` (T5, `map_tile_source.dart`). Reason to disable: cached tiles reveal visited areas and ADR-002 requires a backup rule before persisting anything.

Native configuration changes (ADR-005):
- Android: `<uses-permission android:name="android.permission.INTERNET"/>` added to the main manifest (approved, Q3). No other permission added.
- iOS: `NSLocationWhenInUseUsageDescription` text now also mentions showing the map and nearby demands (approved, Q3). Tiles are HTTPS, so no App Transport Security change.
- Release APK permissions (verified 2026-11-17: `flutter build apk --release --dart-define=MOCK_MODE=true` exit 0, `app-release.apk` 55.1MB; `aapt2 dump permissions`, build-tools 36.0.0): `CAMERA`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `INTERNET` (new), `ACCESS_NETWORK_STATE` and `com.example.repara.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` (both as before). No other new permission; the new `path_provider_*` plugins add none.

## Added 2026-11-18 (spec `2026-11-17-mapa-real-navegavel` T5, ADR-005): `http` as a direct dependency

Explicitly approved by the user (2026-11-18). `flutter pub add http` only promoted the existing transitive `http` 1.6.0 to a direct dependency (`^1.6.0`): the `pubspec.lock` diff is the single line `dependency: transitive` to `direct main`; no package changed version.

| Package | Resolved | Type | Reason | License (local LICENSE file) |
|---|---|---|---|---|
| `http` | 1.6.0 (`^1.6.0`) | direct, runtime (tests also use `package:http/testing.dart`) | `flutter_map`'s `NetworkTileProvider` accepts an `http.Client`; the app wraps it (`map_tile_source.dart`) to detect real tile failures, because `silenceExceptions` hides them from `errorTileCallback`. Already pulled in by `flutter_map`, so no new transitive weight. Alternative: not silencing errors, rejected because `flutter_map` then calls `debugPrint` with the tile URL. | BSD-3-Clause (Dart project authors; `LICENSE` of `http-1.6.0` in the pub cache) |

This is the first HTTP client import in the app code, used for map tiles only (no backend, no API calls).

## Added 2026-11-22 (spec `2026-11-22-integracao-frontend-backend` T7, QB1, AC-14): `flutter_secure_storage`

Explicitly approved by the owner (QB1). `flutter pub add flutter_secure_storage` resolved `flutter_secure_storage` 11.2.0 (`^11.2.0`; Dart >=3.8, Flutter >=3.19). Facts below are from the pub cache files of that version.

| Item | Detail |
|---|---|
| Reason | Persist the refresh token, the `installationId` and the "sessao vinculada" flag across restarts (AC-14). The access token is never persisted. Alternatives: in-memory store (loses the session every run), own native Keystore/Keychain channel (new sensitive native code, discouraged by the spec). |
| License | BSD-3-Clause (`LICENSE`, "Copyright 2017 German Saprykin"). |
| Platforms used | Android (minSdk 24 in the plugin = the app's effective minSdk 24, no Gradle change; Java 17; native dep `com.google.crypto.tink:tink-android:1.23.0`) and iOS/macOS (`flutter_secure_storage_darwin` 0.4.3). Linux/web/Windows variants are pulled in but are not app targets. |
| New transitive packages | `flutter_secure_storage_darwin` 0.4.3, `_linux` 3.0.3, `_platform_interface` 2.1.1, `_web` 2.1.1, `_windows` 4.2.2. Licenses of these: UNKNOWN (not read). |
| Android storage | Value encrypted with AES-GCM, wrapping key in the Android Keystore, kept in SharedPreferences. App manifest sets `android:allowBackup="false"` (no cloud backup nor device-to-device transfer: the Keystore key does not migrate, so a restored file would be a dead session). The plugin default `resetOnError=true` would erase the stored data and return null if decryption fails (for example after a key loss), which would make the `SessionManager` register anew and overwrite a possibly linked session; the app therefore sets `AndroidOptions(resetOnError: false)` (`FlutterSecureStorageGateway.opcoesAndroid`): a decryption failure surfaces as `SessionStoreFailure`, the data is kept, and the `SessionManager` fails with a retryable `ReparaFailure` without creating a session or writing anything. Consequence: if the key is permanently lost the stored data stays unreadable (no automatic recovery; clear app data). |
| iOS storage | Keychain with `first_unlock_this_device` and `synchronizable: false` (no iCloud sync, no migration to another device). Not built or run here (no Xcode on Windows): UNKNOWN on device. |
| Risks | Rooted/jailbroken devices can still read the app's secrets; the Android build and a real read/write were NOT verified in this session; vulnerability audit and maintenance activity UNKNOWN (no pub.dev access). |

## Added 2026-11-22 (spec `2026-11-22-integracao-frontend-backend` T18, QB2, AC-29/AC-30): `google_sign_in`

Explicitly approved by the owner (QB2). `flutter pub add google_sign_in` resolved `google_sign_in` 7.2.0 (`^7.2.0`). Facts below are from the pub cache files of those versions.

| Item | Detail |
|---|---|
| Reason | Obtain the Google ID token that `POST /session/google` requires (BC, "Client implementation notes"). No alternative without a dependency (own native OAuth/Credential Manager code is sensitive and discouraged). |
| API used | `GoogleSignIn.instance.initialize(serverClientId:, nonce:)` then `authenticate(scopeHint: ['email','profile'])`, `account.authentication.idToken`, `signOut()`. In 7.x the nonce is accepted only in `initialize` (stored by the Android and iOS implementations and sent on each sign-in), so the adapter calls `initialize` on every attempt because the server nonce is new per attempt. The plugin docs say `initialize` must be called exactly once (otherwise "undefined behavior"); in the Android 7.2.19 and iOS 6.4.0 implementations it only stores fields and returns no event stream, so repeating it is harmless there (not verified on a device). |
| License | BSD-3-Clause ("Copyright 2013 The Flutter Authors", `LICENSE` of `google_sign_in-7.2.0`). Licenses of the other packages: not read (same Flutter-team publisher). |
| New transitive packages | `google_sign_in_platform_interface` 3.1.0, `google_sign_in_android` 7.2.19, `google_sign_in_ios` 6.4.0, `google_sign_in_web` 1.1.3, `google_identity_services_web` 0.3.3+1. |
| Platforms used | Android (minSdk 24, same as the app; native `androidx.credentials:credentials` 1.6.0, `androidx.credentials:credentials-play-services-auth` 1.6.0, `com.google.android.libraries.identity.googleid:googleid` 1.2.0 and `com.google.android.gms:play-services-auth` 21.6.0, as declared in `android/build.gradle.kts` of `google_sign_in_android` 7.2.19; needs Google Play services; the resolved versions of their own transitive artifacts, their licenses and the effect on APK size were NOT checked, nor was the Android build) and iOS (not built here: no Xcode; CocoaPods `GoogleSignIn` `>= 9.0, < 11.0` and `GTMSessionFetcher` `>= 3.4.0` per the `google_sign_in_ios` 6.4.0 podspec, also available through Swift Package Manager). Web is pulled in but is not an app target. |
| Native config | None added. Android: the plugin gets `serverClientId` from code; the Android OAuth client (final `applicationId` + SHA-1) must exist in Google Cloud. iOS: `GIDClientID` and the URL scheme need the iOS client id, which is NOT provisioned (nothing added). See `docs/DEVICE_CHECKLIST.md` section 11b. |
| Data handling | Token, e-mail and account never logged or stored by the app; the adapter signs out of the plugin right after obtaining the token. |
| Risks | Real sign-in NOT verified on a device; vulnerability audit and maintenance activity UNKNOWN (no pub.dev access); the repeated `initialize` noted above; `com.example.repara` makes the Android OAuth client impractical until the `applicationId` is final. |

## Added 2026-11-19 (spec `2026-11-18-redesign-cidadao-mapa` T14, AC-17): external service MapTiler (no new package)

Approved by the user (Q1, 2026-11-19). No `pubspec.yaml` change: the same `flutter_map` + `http` stack requests raster tiles from MapTiler when `--dart-define=MAP_TILE_KEY=<key>` is set; without it the app falls back to the OSM demo tiles.

| Item | Detail |
|---|---|
| Purpose | Raster map tiles, style "Streets v2" (`streets-v2`; trocado de Pastel para Streets v2 por decisao do usuario em 2026-11-19 (pastel ficou sem vida)); the same key is planned for geocoding (T17). |
| URL (verified in docs.maptiler.com/cloud/api/maps/) | `https://api.maptiler.com/maps/{mapId}/{tileSize}/{z}/{x}/{y}{scale}.{format}?key=KEY`; documented `tileSize` is `256`, `scale` is optional `@2x`. The app uses `.../streets-v2/256/{z}/{x}/{y}{r}.png?key=...` (`{r}` becomes `@2x` when the screen pixel ratio is >= 2). The page's examples use `streets-v4`; the id `streets-v2` is NOT mentioned on that page (UNKNOWN until a real request with the key succeeds: device/manual check; the Pastel id was verified with a real request on 2026-11-19, but the new style has NOT been). |
| Max zoom | UNKNOWN for raster; the app keeps 19 (same as OSM). |
| Data sent to MapTiler | MapTiler receives, per tile request: z/x/y (at street-level zoom this reveals the user's approximate location as soon as the map opens), the device IP, the `User-Agent` and the API key. Nothing else (no user id, no demand data). Disk cache is off. The release privacy notice MUST say so. |
| Key | Compile-time `--dart-define`; the key is PUBLIC: it is extractable from the APK. Restricting it by origin or app does NOT protect it on native clients (Dart `HttpClient` sends no `Origin`/`Referer`; `User-Agent` is spoofable), so do not rely on that. Mitigations: a dedicated key per app and per environment, limited to the services needed; hard quota cap plus usage alerts; a documented rotation procedure (new key per release, revoke the old one); a SEPARATE key for geocoding (T17); and for production, proxy tiles and geocoding through the backend so no key ships in the app. Never committed, logged, or in `toString`/errors. `MapTileSource` also keeps `silenceExceptions` true and `fallbackUrl` null, and refuses redirects, so the key URL never reaches `flutter_map` logs or another host. |
| Fallback (L5, product decision to revisit) | Without `MAP_TILE_KEY` the app ships OSM demo tiles. A release build without the key therefore conflicts with the OSMF tile policy: release builds MUST pass the key. |
| Attribution (docs.maptiler.com/guides/map-design/attribution/add-attribution/) | Text on every map: "© MapTiler" (link `https://www.maptiler.com/copyright/`) and "© OpenStreetMap contributors" (link `https://www.openstreetmap.org/copyright`). Free accounts also need the MapTiler logo (`https://api.maptiler.com/resources/logo.svg`, link `https://www.maptiler.com`). The app shows the text but the links are NOT tappable and the logo is NOT shown yet: the app has no link-opening package and adding one needs approval. Which plan the account uses is UNKNOWN. |
| Terms to review | MapTiler Cloud terms (maptiler.com/terms/cloud/): quotas, caching, commercial use, privacy notice before release. |
| Alternatives considered | OSM standard tiles (demo only, ADR-005), Stadia, CARTO, Mapbox: not chosen by the user. |

## Added 2026-11-19 (spec `2026-11-18-redesign-cidadao-mapa` T17, AC-22): MapTiler geocoding (no new package)

Approved by the user (Q2). No `pubspec.yaml` change: `MapTilerGeocodingSource` (`lib/features/map/data/maptiler_geocoding_source.dart`) uses the existing `http` package. It is the only place that knows the URL and the key.

| Item | Detail |
|---|---|
| Purpose | Address / neighborhood search on the map (design m02 "Buscar endereço ou bairro"). |
| Endpoint (verified in docs.maptiler.com/cloud/api/geocoding/, 2026-11-19) | `GET https://api.maptiler.com/geocoding/{query}.json?key=KEY`. Query params used: `language=pt`, `country=br`, `limit=5`, `autocomplete=true`, `proximity=lon,lat` (only when the map camera is ready). Documented but unused: `bbox`, `types`, `excludeTypes`, `fuzzyMatch`, `worldview`. The page also lists an EU endpoint (not used). |
| Response (verified) | GeoJSON `FeatureCollection` with `features[]` carrying `text`, `place_name`, `center`, `bbox`, `geometry`, `place_type`, `relevance`, `context`, plus top-level `attribution` (HTML links to MapTiler and OSM). The app reads only `text`, `place_name`, `center`, `bbox`; unknown fields are ignored; features without a valid `center` are dropped. |
| Status codes | Documented: 200, 400 (query too long or invalid params), 403 (key missing, invalid or restricted). 429 is NOT mentioned on that page; the app maps 429 to "limit exceeded" defensively. Any other non-200 (including 3xx, never followed) becomes "unavailable"; network errors and timeouts (8 s) become "no connection". |
| UNKNOWN (not stated on the page) | Exact order and meaning of `center` (`[lon, lat]` inferred from the example and from `proximity`) and of `bbox` (assumed GeoJSON `[west, south, east, north]`; invalid or inverted boxes are discarded); whether `pt` is an accepted `language` value (list truncated); accepted format of `country` (lowercase `br` assumed); maximum query length; rate limits; per-request billing and quota of the plan; whether storing or caching results is restricted (only note: feature ids are not stable across re-indexing, and the app stores nothing). Terms: maptiler.com/terms/cloud/ (not reviewed). |
| Data sent to MapTiler per search | The typed text (the person's own query, possibly an address), `proximity` (the centre of the map area already shown, rounded to 3 decimals, about 100 m; never the raw GPS reading unless it is the camera centre), the device IP, the `User-Agent` and the API key. Nothing else. The release privacy notice MUST say so. |
| Privacy controls | Minimum 3 characters, 450 ms debounce, one request in flight, stale responses discarded (generation token). The text is never logged, stored, cached or kept as history; keyboard suggestions and autocorrect are off in the field. Failures carry no URL, key, text or coordinate. No redirect is followed (the URL carries the key). |
| Key | `GEOCODING_KEY` (`--dart-define`), optional and validated like `MAP_TILE_KEY`; without it the app falls back to `MAP_TILE_KEY`; with neither, the search field is HIDDEN (no fake or disabled field). The key is public in the binary (see the tiles table above): use a SEPARATE key limited to geocoding in production, and proxy through the backend before a public release. |
| Attribution | Each response includes an `attribution` field (MapTiler and OSM). The app shows "© MapTiler © OpenStreetMap contributors" at the bottom of the results list. The links are not tappable (no link-opening package, see tiles). |
| How to run | `flutter run --dart-define=MAP_TILE_KEY=<key>` (the same key also feeds the search) or, with a separate key, add `--dart-define=GEOCODING_KEY=<key>`. Never commit the key. |
