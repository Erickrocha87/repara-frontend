# Frontend architecture baseline

## Scope
This repository contains the Flutter client only. Java owns business rules, persistence, authorization, and API behavior.

## Recommended feature-first layout

```text
lib/
  app/
    app.dart
    bootstrap.dart
    router/
    theme/
  core/
    config/
    network/
    errors/
    logging/
    widgets/
  features/
    <feature>/
      data/
        datasources/
        dto/
        repositories/
      domain/
        entities/
        repositories/
        usecases/
      application/
        controllers/
        providers/
      presentation/
        pages/
        widgets/
```

This is a target shape, not a mandate to restructure a working codebase. For small features, omit layers that add no value.

## As implemented (atualizado em 2026-11-18, mapa real)

```text
lib/
  main.dart                       # entry point; delega para bootstrap
  app/
    app.dart                      # ReparaApp (MaterialApp.router, pt_BR)
    bootstrap.dart                # ProviderScope + config + contenção de erros
    configuration_error_app.dart  # fallback quando AppConfig.fromEnvironment falha
    router/
      app_router.dart             # appRouterProvider, buildAppRouter (StatefulShellRoute)
      app_routes.dart             # AppRoutes: caminhos nomeados
      app_shell.dart              # AppShell + ReparaBottomNav (Mapa / Meus protocolos)
      route_error_page.dart       # erro de rota em pt-BR
    theme/                        # tokens, typography, app_theme (claro e captura)
  core/
    config/app_config.dart        # MOCK_MODE / MOCK_SCENARIO (--dart-define), guarda de release
    formatting/                   # plural, distance, coordinate, data_hora, codigo_protocolo
    widgets/                      # componentes compartilhados (botões, chips, DemoBadge, etc.)
  dev/design_system_gallery.dart  # /dev/design-system, só em debug
  features/
    demands/
      domain/                     # entities, failures, repositories/repara_repository.dart
      data/mock/                  # MockReparaRepository, fixtures, cenários, registro_mock, demo_layout (demandas de demonstração ao redor da origem)
      application/                # NearbyDemandsController, demands_providers
    map/
      domain/                     # MapRegion, map_projection (puro)
      application/                # MapOriginController/MapOriginState (aguardando, no usuário, demonstração)
      data/                       # MapTileSource (tiles OSM, só demonstração; ADR-005)
      presentation/               # pages/map_page.dart; widgets/repara_map_view.dart (flutter_map), map_location_states, map_marker, nearby_demands_sheet, latlng.dart
    report/                       # registro: captura -> detalhes -> duplicidade -> protocolo
      domain/                     # NovaOcorrenciaDraft, ResultadoEnvio, OrigemLocalizacao, AjustePino
      application/                # ReportDraftController/State, ReportSubmissionController/State, report_providers
      data/                       # interfaces de hardware, gateways finos e adaptadores reais
      presentation/
        pages/                    # capture, details, adjust_pin, similar_demands, success
        widgets/                  # capture_*, details_*, category_picker_sheet, similar_demand_card
    tracking/                     # acompanhamento de protocolo e "Meus protocolos"
      domain/                     # AcompanhamentoDemanda, StatusOcorrencia, etapas derivadas, OcorrenciaResumo
      application/                # MeusRegistrosController (paginado por cursor; substituiu MeusProtocolosController), tracking_providers
      # Camada HTTP: lib/core/api (ApiClient, falhas), lib/core/session (sessão de dispositivo), demands/data/http (HttpReparaRepository), ADR-007
      presentation/
        pages/                    # my_protocols_page, protocol_detail_page
        widgets/                  # protocol_summary_card, protocol_timeline
```

### Rotas

`StatefulShellRoute.indexedStack` com dois ramos: `/` (`MapPage`) e `/protocolos` (`MyProtocolsPage`). O `AppShell` põe a bottom nav por cima; trocar de aba preserva a origem (posição ou demonstração) e a seleção do mapa. A leitura de localização para ao sair da aba do mapa e é retomada ao voltar (`AppShell`, `MapOriginController.retomar`).

