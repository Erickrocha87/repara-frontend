---
title: Tela 01 Mapa com tiles reais, navegável e centrado na localização do usuário
status: done             # verificação em aparelho pendente (DEVICE_CHECKLIST). Q1-Q8 respondidas em 2026-11-17; aprovada pelo usuário via /feature em 2026-11-17
approved-by: user
level: L
created: 2026-11-17
areas: [app]
---
# Mapa real e navegável (tela 01)

## Summary
A tela 01 hoje é um `CustomPaint` xadrez (`StylizedMapCanvas`) sobre uma região fixa de Porto Alegre, sem pan/zoom, e os pinos saem amontoados e cortados na borda (print do usuário, Android). Esta spec troca o fundo por um mapa de tiles reais navegável (arrastar, pinça, zoom, centralizar em mim), centrado na posição real do GPS, com fallback claro quando a localização falha. As demandas continuam mock, mas são geradas ao redor da origem do mapa e rotuladas "Demonstração". O fluxo de registro (captura, detalhes, ajuste de pino, semelhantes, protocolo) não muda.

## Complexity
| Logic | Blast radius | Novelty | Sensitivity | Ambiguity | Verification | Total | Level |
|---|---|---|---|---|---|---|---|
| 1 | 2 | 2 | 2 | 2 | 2 | 11 | L |

- Logic 1: novos estados de origem do mapa (aguardando, usuário, demonstração) e transições com permissão; reaproveita o controle de geração do `NearbyDemandsController`.
- Blast radius 2: primeira chamada de rede do app (servidor de tiles de terceiros), nova permissão `INTERNET` no release, providers compartilhados com tracking ("Ver no mapa") e com a captura (`locationServiceProvider`).
- Novelty 2: biblioteca de mapa nova e o primeiro uso de rede.
- Sensitivity 2: localização (dado pessoal). Cada pedido de tile revela ao provedor a área vista e o IP. Também muda a permissão de rede e o pedido de permissão de localização.
- Ambiguity 2: provedor de tiles e termos de uso, comportamento sem localização e destino do seletor "Trocar" são decisões humanas.
- Verification 2: GPS, tiles no APK de release e gestos só se verificam em aparelho.

## Context
- `lib/features/map/presentation/pages/map_page.dart` (`MapPage`, `_buildOverlay`, `_positionedMarker`): desenha `StylizedMapCanvas` e posiciona os pinos com `projectToMapArea` numa "faixa" (A-14 da spec anterior). Pill com `selectedRegionProvider` e "Trocar", que abre `LocationPickerSheet(mockRegions)`.
- **Causa do bug do print**: `MockReparaRepository.demandasProximas` ignora `centro` e devolve sempre `kFixturesDemandas` (Centro Histórico). Com a região "Bela Vista" (~3 km a sudeste) os pinos são projetados fora da faixa e ficam cortados na borda esquerda. Isso se soma a R-10 (pinos densos se sobrepõem).
- `lib/features/map/domain/map_projection.dart`: funções puras (`projectToMapArea`, `unprojectFromMapArea`, `offsetMeters`, `coordinateAtOffset`, `distanceMeters`). Usadas por `adjust_pin_page.dart`, pelo mock (`coordinateAtOffset`, `distanceMeters`) e por `ReportDraftController`. **Ficam sem mudança.**
- `lib/features/map/domain/map_region.dart` (`MapRegion`) e `mock_regions.dart` (`mockRegions`); `lib/features/demands/application/demands_providers.dart` (`selectedRegionProvider`, `reparaRepositoryProvider`); `nearby_demands_controller.dart` (observa `selectedRegionProvider`).
- `lib/features/demands/data/mock/fixtures.dart` (`kFixturesCentro`, `kFixturesDemandas`: 12 demandas com endereços reais de Porto Alegre). Elas também alimentam `demandasSemelhantes` e os testes de envio e acompanhamento.
- `lib/features/report/data/location_service.dart` (`LocationService.observar()`, estados selados `LocationState`), `geolocator_location_service.dart` (`_SessaoDeLocalizacao`: pede permissão se `negada`, refaz checagem sem pedir no `resumed`), `report_providers.dart` (`locationServiceProvider`), fake `test/helpers/fakes/fake_location_service.dart`.
- `lib/features/report/presentation/pages/adjust_pin_page.dart`: usa `StylizedMapCanvas` + projeção local + `limitarDeslocamento` (ADR-003). `details_page.dart` não desenha mapa.
- `lib/features/tracking/presentation/pages/protocol_detail_page.dart` (`_verNoMapa`): chama `selectDemanda` e `go(AppRoutes.map)`.
- `lib/core/widgets/location_pill.dart` (`trailingLabel` configurável), `demo_badge.dart` (`DemoBadge`). `NearbyDemandsSheet` ainda não tem `DemoBadge`.
- Permissões: o manifest principal declara `CAMERA`, `ACCESS_FINE_LOCATION` e `ACCESS_COARSE_LOCATION`. **O release não tem `INTERNET`** (ADR-002; `docs/DEPENDENCIES.md`, permissões reais do APK de release). O `Info.plist` tem `NSLocationWhenInUseUsageDescription`, mas o texto fala só de "marcar onde está a ocorrência". No iOS os tiles HTTPS não pedem permissão.
- Regras: dependência nova, mudança de permissão e remoção de testes exigem aprovação humana (AGENTS.md). Coordenadas nunca são logadas nem persistidas (`LocationPronto.toString` omite). Mock nunca aparece como real (ADR-001).
- Contrato de API: não se aplica (sem backend). A URL e os termos do provedor de tiles não são contrato do app (ver Q2).

