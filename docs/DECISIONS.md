# Architecture decisions

Short records of durable decisions, newest first. One entry per decision.
Task history does not belong here.

## ADR-006: Map v2: MapTiler raster tiles and geocoding, Dart clustering, anonymous entry (redesign phase A)
- Date: 2026-11-19
- Status: accepted (explicit user approval in `/feature` of spec `2026-11-18-redesign-cidadao-mapa`; supersedes the "OSM only" parts of ADR-005 when a key is configured)
- Context: the OSM standard tiles looked poor and may not be distributed publicly (OSMF policy). The user chose MapTiler (Streets v2 Pastel, later changed to Streets v2: trocado de Pastel para Streets v2 por decisao do usuario em 2026-11-19 (pastel ficou sem vida)) for tiles and for address search, and asked for the Entrar/Conta screens with anonymous access only.
- Decision:
  - Tiles: `MapTileSource.maptiler(chave)` (raster, 256 px with `@2x` on screens with pixel ratio >= 2, `streets-v2`; trocado de Pastel para Streets v2 por decisao do usuario em 2026-11-19 (pastel ficou sem vida). The new style is NOT yet verified with a real request; the Pastel id was verified on 2026-11-19). Chosen by `MAP_TILE_KEY` (`--dart-define`); without the key the app falls back to the OSM demo source of ADR-005 (with its dessaturation filter, no retina, no prefetch). `MapTileSource` stays the only place that knows the URL and the key. Rejected for now: vector tiles (`vector_map_tiles`, `maplibre_gl`): new packages and a heavier stack; revisit if the raster quality is not enough.
  - Key handling: the key is public once compiled (extractable from the APK; Dart's `HttpClient` sends no `Origin`/`Referer`, so restriction by origin does not protect it). Never committed, never in `toString`, errors, headers or logs; redirects are not followed; `silenceExceptions` and `fallbackUrl == null` must stay so flutter_map never prints the URL. Mitigations to do outside the code: hard quota and alerts, a dedicated key per app/environment, a separate `GEOCODING_KEY`, rotation, and for production a backend proxy for tiles and geocoding.
  - Geocoding: MapTiler Geocoding API behind `GeocodingSource` (domain interface) and `MapTilerGeocodingSource` (only place with URL and key). Optional `GEOCODING_KEY`, falling back to `MAP_TILE_KEY`; without any key the search field is hidden. Sends the typed text, the camera center rounded to 3 decimals (about 100 m), IP, User-Agent and the key; the text and coordinates are never logged or stored; debounce 450 ms, minimum 3 characters, stale responses discarded.
  - Privacy: at map open, the first tile requests reveal the user's approximate location to MapTiler; the release privacy notice must say so. A release build without the key ships OSM demo tiles (forbidden for public distribution by OSMF): release builds must pass the key.
  - Clustering: pure Dart in `lib/features/map/domain/agrupamento.dart` (deterministic, no overlap of drawn boxes), recomputed only at the end of a movement or on integer zoom change, and only for points inside the viewport (O(n^3) worst case). No clustering package.
  - Adjust pin: real map with a fixed center pin (selection mode of `ReparaMapView`), 100 m limit from the original GPS reading (ADR-003) in the UI and in `ReportDraftController`, plus N/S/L/O 10 m nudge buttons as the non-drag alternative.
  - Entrar/Conta: `AcessoController` keeps an in-memory "anonymous" flag that only lets the user pass; no token, no persistence, no credentials. The Google button starts no flow and says it is unavailable. Real auth and persistence wait for the backend contract (`docs/API_CONTRACT.md` Authentication is UNKNOWN) and phase D.
  - Fonts: Figtree (OFL) replaces Sora as a bundled variable font (`wght` axis); no `google_fonts` package.
  - Status label: "Em andamento" (backend `EM_ANDAMENTO`) replaces "Encaminhada" as the status label; "Encaminhada" survives only as a tracking timeline step until phase C.
- Consequences:
  - A second external service (MapTiler) receives tile and search requests; attribution links and, for free plans, the MapTiler logo are still pending (no link-opening package approved).
  - Tokens are global: the report and tracking screens changed colors before phases B and C.
  - Open: ADR-005 `applicationId`/User-Agent (Q8), key restrictions and quotas in the MapTiler dashboard, device verification (`docs/DEVICE_CHECKLIST.md`), `MAP_TILE_KEY`/`GEOCODING_KEY` in the release pipeline.

## ADR-005: Real map with flutter_map, OpenStreetMap demo tiles, INTERNET permission and single location read
- Date: 2026-11-17
- Status: accepted (explicit user approval for the packages, the permission and the OSM demo provider; OSM standard tiles are for development and demo only)
- Context: screen 01 needs a navigable map with real tiles centered on the user (spec `2026-11-17-mapa-real-navegavel`, Q1 to Q3, AC-21). This is the first network access of the app and the first time tile requests can reveal the user's area to a third party.
- Decision:
  - Package: add `flutter_map` 8.3.2 and `latlong2` 0.10.1 (and transitives, listed with licenses in `docs/DEPENDENCIES.md`). Pure Dart rendering, no native map SDK, no API key, and widget-testable with an injected `TileProvider`. Rejected: `google_maps_flutter` (key in the binary, billing account, platform view) and `maplibre_gl` (native SDK, style provider).
  - Tile provider: the standard OpenStreetMap tile server, for development and demo only, with no key. It must be configured in one place (`mapTileSourceProvider`). The visible attribution "© OpenStreetMap contributors" is mandatory and must never be covered by other UI. Requests must carry a `User-Agent` that identifies the app (`userAgentPackageName`, currently `com.example.repara`, a weak identifier until the `applicationId` changes, Q8). No prefetch or bulk download. The OSMF tile usage policy forbids heavy use without an agreement, so a keyed provider (or own server) is required before any public distribution; its key would be public in the binary (restrict it per app, pass it with `--dart-define`, never commit it).
  - Privacy of tiles: every z/x/y request tells the tile server the area being viewed and the device IP. Nothing else is sent by the app. The user's coordinate is never logged, persisted or put in a URL beyond the tile grid. This is accepted for the demo and must be revisited for production (provider choice, privacy notice).
  - Disk cache: `flutter_map` 8.3.2 caches tiles on disk by default on Android and iOS (`BuiltInMapCachingProvider`, `fm_cache` under the application cache directory). The cache directory is excluded from Android and iOS automatic backup, so the remaining risk is local presence of the data (forensics, root): cached tiles reveal visited areas. The tile provider must therefore be created with `cachingProvider: const DisabledMapCachingProvider()` (memory only). Verified by reading the package source (see `docs/DEPENDENCIES.md`).
  - Tile errors are never logged: `flutter_map` calls `debugPrint` with the z/x/y tile URL on errors, also in release. Mitigation: `silenceExceptions` plus an own `errorTileCallback` that logs nothing (spec T5). The tile URL template must be `https` and must not use the `{s}` subdomain placeholder.
  - Offline notice (note 2026-11-18, `http` declared as a direct dependency with explicit user approval): with `silenceExceptions` the `errorTileCallback` never fires for real network failures, so the "no internet" notice (AC-6) would never show. The real tile provider therefore gets an own `http.Client` wrapper that calls `onTileFailure` on a network exception or an HTTP status >= 400 (at most once until a successful request resets it) and rethrows an error without the URL. It logs nothing. The default `RetryClient` is no longer used: a failed tile is tried once.
  - Android: add `android.permission.INTERNET` to the main manifest (until now only the Flutter debug and profile manifests had it). No other permission is added. This supersedes the ADR-002 consequence "release has no INTERNET".
  - iOS: `NSLocationWhenInUseUsageDescription` now says the location is used, only while the app is open, to show the map and nearby demands and to mark the occurrence. Tiles are HTTPS, so no ATS exception and no new key.
  - Location on the map: the map reads the location once per opening or user action (first `LocationPronto`), without prompting the OS dialog on open (`pedirPermissao: false`), and cancels the subscription on the first reading, when the report flow starts and on dispose. There is no continuous GPS with the map in the background. This complements the ADR-002 note about continuous GPS only while the capture screen is open.
- Consequences:
  - The app now makes network calls (tiles only). Offline, the map shows a neutral background and a notice, and pins and the user dot still render.
  - Tests must never reach the network: they use a fake `TileProvider` (T5).
  - The release APK must be rechecked for permissions (expected: previous set plus `INTERNET`).
  - Major upgrades of `flutter_map` change camera, marker and projection APIs; pin to the `^8` major and anchor pin placement in tests (AC-16).
  - Open items: provider with key and terms for production, `applicationId` change, an in-app attribution link (needs `url_launcher`, not approved).

## ADR-004: Protocolo de acompanhamento anônimo: requisitos para o backend e limites do protótipo
- Date: 2026-11-17
- Status: accepted (requisitos para o backend; nada disto existe hoje, o app roda em mock)
- Context: o envio devolve um código de protocolo que é a ÚNICA forma de acompanhar uma ocorrência anônima (spec `2026-11-16-prototipo-fluxo-completo`, T13 a T16; achados de segurança M-1, L-1 a L-7 e de revisão M6, L-4). No protótipo o código é `REP-DEMO-NNNNNN`, sequencial e fictício; isso NÃO é um modelo para o backend.
- Decision (requisitos para o backend):
  - O código é gerado NO SERVIDOR com CSPRNG, com pelo menos 80 bits de entropia (ex.: base32 de 16 ou mais caracteres). O cliente nunca gera nem deriva o código; o contador do mock é só demonstração.
  - A consulta por código tem limite de tentativas (por IP/dispositivo e global) e resposta uniforme para código inexistente (mesmo status, corpo e tempo aproximado).
  - O código serve só para LEITURA: nunca autoriza escrita (cancelar, editar, somar relato).
  - O envio leva uma chave de idempotência por rascunho, reutilizada nos reenvios ("Tentar novamente", reentrada). Sem ela, um envio em voo cancelado na UI (ver abaixo) ou repetido por falha de rede pode duplicar a ocorrência.
  - `demandaExistenteId` é validado no servidor: demanda ativa, da mesma categoria e dentro do raio da categoria. O cliente não é confiável.
- Decision (limites do cliente, documentados e não implementados):
  - Cancelamento: `ReportSubmissionController.reiniciar()` descarta o resultado de uma operação em voo só na UI (token de geração). Um envio já em andamento pode ter sido registrado no repositório (o mock registra); o código dele não é exibido. A defesa de verdade é a chave de idempotência acima.
  - O código aparece na URL `/protocolos/<codigo>`. No web (fora de alvo: ver ADR-002) ele poderia vazar por histórico, `Referer` e mensagens de erro do go_router (sec L-6). Em Android e iOS a rota não é pública. Se o web virar alvo, o código deve sair do path (ex.: corpo de POST) e `Referrer-Policy: no-referrer` deve ser definido.
  - `Clipboard.setData` não marca o conteúdo como sensível (sec L-7): no Android o texto fica visível a apps com acesso ao clipboard e a prévias do sistema. Aceito no protótipo, pois a cópia é uma ação explícita do usuário; reavaliar com backend real.
  - Durante a tela de Protocolo o rascunho (foto e coordenada) segue em memória até a saída ("Voltar ao mapa", voltar do sistema, "Acompanhar demanda") ou o início de um novo registro (sec L-3). Nada é persistido em disco. Limpar antes exigiria reconstruir a Detalhes empilhada, que redirecionaria.
  - Voltar de Detalhes à captura e tirar outra foto reaproveita a coordenada já fixada no rascunho; só "Refazer foto" limpa a localização (AC-15, achado M6 da revisão). Comportamento previsto, não bug.
  - "Acompanhar demanda" usa `go` para `/protocolos/<codigo>`: a pilha do registro é substituída e voltar do detalhe cai em Meus protocolos, não no Protocolo (que já limpou tudo).
  - `toString` de `ResultadoEnvio`, `RegistroMock` e `Enviado` mascara o código (`REP-…23`, `mascararCodigo`) para não ir a logs; a UI mostra o código inteiro de propósito.
  - Logs e observadores (sec L-3): o argumento de `acompanhamentoProvider` é o código inteiro. Qualquer `ProviderObserver`, crash reporter ou log de DevTools futuro que imprima o argumento da family deve mascará-lo com `mascararCodigo`. O formato do `:codigo` da rota é validado (`^[A-Z0-9-]{1,40}$`, `codigoProtocoloValido`) antes de consultar o repositório; entrada malformada devolve a mesma falha curada de "código desconhecido", sem ecoar a entrada (sec L-2).
  - `SelectableText` (sec L-4): o código na tela de Acompanhamento é selecionável, e a barra de seleção do sistema pode compartilhá-lo. Os "recentes" do Android também mostram a tela sem `FLAG_SECURE`. Aceito no protótipo (o código é do próprio usuário, na tela dele); reavaliar com backend real.
  - Dados de demonstração no Acompanhamento (reviewer L4): os relatos do `RegistroMock` são a foto do momento do envio (não acompanham relatos de outras pessoas depois); o status e a etapa são derivados dos dias em aberto pelo mock (ex.: 14 dias vira "em andamento") e podem contradizer o status da mesma demanda no mapa, por isso o chip leva o selo "Demonstração" (sec L-1). A regra do mock não muda. "Tentar novamente" também aparece para código inexistente: cosmético, pois o tipo de falha próprio de "não encontrado" é UNKNOWN no contrato.
- Consequences: a API real precisa ser desenhada com estes requisitos antes de `docs/API_CONTRACT.md` ganhar entradas. Até lá, o código do mock é demonstração e a tela sempre leva o selo "Demonstração".

## ADR-003: Origem do local da ocorrência no fluxo de registro
- Date: 2026-11-17
- Status: accepted
- Context: a captura grava a coordenada junto com a foto (spec `2026-11-16-prototipo-fluxo-completo`, AC-9, AC-10, AC-14, AC-15). Achados de revisão (segurança M-1, M-2, L-1 a L-3) pediram regras explícitas.
- Decision:
  - A galeria usa a posição ATUAL do aparelho, não a de onde a foto foi tirada; Detalhes avisa isso ("Local: sua posição atual, mesmo em fotos da galeria"). Um backend futuro pode registrar a origem "galeria" no envio.
  - "Refazer foto" limpa foto e localização (coordenada, leitura do GPS, precisão e origem) e mantém categoria e descrição; a captura relê o GPS. O "voltar" de Detalhes preserva tudo.
  - Uma leitura nova do GPS não sobrescreve um ajuste manual do pino (origem "ajustada"); o ajuste só cai ao limpar a localização ou descartar o rascunho.
  - O deslocamento do pino é limitado a 100 m da leitura do GPS na tela de ajuste E em `ReportDraftController.ajustarLocalizacao` (defesa em profundidade).
- Consequences: o backend futuro NÃO deve confiar no cliente: deve revalidar o deslocamento (<= 100 m da leitura do GPS, o que exige receber a leitura original ou a distância), o EXIF e o tamanho da foto e o tamanho/conteúdo da descrição (L-2, L-3). Hoje o protótipo não envia nada (sem backend); `docs/API_CONTRACT.md` segue sem contrato.

## ADR-002: Pacotes camera, image_picker e geolocator e permissões nativas mínimas
- Date: 2026-11-16
- Status: accepted (aprovação explícita do usuário para estes três pacotes e nenhum outro)
- Context: o fluxo de reporte precisa de preview e captura de foto, escolha de foto da galeria e posição GPS com precisão (spec `2026-11-16-prototipo-fluxo-completo`, T8/T9, AC-23). Não há alternativa no SDK Flutter.
- Decision:
  - Adicionar `camera`, `image_picker` e `geolocator` (versões resolvidas em `docs/DEPENDENCIES.md`). Não adicionar `permission_handler` (os três plugins já tratam permissão) nem `geocoding`.
  - Android: o app declara 3 permissões (`CAMERA`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`). O APK de release também traz, por dependências transitivas (androidx/play-services), `ACCESS_NETWORK_STATE` e a permissão de assinatura `com.example.repara.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` (lista real em `docs/DEPENDENCIES.md`). Decisão explícita: manter `ACCESS_NETWORK_STATE` (permissão normal, concedida na instalação, só lê o estado da rede, sem dado pessoal; removê-la arriscaria quebrar as bibliotecas que a usam e o app ainda precisará dela com o backend). `RECORD_AUDIO` e `WRITE_EXTERNAL_STORAGE` (`maxSdkVersion="28"`) são declaradas no manifest do plugin `camera_android_camerax` 0.7.6+1; `READ_EXTERNAL_STORAGE` tem origem não localizada nos merges; remoção defensiva (possivelmente implícita por WRITE_EXTERNAL_STORAGE). Todas são removidas com `tools:node="remove"`. Sem localização em segundo plano e sem permissão de armazenamento (o `image_picker` usa o photo picker). `uses-feature` de câmera (inclui `camera.any`, com `tools:replace` porque o plugin `camera` o declara como obrigatório), autofocus e localização com `required="false"`.
  - iOS declara `NSCameraUsageDescription`, `NSLocationWhenInUseUsageDescription`, `NSPhotoLibraryUsageDescription` e `NSMicrophoneUsageDescription`. Esta última é exigida pelo README do `camera` 0.12.2 sem condição, com texto neutro ("não usa o microfone"). Evidência de que o áudio só é pedido com `enableAudio` verdadeiro: `CameraPermissionManager.swift` (`requestAudioPermission`) e os testes do plugin (`CameraPluginCreateCameraTests.swift`: com `enableAudio: false` afirma `requestAudioPermissionCalled == false`). Sem `NSLocationAlways*` e sem adicioná-las.
  - A câmera é sempre inicializada com `enableAudio: false`. A garantia é a T9 sempre passar `enableAudio: false` ao criar o `CameraController`, com teste que falha se isso mudar.
  - iOS release e localização "sempre": todo build iOS de release deve exportar `BYPASS_PERMISSION_LOCATION_ALWAYS=1` (o projeto usa SPM; o `Package.swift` do `geolocator_apple` 2.4.3 lê a variável de ambiente `BYPASS_PERMISSION_LOCATION_ALWAYS == "1"` e define a macro de compilação). Sem a flag o código de permissão "Sempre" é compilado e o App Store pode exigir `NSLocationAlways*`, que NÃO devem ser adicionadas. Archive feito só pelo Xcode GUI não herda a variável do shell (usar `BYPASS_PERMISSION_LOCATION_ALWAYS=1 flutter build ipa`). Depois de mudar a flag, rodar `flutter clean` (o resultado do SPM fica em cache). Não há script nem CI de release iOS no repositório (`.github/workflows` só tem `flutter-quality.yml`): pendência de release, nenhum CI foi criado.
  - Localização: o `geolocator_android` declara só o serviço com `foregroundServiceType="location"` (`GeolocatorLocationService`), não a permissão `FOREGROUND_SERVICE_LOCATION`. A T9 NÃO pode passar `foregroundNotificationConfig` (isso ativaria o serviço em primeiro plano) e deve cancelar o stream de posição ao ir para segundo plano.
  - `android:allowBackup` está no default (true; o manifest não o define). Deve virar `false` ou ter regras de backup (`dataExtractionRules`/`fullBackupContent`) quando houver persistência local (rascunhos, tokens).
- Consequences:
  - Permissões em tempo de execução são tratadas pelos próprios plugins, em contexto (T9); a UI precisa dos estados negado, negado permanente e serviço desligado.
  - O build iOS não pôde ser feito no ambiente Windows: o `Info.plist` e a compatibilidade de deployment target (15.0) só foram conferidos por leitura dos plugins. Verificação em aparelho físico (Android e iOS) é obrigatória antes de considerar o fluxo pronto.
  - O release Android (`--dart-define=MOCK_MODE=true`) não tem `INTERNET` (só o manifest debug do Flutter a declara); ao integrar backend será preciso declará-la, com nova revisão. Superseded em parte pelo ADR-005 (INTERNET agora declarado para os tiles do mapa).
  - Cada pacote novo aumenta a superfície nativa e de atualização; upgrades de major exigem ler o changelog e nova revisão de permissões.
- Nota (flash, AC-10): o `camera` 0.12.2 não informa se o aparelho tem flash, e uma sonda com `setFlashMode` mexe no hardware e dá falso positivo. A sessão real expõe sempre `[desligado, automatico, ligado]` em `CameraPronta.modosFlash`. O AC-10 ("o controle de flash só aparece se o aparelho tiver flash") fica como limitação conhecida, a validar em aparelho físico (aparelhos sem flash podem mostrar o controle sem efeito).
- Nota (T9/T10, localização contínua): a T10 deve cancelar a assinatura de `LocationService.observar()` quando o rascunho fixar a coordenada e ao sair da tela de captura; o GPS contínuo só vale enquanto essa tela está aberta.
- Nota (plataformas): web e desktop não são alvos da captura. No web o `camera_web` devolve blob URL (`dart:io` não funciona) e em desktop não há câmera. Android e iOS são os alvos.
- Pendência de aparelho (cache de temporários): resíduos podem sobrar em falha ao apagar o temporário, processo morto no meio da captura e pastas UUID vazias do `image_picker`; verificar no checklist de aparelho físico.
- Nota (fotos em desktop): em Windows/macOS/Linux o `image_picker` devolve o caminho do arquivo ORIGINAL do usuário. `FotoTemporaria` só apaga o arquivo em Android e iOS (cópia em cache do app); nos demais sistemas só lê, sem apagar.

## ADR-001: Providers do app só têm implementação mock por enquanto
- Date: 2026-11-16
- Status: accepted
- Context: o protótipo (spec `2026-11-16-prototipo-fluxo-completo`) não tem backend, HTTP nem persistência. Os providers de `lib/features/demands/application/demands_providers.dart` (`reparaRepositoryProvider` e os que dependem dele, como `nearbyDemandsControllerProvider`) precisam de uma implementação concreta para o app rodar.
- Decision: `reparaRepositoryProvider` devolve sempre `MockReparaRepository`, com o cenário vindo de `AppConfig.mockScenario` (`--dart-define`). Não existe implementação HTTP, e os providers não escolhem entre mock e real. Testes sobrescrevem o provider com `overrideWithValue`.
- Consequences: o app nunca fala com rede; os dados exibidos são fixtures. Quando houver backend (fora do escopo do protótipo), a troca acontece nesse provider, atrás da interface `ReparaRepository`, sem mudar controllers nem telas. Até lá, nada na UI deve sugerir dados reais.

<!--
## ADR-000: <title>
- Date: YYYY-MM-DD
- Status: proposed | accepted | superseded by ADR-xxx
- Context: why a decision was needed
- Decision: what was chosen
- Consequences: trade-offs and follow-ups
-->