- `/report/*` e `/protocolos/:codigo` usam o navegador raiz (`parentNavigatorKey`): tela cheia, sem bottom nav.
- Dentro do fluxo de registro, a navegação entre etapas usa push/pop ou `pushReplacement`. Nunca `context.go` entre etapas (restrição M-2, registrada em `app_router.dart`). `go` só sai ou entra no fluxo (mapa, Meus protocolos, Protocolo); entre etapas é sempre push/pop/`pushReplacement`.
- A tabela completa de rotas está em `docs/IMPLEMENTATION_SPEC.md` §6.3.

### Camada de dados do registro (`features/report/data`)

- Interfaces de hardware com estados selados: `LocationService`, `CameraSession` e `GalleryPicker`.
- Implementações reais: `GeolocatorLocationService`, `CameraPluginSession` e `ImagePickerGallery`.
- Os plugins (`camera`, `image_picker`, `geolocator`) só são importados pelos gateways finos (`camera_gateway.dart`, `geolocator_gateway.dart`, `image_picker_gateway.dart`). Os testes isolam o plugin trocando o gateway por um fake de `test/helpers/fakes/`.
- `FotoTemporaria` lê os bytes e apaga o arquivo temporário; nem caminho nem bytes são logados.

### Mock e providers

- Os providers de dados de negócio só têm implementação mock: `reparaRepositoryProvider` devolve `MockReparaRepository` (ADR-001 em `docs/DECISIONS.md`).
- Os providers de hardware (`locationServiceProvider`, `cameraSessionProvider`, `galleryPickerProvider`) apontam para os adaptadores reais (ADR-002). Testes sobrescrevem esses providers com fakes.
- Não há cliente de API, DTO ou endpoint. A única rede é o tile do mapa (`MapTileSource`, só demonstração, ADR-005); o contrato de backend segue como UNKNOWN em `docs/API_CONTRACT.md`.
- `mapTileSourceProvider` (tiles) e `mapOriginControllerProvider` (origem do mapa) ficam em `features/map`. Testes sobrescrevem os tiles com `FakeTileProvider`, sem rede (AC-20).

### Decisões

As decisões de arquitetura ficam em `docs/DECISIONS.md`: ADR-001 (providers de dados só mock), ADR-002 (pacotes e permissões nativas), ADR-003 (origem do local da ocorrência), ADR-004 (protocolo anônimo e requisitos para o backend) e ADR-005 (mapa real: pacote, tiles OSM só para demonstração, `INTERNET` e leitura única de localização). Consulte o registro, não uma cópia deste arquivo.

## Dependency direction

`presentation -> application -> domain`
`data -> domain`
`app/bootstrap -> concrete implementations`

Domain must not import Flutter UI, HTTP clients, or serialization libraries.

## Defaults to decide explicitly
Decided for this project on 2026-11-11 (Phase 0); rationale in `docs/DEPENDENCIES.md` and spec §6.1:

- State management: Riverpod (`flutter_riverpod` 3.5.0). Controllers/providers live in `features/<feature>/application/` as features gain state.
- Navigation: go_router 18.1.4 (declarative, guarded routes in `lib/app/router/`).
- HTTP: no API client. `http` is used only for the map's OSM tiles (ADR-005, approved). The backend does not exist; no API client is added until `docs/API_CONTRACT.md` documents endpoints.
- Test doubles: hand-written fakes for app-facing services; dev-only `mocktail` for impractical cases (approved deviation).
- Environment configuration: compile-time `--dart-define` (`MOCK_MODE`, `MOCK_SCENARIO`) for non-secret values, validated at startup by `AppConfig.fromEnvironment`; mock mode is refused in release builds. No client-side secret storage.
- Locale: `pt_BR` with `flutter_localizations`/`intl`.

Map (ADR-005, 2026-11-17): `flutter_map` with OSM raster tiles, demo only; the styled `CustomPaint` map (`StylizedMapCanvas`) stays only in the adjust-pin page. Camera, gallery and location (decided on 2026-11-16, ADR-002): the real `camera`, `image_picker` and `geolocator` plugins behind the gateways above.

Still to decide explicitly: serialization approach (only once a network contract exists).