## Acceptance criteria
Mapa e navegação
- **AC-1**: Com localização disponível, a tela 01 mostra um mapa de tiles raster reais (não o `StylizedMapCanvas`), centrado na posição do usuário em zoom 16 e no centro da faixa visível (entre o pill e o topo do sheet colapsado).
- **AC-2**: O mapa aceita arrastar (pan), pinça e duplo toque (zoom). A rotação fica desligada (norte sempre para cima). O zoom vai de 4 a 19.
- **AC-3**: Os botões "Aproximar", "Afastar" e "Centralizar no meu local" têm alvo de 48 dp e tooltip/semântica em pt-BR. "Centralizar" faz uma nova leitura do GPS e leva a câmera até ela, sem recarregar as demandas se a nova posição estiver a até 1000 m da origem atual; além disso a origem muda e as demandas recarregam.
- **AC-4**: O ponto do usuário (marca + halo de precisão em metros) aparece na última leitura. Sem leitura, não aparece.
- **AC-5**: A atribuição exigida pelo provedor (OSM: "© OpenStreetMap contributors") fica sempre visível sobre o mapa, nunca coberta pelo sheet colapsado, pelo CTA nem pelos controles, inclusive em 360×640 com text scale 1.3.
- **AC-6**: Sem rede ou com falha de tile, o mapa não quebra: as áreas sem tile ficam com fundo neutro, pinos e ponto do usuário continuam visíveis e aparece um aviso discreto ("Mapa indisponível sem internet"). Nenhuma exceção crua chega à UI nem ao `FlutterError` de forma repetida.

Localização, permissão e fallback
- **AC-7**: Ao abrir o mapa, a leitura começa sem abrir o diálogo do SO (`pedirPermissao: false`). Com permissão já concedida, o mapa centra no usuário sem pergunta (AC-1).
- **AC-8**: Sem permissão ainda (negada, não permanente), o mapa mostra a região de demonstração (AC-10) e um cartão com o motivo ("Permita a localização para ver o mapa onde você está; só enquanto o app está aberto") e os botões "Permitir localização" (que só então abre o diálogo do SO) e "Agora não".
- **AC-9**: Cada estado tem mensagem e ação próprias: negada permanente → "Abrir configurações"; serviço desligado → "Ativar localização" (`abrirConfiguracoes`); indisponível ou estouro de prazo → "Tentar de novo" (cancela e assina de novo). Se a posição chega depois (voltando das configurações, por exemplo), o mapa troca para o usuário, recentra e recarrega as demandas uma vez.
- **AC-10**: Sem localização, a origem é a região de demonstração (Porto Alegre · Centro Histórico, raio 2000 m). O pill mostra "Região de demonstração · Porto Alegre" com `DemoBadge` e a ação "Usar minha localização". Com GPS, o pill mostra "Perto de você" sem a ação "Trocar". O seletor de regiões mock sai da tela (Q4).
- **AC-11**: Enquanto a primeira leitura não chega (`LocationAdquirindo`), o mapa mostra "Obtendo sua localização…", o sheet fica em loading e nenhum tile é pedido. Em nenhum momento o mapa salta para Porto Alegre e volta.
- **AC-12**: O mapa assina a localização uma vez por abertura ou ação e cancela a assinatura na primeira `LocationPronto`, ao abrir o fluxo de registro (`_iniciarRegistro`) e no dispose. Não fica GPS contínuo com o mapa em segundo plano.
- **AC-13**: A coordenada do usuário só existe em memória: não é logada, persistida nem posta em `toString`, rota ou semântica. Ela não aparece em nenhuma requisição além do que a própria grade de tiles z/x/y revela (aceito em Q2).

Demandas de demonstração e pinos
- **AC-14**: `demandasProximas(centro, raioMetros)` no mock (success/slow) devolve as demandas de demonstração geradas **ao redor de `centro`**: mesmas categorias, títulos, status e relatos das fixtures; posição deslocada da origem; endereço "Local de demonstração"; `distanciaMetros` calculada até `centro`; só as que estão dentro de `raioMetros`; ordenadas da mais próxima à mais distante. Os cenários empty, error e slow continuam como antes.
- **AC-15**: O sheet ("N demandas por perto") e cada pino mostram/anunciam "Demonstração" (`DemoBadge` no cabeçalho do sheet; o rótulo semântico do pino termina em "; Demonstração"). Endereços reais de Porto Alegre nunca aparecem fora da região de demonstração.
- **AC-16**: Cada pino é desenhado com a ponta na coordenada geográfica, com erro de até 1 px conforme a projeção da câmera, e acompanha pan e zoom. Nenhum pino fica preso à borda nem projetado fora do lugar.
- **AC-17**: Em zoom ≥ 16, nenhum par de caixas de pino de 48×52 se sobrepõe no layout de demonstração, para qualquer latitude em [-60°, 60°] (teste puro). O pino selecionado é desenhado por último, por cima.
- **AC-18**: Tocar um pino ou um card seleciona a demanda e anima a câmera até ela, deixando o pino na faixa visível acima do sheet. "Ver no mapa" (tracking) seleciona e centra do mesmo jeito.

Não regressão
- **AC-19**: Captura, Detalhes, Ajustar pino (`adjust_pin_page.dart` com `StylizedMapCanvas`, limite de 100 m, passos), Semelhantes e Protocolo se comportam como antes: `report_flow_test` (integration_like) e os testes dessas telas passam sem mudar asserções. A captura continua pedindo permissão (o padrão de `observar` é `pedirPermissao: true`).
- **AC-20**: Nenhum teste faz requisição de rede. Os testes que montam `MapPage`/`ReparaApp` usam o provedor de tiles falso e o `FakeLocationService` por padrão (`pumpApp`, `report_flow_scenarios`). As únicas remoções ou reescritas de teste são as listadas em "Testes removidos/reescritos" e aprovadas.
- **AC-21**: Gates verdes (`bash .claude/harness/quality.sh`, incluindo o build). O APK de release (`--dart-define=MOCK_MODE=true`) tem `INTERNET` e nenhuma outra permissão nova (confere com `aapt2 dump permissions`).
- **AC-22**: Telas sem overflow em 360×640 com text scale 1.3 e 2.0 (pill, cartão de permissão, controles, atribuição), e os alvos de toque têm pelo menos 48 dp.

## Out of scope
- Tiles reais no "Ajustar pino" (follow-up, Q7). Geocodificação/endereço real, busca, rotas, rotação/bússola, clustering, modo offline/pré-download de tiles.
- Recarregar demandas ao arrastar ("buscar nesta área"): as demandas são sempre "perto da origem".
- Tornar `demandasSemelhantes` coerente com as demandas de demonstração do mapa (segue com fixtures + 2 relativas ao rascunho). Exibir no mapa a ocorrência recém-enviada.
- Provedor de tiles com chave de produção: fica para o release (Q2). Troca do `applicationId` (Q8).

## Design
**Pacote (Q1).** Recomendação: `flutter_map` + `latlong2`.
| | `flutter_map` + `latlong2` (recomendado) | `google_maps_flutter` | `maplibre_gl` / `maplibre` |
|---|---|---|---|
| Render | Dart puro (widgets), tiles raster | Platform view nativa (SDK Google) | Platform view nativa, tiles vetoriais |
| Chave/conta | Nenhuma no pacote; depende do provedor de tiles | Chave de API no `AndroidManifest`/`AppDelegate`, extraível do binário; exige conta de faturamento Google Cloud e restrição por pacote/SHA-1 | URL de estilo de um provedor (geralmente com chave) ou servidor próprio |
| Android/iOS | Sim (também web/desktop) | Sim | Sim |
| Testes | Widget tests normais, tiles injetáveis (`TileProvider` falso) | Platform view: não renderiza em widget test; só em aparelho | Platform view: idem |
| Peso | Sem SDK nativo; transitivas Dart (a listar no lock) | SDK Play Services Maps + iOS SDK (pesado) | SDK MapLibre nativo (pesado) |
| Licença | a confirmar pelo LICENSE do pub cache (esperado BSD-3 / Apache-2.0) | plugin BSD-3; uso sujeito aos Termos do Google Maps Platform | a confirmar (BSD) |
| Visual | Depende do estilo de tiles (OSM padrão é mais carregado que Google/Waze) | Igual ao Google Maps | Estilos modernos tipo Waze, com provedor |

Motivos: testável sem rede nem aparelho (exigência do projeto), sem segredo no repositório, sem SDK nativo novo e sem conta de faturamento. Riscos: visual menos "Google" com tiles OSM padrão (mitigável trocando o provedor) e APIs que mudam entre majors (fixar `^` na major resolvida). Versões: as resolvidas por `flutter pub add flutter_map latlong2` no Flutter 3.47.1 / Dart 3.13.1. Aqui ficam UNKNOWN (sem acesso ao pub.dev nesta sessão) e devem ser registradas em `docs/DEPENDENCIES.md` com as transitivas e licenças lidas do pub cache, como no ADR-002.

**Tiles (Q2).** Fonte única num provider `mapTileSourceProvider` (`lib/features/map/data/map_tile_source.dart`), com template de URL, `userAgentPackageName`, texto de atribuição, `maxNativeZoom` e `TileProvider`. Decidido (Q2): tiles padrão do OpenStreetMap, só para demo e sem chave, com o template documentado na política de tiles da OSMF (reconferir na implementação). A política exige atribuição visível ("© OpenStreetMap contributors", com link para a página de copyright quando possível; sem `url_launcher`, fica só o texto), User-Agent que identifique o app, respeito a cache, nada de prefetch/download em massa e nenhuma garantia de serviço. Ela também proíbe uso pesado (app distribuído a muitos usuários) sem acordo. Logo, **OSM padrão serve para desenvolvimento e demonstração, não para produção**. Para produção: um provedor com chave (MapTiler, Stadia, Thunderforest, Mapbox raster ou servidor próprio; termos e preços UNKNOWN), trocado só neste provider, com a chave via `--dart-define`. Essa chave é **pública no binário**: restringir por app/domínio no provedor e nunca commitar. Nenhuma URL ou chave além da do OSM entra no código nesta spec. Verificar na versão resolvida se o `flutter_map` faz cache de tiles **em disco** por padrão. Se fizer, desligar (só memória), porque tiles cacheados revelam áreas visitadas e o ADR-002 exige regra de `allowBackup` antes de persistir qualquer coisa.

**Camadas.**
- `domain` sem `latlong2`: a conversão `Coordenada` ↔ `LatLng` fica num helper de `presentation` (`lib/features/map/presentation/latlng.dart`).
- `LocationService.observar({bool pedirPermissao = true})`: com `false`, a `_SessaoDeLocalizacao` não chama `pedirPermissao()` (o mesmo caminho do `resumed`) e emite `LocationPermissaoNegada`. A captura não muda. O `FakeLocationService` registra o argumento.
- `lib/features/map/application/map_origin_controller.dart`: `MapOriginController extends Notifier<MapOriginState>`, com estado selado `MapAguardandoLocalizacao`, `MapNoUsuario(origem, ultimaLeitura, precisao)` e `MapEmDemonstracao(motivo, ultimaLeitura?)`. O motivo vem de `LocationState`, ou é "usuário recusou". Ações: `iniciar()` (sem pedir), `permitir()` (com pedido), `centralizar()`, `tentarDeNovo()`, `abrirConfiguracoes()`, `recusar()`, `parar()`. Assinatura de leitura única (AC-12). A origem muda só na primeira leitura ou quando `centralizar` cai a mais de 1000 m da origem (AC-3). O `toString` dos estados omite coordenadas.
- `NearbyDemandsController.build` observa `mapOriginControllerProvider.select(centro e raio)`, não mais `selectedRegionProvider`. Com `MapAguardandoLocalizacao` devolve `NearbyDemandsLoading` sem chamar o repositório. A geração/descarte existente continua igual.
- `selectedRegionProvider`, `mockRegions` e `LocationPickerSheet` saem (Q4) com `git rm`. `MapRegion` fica com uma constante `regiaoDemonstracao` (Porto Alegre · Centro Histórico, `kFixturesCentro`, 2000 m).
- Mock: função pura `demandasDemonstracaoAoRedor(centro, raioMetros)` em `lib/features/demands/data/mock/demo_layout.dart`. Ela aplica o deslocamento em metros de cada fixture até `kFixturesCentro`, multiplicado por um fator de espalhamento documentado (para garantir AC-17), sobre `centro`, troca o endereço e recalcula a distância. `demandasProximas` usa essa função. `demandasSemelhantes` e as fixtures não mudam. O mock não guarda o centro.
- UI: `ReparaMapView` (`lib/features/map/presentation/widgets/repara_map_view.dart`) com `FlutterMap`, `TileLayer` vindo do provider, halo de precisão (círculo em metros), ponto do usuário, `MarkerLayer` (caixa `MapMarker.boxSize`, ponta na base central, selecionado por último), atribuição e controles (AC-3). O enquadramento usa o recurso de câmera com padding ou offset da versão resolvida, para que "centro" signifique o centro da faixa visível (topo = pill, base = sheet colapsado + CTA). `MapPage` troca `StylizedMapCanvas` e a projeção pela `ReparaMapView`, liga o pill e o cartão de permissão/fallback (AC-8 a AC-11), chama `parar()` em `_iniciarRegistro` e usa `ref.listen` no `selectedId` para animar a câmera (AC-18). A política de alturas do sheet (`_sheetHeights`) não muda. A "faixa" de A-14 passa a servir só para padding/enquadramento.
- `MapProjection` não muda e continua servindo ao ajuste de pino e ao mock. `StylizedMapCanvas` passa a ser usado só pela `AdjustPinPage`.
- Nativo: `<uses-permission android:name="android.permission.INTERNET"/>` no manifest principal. Novo texto do `NSLocationWhenInUseUsageDescription`: "O Repara usa sua localização, só enquanto o app está aberto, para mostrar o mapa e as demandas perto de você e marcar onde está a ocorrência." Novo ADR-005 (pacote, provedor, privacidade dos tiles, `INTERNET`, leitura única no mapa), que complementa a nota de GPS contínuo do ADR-002.

## Tasks
| ID | Title | Files | ACs | Depends on | Level | Model | Done when |
|---|---|---|---|---|---|---|---|
| T1 | Dependências e plataforma (Q1-Q3 aprovadas pelo usuário) | `pubspec.yaml`/lock (`flutter pub add flutter_map latlong2`), `android/app/src/main/AndroidManifest.xml` (INTERNET), `ios/Runner/Info.plist` (texto), `docs/DEPENDENCIES.md`, `docs/DECISIONS.md` (ADR-005) | AC-21 | — | M | sonnet | `pub get` ok; gates verdes; versões, transitivas e licenças registradas; cache de disco do pacote verificado e anotado; permissões do APK de release conferidas com `aapt2` |
| T2 | `observar(pedirPermissao:)` | `location_service.dart`, `geolocator_location_service.dart`, `fake_location_service.dart`, testes do serviço e dos fakes | AC-7, AC-19 | — | M | sonnet | teste: com `false` nunca chama `pedirPermissao` e emite `LocationPermissaoNegada`; captura sem mudança |
| T3 | Demandas de demonstração ao redor do centro | `data/mock/demo_layout.dart` (novo), `mock_repara_repository.dart#demandasProximas`, testes do mock e de layout | AC-14, AC-17 | — | M | sonnet | testes: relativas ao centro, raio, distância, ordenação, endereço neutro, sem sobreposição em z16 para latitudes de -60 a 60; testes de semelhantes/envio sem mudança |
| T4 | `MapOriginController` + controller de demandas pela origem | `features/map/application/map_origin_controller.dart` (+ estado), `demands_providers.dart`, `nearby_demands_controller.dart`, testes | AC-3, AC-7-AC-13 | T2, T3 | M | sonnet | testes com `FakeLocationService`: cada `LocationState`, troca demonstração→usuário recarrega uma vez, centralizar ≤1000 m não recarrega, leitura única/cancelamento, `toString` sem coordenada. `selectedRegionProvider` mantido até a T6 (build verde) |
| T5 | Fonte de tiles + fake de teste | `features/map/data/map_tile_source.dart`, `test/helpers/fakes/fake_tile_provider.dart` (PNG 1×1 em memória + variante que falha), `pump_app.dart`, `report_flow_scenarios.dart` | AC-6, AC-20 | T1 | M | sonnet | overrides padrão nos helpers; teste com o provider falso não faz HTTP; a variante que falha não derruba o teste. **Exigências do security review (M1, M2, L3):** `NetworkTileProvider(cachingProvider: const DisabledMapCachingProvider(), silenceExceptions: true, ...)`; teste unitário que trava esse cache desligado; ponto único de criação do `TileLayer`; template `https://tile.openstreetmap.org/{z}/{x}/{y}.png` sem `{s}`, com teste de que começa com `https://`; erro de tile nunca vai ao log (o `flutter_map` faz `debugPrint` da URL z/x/y também no release): `errorTileCallback` próprio que só liga o aviso, e teste com a variante que falha capturando `debugPrint` e verificando que nada contém a URL/`/{z}/` |
| T6 | `ReparaMapView` | `widgets/repara_map_view.dart`, `presentation/latlng.dart`, `map_marker.dart` (semântica "Demonstração"), testes | AC-1-AC-6, AC-15-AC-17, AC-22 | T5 | M | sonnet | widget tests: tiles falsos renderizam; pan/zoom mudam a câmera; botões com tooltip e 48 dp; ponta do pino a ≤1 px; selecionado por último; atribuição visível; aviso de tile com falha |
| T7 | Integrar na `MapPage` e remover o seletor | `map_page.dart`, `nearby_demands_sheet.dart` (`DemoBadge`), `demands_providers.dart`, `git rm` de `location_picker_sheet.dart`, `mock_regions.dart` e `location_picker_sheet_test.dart`, `map_region.dart` (`regiaoDemonstracao`), `map_page_test.dart`, `nearby_demands_controller_test.dart`, `protocol_detail_page` (se necessário) | AC-1, AC-8-AC-12, AC-15, AC-18-AC-22 | T4, T6 | M | sonnet | testes da `MapPage` reescritos (lista abaixo); `report_flow_test` verde sem mudar asserções; gates verdes |
| T8 | Docs e checklist de aparelho | `docs/DEVICE_CHECKLIST.md`, `docs/PROJECT_CONTEXT.md`, `docs/IMPLEMENTATION_SPEC.md` (§6.1 mapa), `docs/IMPLEMENTATION_PROGRESS.md` | — | T7 | S | haiku | itens de aparelho da seção Test plan adicionados; contexto atualizado |

Revisão: `reviewer` + `security-reviewer` (opus, Sensitivity 2) após T1-T2, após T4-T5 e no fim.

Testes removidos/reescritos (pedem aprovação explícita, motivo: a funcionalidade sai ou muda de forma):
- `test/features/map/presentation/widgets/location_picker_sheet_test.dart`: removido junto com o seletor.
- `map_page_test.dart`: "trocar a região recarrega…" e "escolher a região já ativa…" viram testes de troca de origem. "todos os pinos ficam na faixa visível…" vira o enquadramento inicial na faixa e AC-16. "renders map, header, location pill…" e "tocar no centro do pino…" são adaptados ao novo mapa.
- `nearby_demands_controller_test.dart`: os casos por região passam a ser por origem. Asserções de igualdade com `kFixturesDemandas` passam a usar o layout de demonstração.

Alterados além da lista original (registrados na rodada de correções dos reviews de T6/T7; nenhum teste do fluxo de registro mudou de asserção, AC-19):
- `test/app/app_shell_test.dart`: o pill passa a "Perto de você" (sem "Trocar"); a seleção de pino usa a faixa livre do mapa novo; "trocar de aba e voltar preserva a origem" agora afirma a origem (estado do `MapOriginController`), a câmera e a seleção, e não só o texto do pill; novos testes da leitura ao trocar de aba (`FakeLocationService.ouvintesAtivos`).
- `test/features/map/presentation/widgets/nearby_demands_sheet_test.dart`: cabeçalho com `DemoBadge` (AC-15) e o novo cálculo de `collapsedMinHeight`.
- `test/core/widgets/location_pill_test.dart`: pill com selo e ação personalizada (`badge`, `trailingLabel`); a asserção "selo e ação abaixo do rótulo" deixou de ser vacuosa (compara `selo.top` e `ação.top` com `rótulo.bottom`).
- `test/features/map/presentation/pages/map_page_test.dart`: mapa em tela cheia atrás de cabeçalho e pill (o centro da faixa visível desconta o pill medido), atribuição acima do sheet expandido, zoom e retomada da leitura; "nenhum cliente HTTP" agora também afirma que o provedor falso recebeu pedidos.
- Helpers e fakes: `test/helpers/pump_app.dart` e `report_flow_scenarios.dart` (tiles e localização falsos por padrão, AC-20), `test/helpers/map_overrides.dart` e `fakes/fake_tile_provider.dart` (novos), `fakes/fake_location_service.dart` (`pedirPermissao` registrado; `ouvintesAtivos` via `StreamController.onCancel`), `fakes/fakes_test.dart`.
- Adaptação de ambiente sem mudar asserção: `test/app/bootstrap_test.dart`, `capture_page_test.dart`, `my_protocols_page_test.dart`, `protocol_detail_page_test.dart`; `map_marker_test.dart` (rótulo termina em "; Demonstração"); `mock_repara_repository_test.dart` (demandas ao redor do centro); `geolocator_location_service_test.dart` (`pedirPermissao: false`).

## Test plan
- Unit: layout de demonstração (AC-14, AC-17); `MapOriginController` por estado (AC-3, AC-7-AC-13); `observar(pedirPermissao:)` (AC-7); `toString` sem coordenada (AC-13).
- Widget: `ReparaMapView` com `FakeTileProvider` (AC-1-AC-6, AC-16-AC-17); `MapPage` (AC-8-AC-12, AC-15, AC-18, AC-22 em 360×640 com 1.3 e 2.0); tracking "Ver no mapa" (AC-18); suíte inteira sem rede (AC-20).
- Integração: `test/integration_like/report_flow_test.dart` sem mudar asserções (AC-19). `integration_test/` continua NOT RUN sem aparelho.
- Gates: `bash .claude/harness/quality.sh` com build (AC-21); `aapt2 dump permissions` do APK de release.
- Só em aparelho (Android físico obrigatório, iOS quando houver Mac), em `docs/DEVICE_CHECKLIST.md`: tiles carregam no APK de release; primeiro uso (cartão → diálogo do SO → centraliza); negar, negar permanente, GPS desligado → configurações → voltar; pan/pinça fluidos; atribuição legível; modo avião (AC-6); User-Agent aceito pelo servidor de tiles (sem 403); nenhum GPS ativo com o mapa em segundo plano (ícone de localização do sistema).

## Risks and mitigations
- Termos do OSM / bloqueio do servidor (403 ou usuário bloqueado) em demonstrações: limitar a uso de dev/demo; User-Agent com o id do app; provedor com chave antes de qualquer distribuição pública (Q2).
- Privacidade: os pedidos z/x/y revelam ao provedor a área vista e o IP. Registrar no ADR-005; nenhum outro dado vai junto; nada de cache em disco sem regra de backup.
- `applicationId` `com.example.repara` vai no User-Agent: identificação fraca perante a política do OSM (Q8).
- Primeira leitura lenta (timeout de 20 s do `GeolocatorLocationService`): o mapa fica em "Obtendo…" até lá. Mitigação: mensagem clara e "Tentar de novo"; ajustar o timeout é follow-up.
- Duas assinaturas de GPS (mapa e captura): o mapa cancela em `_iniciarRegistro` e na primeira leitura (AC-12).
- Testes: animações e timers de tiles (fade-in) podem segurar `pumpAndSettle`. Usar exibição instantânea de tiles no fake. Exceções de imagem de rede: AC-20 obriga o fake.
- API do `flutter_map` muda entre majors (posição do marcador, câmera com padding, projeção de tela): ancorar nos testes de AC-16 e fixar a major.
- `collapsedMinHeight` do sheet mede o cabeçalho à mão: o `DemoBadge` pode mudar a altura. Ajustar o cálculo e manter os testes de primeiro card inteiro (R-11).
- Tiles OSM visualmente menos "Google/Waze": aceito no protótipo; estilo melhor com provedor (Q2).

## Rollout
Sem migração nem flag. A ordem T1→T8 mantém o build verde: T2 e T3 não mudam a UI, T4 mantém `selectedRegionProvider` até a T7 e T5/T6 adicionam widgets sem uso até a T7. Verificação em aparelho antes de marcar `done`.

## Assumptions
- A-1: A região de demonstração (Porto Alegre · Centro Histórico) é o fallback sem localização, rotulado (Q5, confirmado).
- A-2: O pedido de permissão no mapa é sob demanda, pelo cartão com explicação, a menos que a permissão já exista (Q6, confirmado).
- A-3: As distâncias do sheet são medidas até a origem (primeira leitura), não até a posição contínua.
- A-4: O raio continua 2000 m. O zoom inicial é 16 (com e sem GPS).
- A-5: "Centralizar no meu local" na região de demonstração com a permissão negada ou recusada chama a ação principal do estado (pode abrir o diálogo do SO), por ser um toque explícito do usuário; é um desvio aceito do AC-8 (security L1).

## Open questions
| # | Question | Blocking? | Owner | Answer |
|---|---|---|---|---|
| Q1 | Aprova adicionar `flutter_map` + `latlong2` (e transitivas) nas versões que `flutter pub add` resolver? | Respondida | usuário | Aprovado (2026-11-17): `flutter_map` + `latlong2` e transitivas. Registrar versões e licenças em `docs/DEPENDENCIES.md` (T1). |
| Q2 | Fonte de tiles nesta fase. | Respondida | usuário | OSM padrão, só para demo, sem chave (atribuição + User-Agent; a área vista e o IP vão para a OSMF, registrar no ADR-005). Provedor com chave fica para o release (fora de escopo). |
| Q3 | Aprova `INTERNET` no manifest de release e o novo texto de `NSLocationWhenInUseUsageDescription`? | Respondida | usuário | Aprovado (2026-11-17). |
| Q4 | Remover o "Trocar" e o seletor de bairros mock (com os testes dele)? | Respondida | usuário | Padrão aceito: remover, incluindo os testes listados em "Testes removidos/reescritos". |
| Q5 | Sem localização: região de demonstração ou mapa vazio? | Respondida | usuário | Padrão aceito: região de demonstração de Porto Alegre, rotulada. |
| Q6 | Pedir permissão direto ou pelo cartão com explicação? | Respondida | usuário | Padrão aceito: cartão com explicação (sem cartão se a permissão já existe). |
| Q7 | Tiles reais também no "Ajustar pino"? | Respondida | usuário | Padrão aceito: follow-up em outra spec. |
| Q8 | Trocar o `applicationId` antes de usar tiles de terceiros? | Respondida | usuário | Padrão aceito: fica para o release (risco registrado). |

Não restam perguntas bloqueantes. Falta só a aprovação final da spec pelo usuário (`approved-by` vazio).

## Progress
- T1 (sonnet): DONE. flutter_map 8.3.2, latlong2 0.10.1, INTERNET, Info.plist, ADR-005. Review: sem Critical/High; Mediums de docs corrigidos em rodada de fix (sonnet). Re-review diff-only dessa rodada foi absorvido pela revisão do grupo T3–T5 (desvio do fluxo, registrado).
- T2 (sonnet): DONE. `observar(pedirPermissao:)`; testes extras na rodada de fix.
- T3 (sonnet): DONE. `demandasDemonstracaoAoRedor`, fator 1,25.
- T4 (sonnet): DONE. `MapOriginController`; ponte transitória `iniciado` + `selectedRegionProvider` em `NearbyDemandsController` (sai na T7).
- T5 (sonnet): DONE + T5b (aprovação do usuário 2026-11-18: `http` 1.6.0 direto) para o aviso offline real via cliente embrulhado.
- Review T3–T5: sem Critical/High. Mediums em correção: GPS ligado após estouro de prazo (cancelar em `LocationIndisponivel`), heurística `closed/cancel` do wrapper, testes de ciclo de vida do wrapper, dependência domain→mock em `map_region.dart`.
- T6 (sonnet): DONE. `ReparaMapView`, `latlng.dart`, `map_location_states.dart`, semântica "Demonstração" no pino.
- T7 (sonnet): DONE. `MapPage` sobre `ReparaMapView`; seletor de regiões, `mock_regions.dart` e `LocationPickerSheet` removidos; `DemoBadge` no sheet. Variação em relação à spec: `regiaoDemonstracao` ficou em `lib/features/demands/data/mock/demo_layout.dart` (e não em `map_region.dart`), para o domínio do mapa não depender do mock; `map_region.dart` só documenta isso.
- Rodada de correções dos reviews de T6/T7 (sonnet): mapa em tela cheia atrás de cabeçalho e pill (altura medida, degradê de contraste, câmera reenquadrada sem animar quando a faixa muda); zoom pelos botões em torno do centro da faixa, somando sobre o zoom-alvo em toques rápidos; salto sem animação para alvos a mais de uma tela e para origem nova; atribuição acima do sheet expandido (o sheet expandido reserva a altura da atribuição e, em telas apertadas, o CTA cede o lugar a ela enquanto expandido); `AppShell` para a leitura ao sair da aba do mapa e `MapOriginController.retomar()` a retoma ao voltar (aba ou fim do fluxo de registro); `_aguardandoCentralizar` com prazo; seleção externa enquadrada quando o mapa passa a existir; testes vacuosos corrigidos. Re-review: sem Critical/High.
- Rodadas finais (sonnet): `MapOriginController.suspenderParaRegistro()/encerrarRegistro()/emRegistro` (flag no controller, os dois pontos de entrada do registro: mapa e "Meus protocolos"); `retomar()` idempotente e sem retomar `indisponivel`; mapa congelado no último tamanho enquanto a aba está oculta ou coberta pelo registro (`TickerMode` + `OverflowBox`), pois a rotação gerava pedidos de tile; `initState` da `MapPage` respeita registro em andamento; rede de segurança contra flag presa. Re-reviews diff-only: sem Critical/High/Medium.
- T8 (haiku): DONE. DEVICE_CHECKLIST (seção 11, 37 itens NÃO EXECUTADO), PROJECT_CONTEXT, ARCHITECTURE, IMPLEMENTATION_SPEC/PROGRESS.
- QA final: format, lint, test e whitespace PASS; `integration_like` 9/9 PASS; build do `quality.conf` NOT RUN (não configurado); `flutter build apk --release --dart-define=MOCK_MODE=true` PASS (54,4 MB); `aapt2`: só INTERNET nova.
- Desvios: AC-6 usa o texto "Mapa indisponível. Verifique sua conexão" (cobre também HTTP ≥400); A-5 (Centralizar abre o pedido de permissão por toque); CTA "Registrar" cede lugar à atribuição com o sheet expandido em telas apertadas (a confirmar pelo usuário); `http` 1.6.0 direto (aprovado pelo usuário).
- Pendentes aceitos (Low): `observar` mantém `pedirPermissao = true` por padrão (tornar `required` muda a interface: decisão do usuário); guard `!emRegistro` e chamadas de `_liberarRegistroPreso` em `permitir`/`_centralizar` sem teste dedicado; `LatLng.toString` imprime coordenada (risco latente); comentário sobre a dependência do go_router síncrono em `_aoMudarRota`.
- Exigências para T6/T7 (dos reviews): criar o `TileLayer` uma vez (num `State`), não em `build`; texto do aviso deve cobrir "tiles indisponíveis" (status ≥400 também avisa), não só "sem internet"; `tentarDeNovo` não muda o estado no `LocationAdquirindo`, então a UI mostra "carregando" localmente; `permitir()` só por toque em "Permitir localização"; `pumpApp` deve sobrescrever `FakeLocationService` por padrão (AC-20); remover `iniciado`, o ramo de `selectedRegionProvider` e `mockRegions`/seletor juntos; coordenada do usuário nunca em semântica/rota/toString (pinos = posição + deslocamento fixo).
