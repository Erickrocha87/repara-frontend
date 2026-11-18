---
title: Protótipo Repara (6 telas) — cobertura atual e plano de implementação
status: done        # T1–T19 concluídas em 2026-11-17 (pendências de aparelho físico, iOS e decisões de produto: ver Progress); execução iniciada em 2026-11-16 via /feature; aprovada pelo usuário em 2026-11-16; R-1 descartado (aviso de borrar rostos/placas removido do escopo); T3b adicionada em 2026-11-16, aprovada pelo usuário após revisão do reviewer
approved-by: user
level: L
created: 2026-11-16
areas: [map, report, tracking, router, design-system, demands-mock, native-permissions]
---
# Protótipo Repara (6 telas) — cobertura atual e plano de implementação

## Summary
O protótipo mobile (Claude Design, 6 telas 390×844) passa a ser a fonte do escopo (decisão do usuário, Q-A).
A etapa 3/3 vira **Possível duplicidade**, e entram **Protocolo**, **Acompanhamento** e a aba
**Meus protocolos**. Câmera, galeria, flash e GPS passam a ser **reais**: os pacotes foram aprovados pelo usuário.
Os dados de negócio continuam em mock (`MockReparaRepository`, `MOCK_MODE`), sem HTTP e sem endpoints.
Todo elemento sem fonte real (confiança, semelhança, fila, órgão, borramento) aparece com o rótulo de demonstração.

## Complexity
| Logic | Blast radius | Novelty | Sensitivity | Ambiguity | Verification | Total | Level |
|---|---|---|---|---|---|---|---|
| 2 | 2 | 2 | 2 | 1 | 2 | 11 | L |

- Logic 2: fluxo multi-etapa, máquina de estados de permissão/câmera/GPS, envio com guarda anti-duplo, ramificação "mesmo/novo".
- Blast radius 2: router (shell), tokens globais, `ReparaRepository`, manifests nativos (Android/iOS) e `pubspec`.
- Novelty 2: três plugins nativos novos, shell de navegação, clipboard.
- Sensitivity 2: localização precisa (dado pessoal), fotos de via pública, permissões de SO, protocolo como credencial anônima, (aviso de borrar rostos/placas removido do escopo, R-1 descartado).
- Ambiguity 1: as decisões de produto foram tomadas; regras de backend seguem como mock rotulado (UNKNOWN).
- Verification 2: integration_test com fakes + checklist manual em device Android/iOS para câmera e GPS.

## Context
- Plano anterior: `docs/IMPLEMENTATION_SPEC.md` (Fases 0–6), cuja §3.2 é atualizada por T19. Progresso: `docs/IMPLEMENTATION_PROGRESS.md` (Fase 3 em andamento, não commitada).
- Stack: Flutter 3.47.1 / Dart `^3.13.1`, `flutter_riverpod` 3.5.0, `go_router` 18.1.4, `mocktail` (dev).
- Nativo: `android/app/src/main/AndroidManifest.xml` sem permissões; `minSdk = flutter.minSdkVersion` (`android/app/build.gradle.kts`); iOS deployment target 15.0 (`ios/Runner.xcodeproj/project.pbxproj`); `ios/Runner/Info.plist` sem `*UsageDescription`.
- Fatos de domínio usados: `Categoria.raioMatchingMetros`, `Demanda.numeroProtocolo/criadoEm` e `StatusDemanda`. A fonte é o código em `lib/features/demands/domain/entities/*` e a `IMPLEMENTATION_SPEC.md` §7.1. O `docs/API_CONTRACT.md` da working copy voltou ao template.
- Clipboard: `Clipboard.setData` (`package:flutter/services.dart`, SDK).
- Baseline de qualidade (`.harness/quality.baseline`): **21 avisos de lint** e **2 testes falhando** (`map_page_test.dart` "renders error state no sheet com retry"; `nearby_demands_sheet_test.dart` "renders error state with retry button").

## Matriz de cobertura (protótipo × código)
Legenda: FEITO / PARCIAL / STUB / AUSENTE / MOCK-ROT (vai entrar como mock rotulado).

| Tela | Elemento | Estado | Evidência / observação |
|---|---|---|---|
| 01 Mapa | Logo, wordmark, seletor + "Trocar", mapa estilizado, FAB, sheet + "Ver lista", cards, chips | FEITO | `map_header.dart`, `location_pill.dart`, `location_picker_sheet.dart`, `stylized_map.dart`, `nearby_demands_sheet.dart`, `demand_card.dart`, `status_chip.dart` |
| 01 Mapa | Marcadores por categoria + badge | PARCIAL (defeito) | `map_marker.dart` reaplica `position` num `Positioned` interno, e o pai (`MapPage`) já posiciona. O desenho sai do alvo de toque. Ícone genérico, forma círculo |
| 01 Mapa | Estados erro/vazio | PARCIAL (defeito) | `state.error.toString()` renderizado (`map_page.dart`, `nearby_demands_sheet.dart`); CTA do vazio com `onPressed: null`; 2 testes falhando |
| 01 Mapa | Arrastar sheet, rolar card ao tocar pino, busca, bottom nav | AUSENTE | handler de drag vazio; busca removida (Q-M); sem shell |
| 02 Captura | Tela inteira | STUB | `capture_page.dart`; tokens `capture*`, `ReparaSizes.captureShutter` e `StepBadge` escuro existem |
| 02 Captura | Preview, obturador, galeria, flash, pill de GPS ±N m | AUSENTE | sem plugins; T8–T10 |
| 03 Detalhes | Tela inteira | STUB | `details_page.dart`; entidade `NovaOcorrenciaDraft` existe, controller não |
| 03 Detalhes | Confiança 87%, aviso de borramento | MOCK-ROT | sem classificador nem processamento |
| 03 Detalhes | Endereço, "Ajustar pino" | AUSENTE | geocodificação reversa sem pacote (A-6); ajuste em T12 |
| 04 Duplicidade | Tela inteira | AUSENTE | `/report/review` é stub de "Revisão" (`review_page.dart`) |
| 04 Duplicidade | Semelhança alta/média, distância, "há N dias" | MOCK-ROT | regra de matching é do backend (A-2) |
| 05 Protocolo | Tela inteira | STUB | `success_page.dart`; `ResultadoEnvio.codigoRastreio` mock `REP-DEMO-NNNNNN` |
| 05 Protocolo | Copiar código | AUSENTE | viável com SDK |
| 05 Protocolo | Frase "Agora são N relatos" | MOCK-ROT | `ResultadoEnvio` não traz relatos |
| 05 Protocolo | Opt-in de e-mail | fora (A-4) | PII sem backend |
| 06 Acompanhamento | Tela, aba Meus protocolos | AUSENTE | sem rota, página nem store |
| 06 Acompanhamento | Fila "#12", "Confirmada", órgão, datas | MOCK-ROT | "Confirmada" não está em `StatusDemanda` |
| Transversal | Paleta e fonte do protótipo | divergente | tokens atuais `#26684D/#F2A324…`; Sora em vez de Inter/IBM Plex Mono (A-8, A-9) |

## Acceptance criteria
- **AC-1**: `flutter analyze` sem issues, `flutter test` sem falhas e `.harness/quality.baseline` sem as 2 entradas atuais.
- **AC-2**: Com `MockScenario.error`, o sheet mostra "Não foi possível carregar as demandas.", a mensagem amigável e "Tentar novamente". Nenhum texto renderizado contém `ReparaFailure`/`Exception`. O retry recarrega.
- **AC-3**: Com `MockScenario.empty`, o sheet mostra "Nenhuma demanda por perto" com "Registrar" habilitado, que abre a captura.
- **AC-4**: Tocar no centro visível de um pino seleciona a demanda, destaca pino e card e rola o card para a área visível. O alvo de toque ≥48 coincide com o desenho e o ícone é o da categoria.
- **AC-5**: Arrastar o handle expande (~85%) e recolhe (~30%) o sheet; "Ver lista" continua funcionando.
- **AC-6**: Bottom nav "Mapa"/"Meus protocolos" com semântica de selecionado. A troca de aba preserva região e seleção, e o fluxo de registro abre em tela cheia, sem a nav.
- **AC-7**: Permissão de câmera e de localização é pedida só ao entrar na captura, com texto explicativo antes do pedido do SO. Cada caso tem um estado explícito: negada, negada permanentemente (com "Abrir configurações"), serviço de localização desligado, câmera indisponível. Nenhum desses casos trava a tela.
- **AC-8**: A captura mostra "Cancelar", "Nova ocorrência", "1 de 3", preview real, cantos, "Enquadre o problema dentro das marcas" e "Sem cadastro. Você pode se identificar depois.". A pill passa por "Obtendo localização…" e chega a "Local capturado · precisão ±N m", com N vindo do GPS (arredondado).
- **AC-9**: O obturador fica desabilitado sem preview e sem localização pronta. Dois toques geram uma única foto, que vai para o rascunho; a navegação faz push para Detalhes.
- **AC-10**: A galeria abre o seletor do sistema e a imagem escolhida vai para o rascunho. Se o usuário cancelar, nada muda. O flash alterna desligado/automático/ligado com rótulo semântico e só aparece se o dispositivo tiver flash.
- **AC-11**: O app indo para background libera a câmera, e a volta a reinicializa. Os arquivos temporários de foto são apagados ao descartar ou concluir o fluxo. Foto e coordenadas nunca são logadas nem persistidas.
- **AC-12**: "Cancelar" com rascunho sujo pede confirmação ("Descartar ocorrência?" Manter/Descartar). Descartar limpa o rascunho e volta ao mapa.
- **AC-13**: Detalhes mostra voltar (48 dp), "2 de 3", progresso 2/3, preview + "Refazer foto", categoria sugerida com "confiança 87%" + selo "Demonstração", "Alterar" (lista de `categorias()`), **sem** aviso "Rostos e placas serão borrados" (removido do escopo por decisão do usuário), descrição com a dica, card de local com coordenadas e "GPS do aparelho · precisão ±N m". "Continuar" (verde) fica desabilitado e explica o motivo até haver categoria e descrição não vazia.
- **AC-14**: "Ajustar pino" abre o mapa estilizado com o pino arrastável. Confirmar atualiza a localização do rascunho (deslocamento ≤ 100 m da leitura do GPS) e marca a origem como "ajustada manualmente"; cancelar não altera nada.
- **AC-15**: Voltar de qualquer etapa preserva foto, categoria, descrição e localização. Exceção (rodada de correção T10-T12, sec M-1): "Refazer foto" preserva categoria e descrição, mas limpa foto e localização, e a captura relê o GPS (a foto nova pode ser de outro lugar). Ver ADR-003.
- **AC-16**: A tela de duplicidade lista as semelhantes do mock (A-2), ordenadas por distância, com "Mais próximo", relatos, "há N dias" e semelhança alta/média com selo "Demonstração". Cada card tem "É o mesmo problema"; há também "Nenhum destes — registrar novo" e o aviso "Na dúvida, registre como novo". Com 0 semelhantes, a etapa é pulada e o registro sai como novo.
- **AC-17**: Durante o envio, todas as ações ficam desabilitadas e o repositório é chamado uma única vez (spy). Uma falha mostra banner com "Tentar novamente" e preserva o rascunho.
- **AC-18**: O Protocolo mostra "Registro enviado", a frase da variante (somado ou novo), o código mock, o aviso anônimo "Guarde-o" e "Copiar código". Copiar grava no clipboard e troca o rótulo para "Código copiado" por 2,2 s, com o timer cancelado no dispose. Não há back automático. "Voltar ao mapa" faz `go('/')` e limpa o rascunho; "Acompanhar demanda" abre o acompanhamento do código.
- **AC-19**: Abrir `/report/success` sem resultado redireciona para `/`. Abrir a duplicidade sem rascunho completo redireciona para Detalhes.
- **AC-20**: "Meus protocolos" lista, só em memória, os códigos enviados na sessão; sem códigos, mostra estado vazio. Tocar num código abre o acompanhamento.
- **AC-21**: O acompanhamento mostra código + copiar (tooltip, 48 dp), card da demanda com chip e as métricas relatos, dias em aberto (relógio injetável) e "#N na fila". A timeline vai de Aberta a Resolvida (Confirmada, órgão e datas), e fila, Confirmada e órgão levam o selo "Demonstração". Há loading e erro com retry. "Ver no mapa" abre a aba Mapa com a demanda selecionada.
- **AC-22**: O teste de integração mapa → captura → detalhes → duplicidade → protocolo → acompanhamento → mapa passa, com câmera, galeria e GPS substituídos por fakes via override de provider.
- **AC-23**: Só entram os pacotes aprovados (`camera`, `image_picker`, `geolocator`), com versões resolvidas registradas em `docs/DEPENDENCIES.md` e ADR em `docs/DECISIONS.md`. As permissões declaradas são o mínimo listado em Design. Nenhum HTTP, DTO ou endpoint.
- **AC-24**: As telas novas não têm overflow em 360×640 com text scale 1.3, e os alvos de toque são ≥48.
- **AC-25**: Tokens e `StatusChip` seguem a paleta do protótipo ("Aberta" âmbar `#FDF0D5/#9A5B00`, "Encaminhada" `#6B4FA8`).
- **AC-26** (T3b): Trocar de região via "Trocar" recarrega as demandas sem chamada manual de `reload()` em `map_page.dart`, porque `NearbyDemandsController.build` observa `selectedRegionProvider`. Disparar duas recargas seguidas exibe só o resultado da última. `build` e `reload` usam um único `_load()`.
- **AC-27** (T3b): Uma exceção não-`ReparaFailure` vira `ReparaFailure.desconhecida` na UI e a causa original é reportada via `FlutterError.reportError` (verificável em teste com `FlutterError.onError`), sem aparecer em nenhum texto renderizado.
- **AC-28** (T3b): A projeção geográfica fica numa função pura em `lib/features/map/domain/` (ex.: `MapProjection`), com unit tests: centro → centro da área, norte → acima, leste → direita, escala proporcional ao raio. `MapPage` mede a área com `LayoutBuilder` ou `MediaQuery.sizeOf`, não usa `!` em `markerPositions` e calcula as frações do sheet sobre a área útil (descontando safe area e, depois de T6, a bottom nav).
- **AC-29** (T3b): O seletor de região é posicionado pelo layout (ex.: `Column` cabeçalho → seletor), não por soma de tokens. Com textScale 2.0 em 390×844 e 360×640, o cabeçalho, o seletor e o sheet não têm overflow nem sobreposição (teste de widget).
- **AC-30** (T3b): Não sobra nenhum `// ignore: use_setters_to_change_properties` em `demands_providers.dart`. `selectedDemandIdProvider` é removido se o grep confirmar que não tem uso. `_statusSemantics` existe num único lugar (perto de `StatusDemanda`/`StatusChip`) e é usado por `map_marker.dart` e `demand_card.dart`. `Colors.white` e as dimensões repetidas (handle 36×4, ícones do pino, ponto do usuário, larguras de skeleton) em `map_marker.dart`, `stylized_map.dart`, `map_header.dart`, `nearby_demands_sheet.dart` e no skeleton vêm de `ReparaColors`/`ReparaSizes`. A semântica do mapa recebe o nome da região por parâmetro.
- **AC-31** (T3b): Os testes de página/widget do mapa usam tela de 390×844 e localizam o CTA por tipo ou chave, não por `find.text('Registrar')`. Há testes para:
  - retry real: no erro, tocar "Tentar novamente" com o repositório trocado para sucesso exibe a lista;
  - troca de região recarregando os dados;
  - loading do sheet com `MockScenario.slow` (skeleton visível antes do sucesso).

## Out of scope
- Backend, HTTP, upload, borramento real, classificação real, envio de e-mail, persistência local, geocodificação reversa, tiles de mapa reais, localização em background, gravação de áudio/vídeo.

## Design
- **Higiene do mapa (T3b; vem da revisão do reviewer sobre os commits ac95dd0/a981dc8, itens I2–I5, I7 e menores):**
  - `NearbyDemandsController` ganha um `_load()` único, usado por `build` e `reload`.
    - `build` passa a usar `ref.watch(selectedRegionProvider)`, e `MapPage._openRegionPicker` deixa de chamar `reload()`.
    - Uma geração/token de requisição descarta respostas antigas.
    - A causa de erros desconhecidos vai para `FlutterError.reportError`, nunca para a UI.
  - A projeção sai de `MapPage._positionFor` para uma função pura em `lib/features/map/domain/map_projection.dart`.
  - `LayoutBuilder` substitui `MediaQuery.of(context).size`, e o seletor de região passa a fazer parte do fluxo do layout.
  - Tokens novos em `ReparaColors`/`ReparaSizes` (ex.: `onBrand`, `sheetHandle*`, `mapUserDot*`, `mapMarkerIcon`) substituem os literais.
  - `statusSemanticLabel(StatusDemanda)` fica num só lugar.
  - Os `// ignore:` viram métodos nomeados (`select`/`clear`) sem setter-like. Ex.: manter `select(MapRegion)` com corpo em bloco, ou renomear, conforme o lint.
  - ADR em `docs/DECISIONS.md`: os providers do app (`reparaRepositoryProvider` etc.) só têm implementação mock hoje.
  - Sem dependências novas.
- **Estabilização (T1–T3):**
  - O ramo de erro usa `ReparaFailure.message` com o título da copy deck, sem `toString`.
  - O teste quebrado de `map_page_test.dart` (o `Consumer` está fora do `ProviderScope`) é reescrito com as mesmas asserções.
  - `MapMarker` passa a desenhar relativo ao próprio box.
  - O sheet ganha drag no handle (ou `DraggableScrollableSheet`) e `Scrollable.ensureVisible` para o card selecionado.
- **Design system (T4–T5):**
  - Paleta do protótipo nos tokens.
  - Variantes de `PrimaryButton` (verde de fluxo e outline), `StepBadge` claro, `StepProgress`, `FlowTopBar`.
  - `DemoBadge` ("Demonstração"), único ponto para rotular mock.
- **Navegação (T6):**
  - `StatefulShellRoute.indexedStack` com ramos `/` e `/protocolos`.
  - `/report/*` e `/protocolos/:codigo` ficam no navigator raiz (tela cheia).
  - As etapas do fluxo usam push/pop (restrição M-2 de `buildAppRouter`).
  - `/report/review` vira `/report/similar` (`git mv review_page.dart similar_demands_page.dart`).
- **Abstrações de hardware (T7), em `lib/features/report/data/`:**
  - `LocationService`: stream de `LocationState` selado (`adquirindo`, `pronto(coordenada, precisaoMetros)`, `permissaoNegada`, `permissaoNegadaPermanente`, `servicoDesligado`, `indisponivel`) + `abrirConfiguracoes()`.
  - `CameraSession`: `inicializar()`, `preview()` (widget), `capturar()` → bytes, `modosFlash`/`definirFlash`, `liberar()`, com estado selado equivalente.
  - `GalleryPicker`: `escolher()` → bytes ou null.
  - Fakes só em `test/helpers/fakes/`; os providers de produção apontam para os adaptadores reais (T9).
- **Pacotes (T8) — a seguir `core-dependencies`:**
  - **`camera`**: preview, captura e `FlashMode`. Inicializar com `enableAudio: false`.
  - **`image_picker`**: galeria. No Android 13+ usa o photo picker, sem permissão de armazenamento.
  - **`geolocator`**: posição, `accuracy`, permissão, estado do serviço e `openAppSettings`/`openLocationSettings`.
  - Alternativas descartadas:
    - `permission_handler`: redundante, os três plugins já tratam permissão.
    - `location`: menos estados expostos.
    - `geocoding`: não aprovado (A-6).
  - Versões: UNKNOWN nesta sessão (sem acesso a pub.dev). T8 roda `flutter pub add camera image_picker geolocator` e registra as versões resolvidas do `pubspec.lock`, compatíveis com Dart `^3.13.1`/Flutter 3.47.1. Mudança de major exige ler o changelog.
  - Antes de fechar, conferir `minSdk` e o target iOS 15.0 contra o README de cada plugin.
- **Permissões mínimas (T8):**
  - Android (`AndroidManifest.xml`):
    - `CAMERA`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`.
    - **Sem** `ACCESS_BACKGROUND_LOCATION`, `RECORD_AUDIO` nem `READ_EXTERNAL_STORAGE`/`READ_MEDIA_IMAGES`.
  - iOS (`Info.plist`):
    - `NSCameraUsageDescription`, `NSLocationWhenInUseUsageDescription` e `NSPhotoLibraryUsageDescription`, com texto pt-BR.
    - `NSMicrophoneUsageDescription` só se o README do `camera` na versão resolvida exigir mesmo com áudio desligado; registrar a evidência.
  - Remover qualquer permissão transitiva desnecessária via `tools:node="remove"`, se o merge do manifest trouxer.
- **Adaptadores (T9):**
  - `GeolocatorLocationService`, `CameraPluginSession` (ciclo de vida via `AppLifecycleListener`; apagar o `XFile` temporário após ler os bytes) e `ImagePickerGallery`.
  - Erros dos plugins (`CameraException`, `PermissionDeniedException`, `LocationServiceDisabledException`, timeout) são traduzidos para os estados selados e para `ReparaFailure.capturaFalhou/localizacaoIndisponivel`.
- **Ajustar pino (T12):** página sobre `StylizedMapCanvas` com o pino arrastável. O deslocamento em pixels é convertido em metros pela mesma projeção de `MapPage._positionFor` e limitado a 100 m. O rascunho guarda `origemLocalizacao {gps, ajustada}`.
- **Envio e mock (T13):**
  - `ReparaRepository.demandasSemelhantes(draft)` e `registrarOcorrencia(draft, {String? demandaExistenteId})`, como interfaces de domínio.
  - O mock guarda os registros em memória para que `acompanhamento(codigo)` funcione.
  - `ResultadoEnvio` ganha `demandaId`, `relatosTotais` e `somadoAExistente` (mock, documentados).
  - `ReportSubmissionController` com estado selado e guarda de reentrada.
- **Acompanhamento (T16):** read model `AcompanhamentoDemanda` (mock). A timeline usa `EtapaAcompanhamento {aberta, confirmada, encaminhada, resolvida}`, enum de apresentação de demonstração, não de domínio. `MeusProtocolosController` mantém os códigos em memória.

## Tasks
| ID | Title | Files | ACs | Depends on | Level | Model | Done when |
|---|---|---|---|---|---|---|---|
| T1 | Corrigir os 21 avisos de lint da Fase 3 | `lib/features/map/**`, `test/features/map/**` | AC-1 | — | S | haiku | analyze limpo |
| T2 | Erro/vazio do mapa e os 2 testes falhando | `map_page.dart`, `nearby_demands_sheet.dart`, testes, `.harness/quality.baseline` | AC-1–3 | T1 | M | sonnet | testes verdes, baseline vazio |
| T3 | Bug do pino, ícone, rolar até o card, arrastar o sheet | `map_marker.dart`, `map_page.dart`, `nearby_demands_sheet.dart`, testes | AC-4, AC-5 | T2 | M | sonnet | teste de toque no pino e de drag |
| T3b | Higiene do mapa pós-revisão (controller com `_load` único + watch da região + proteção contra corrida; `MapProjection` pura; layout medido; tokens no lugar de literais; semântica de status única; providers sem `ignore`; ADR "providers só mock") | `nearby_demands_controller.dart`, `demands_providers.dart`, `map_page.dart`, `map/domain/map_projection.dart` (novo), `map_marker.dart`, `demand_card.dart`, `stylized_map.dart`, `map_header.dart`, `nearby_demands_sheet.dart`, `core/widgets/app_skeleton.dart`, `status_chip.dart` ou `status_demanda.dart`, `app/theme/tokens.dart`, `docs/DECISIONS.md`, testes em `test/features/map/**`, `test/features/demands/application/**` e `test/features/map/domain/map_projection_test.dart` | AC-26–31 | T3 | M | sonnet | analyze e test verdes; testes novos de retry, troca de região, slow, textScale 2.0 e projeção passando; grep sem `ignore:` em `demands_providers.dart` e sem `Colors.white` nos widgets do mapa |
| T4 | Paleta do protótipo nos tokens | `tokens.dart`, `status_chip.dart`, testes de tema/chip | AC-25 | T3b | S | haiku | testes atualizados e verdes |
| T5 | Componentes de fluxo + `DemoBadge` | `lib/core/widgets/*`, galeria, testes | AC-13, AC-24 | T4 | M | sonnet | widget tests (semântica, 48 dp, escala) |
| T6 | Shell com bottom nav, fluxo em tela cheia | `app_router.dart`, `app_routes.dart`, `map_page.dart`, página vazia de protocolos, `test/widget_test.dart` | AC-6 | T3b | M | sonnet | smoke tests de rota e aba |
| T7 | Rascunho + interfaces de câmera/GPS/galeria + fakes de teste | `report/application/report_draft_controller.dart`, `report/data/*_service.dart` (interfaces), `test/helpers/fakes/*` | AC-12, AC-15 | T1 | M | sonnet | unit tests das transições |
| T8 | Pacotes + permissões nativas + ADR | `pubspec.yaml`, `pubspec.lock`, `AndroidManifest.xml`, `Info.plist`, `docs/DEPENDENCIES.md`, `docs/DECISIONS.md` | AC-23 | T3b | L | sonnet + security-reviewer (opus) | `flutter pub get`, analyze, test e `flutter build apk --debug` verdes; versões registradas |
| T9 | Adaptadores reais de GPS, câmera e galeria | `report/data/geolocator_location_service.dart`, `camera_plugin_session.dart`, `image_picker_gallery.dart`, providers, testes | AC-7, AC-10, AC-11 | T7, T8 | L | sonnet + security-reviewer (opus) | testes de tradução de erros/estados verdes; checklist em device |
| T10 | Tela 02 Captura | `capture_page.dart`, `report/presentation/widgets/*`, testes | AC-7–12 | T5, T6, T9 | M | sonnet | widget tests dos estados de permissão/GPS/câmera, duplo toque, descarte |
| T11 | Tela 03 Detalhes (mocks rotulados) | `details_page.dart`, widgets, testes | AC-13, AC-15 | T10 | M | sonnet | widget tests de validação, selos e "Refazer foto" |
| T12 | Ajustar pino | `report/presentation/pages/adjust_pin_page.dart`, rascunho, testes | AC-14 | T11 | M | sonnet | teste de arraste, limite de 100 m e cancelar |
| T13 | Semelhantes + envio (repositório/mock/controller) | `repara_repository.dart`, `mock_repara_repository.dart`, `fixtures.dart`, `resultado_envio.dart`, `report_submission_controller.dart`, testes | AC-16, AC-17 | T7 | M | sonnet | unit tests da regra mock, guarda e erro |
| T14 | Tela 04 Duplicidade (`git mv` de `review_page.dart`) | `similar_demands_page.dart`, router, testes | AC-16, AC-17, AC-19 | T11, T13 | M | sonnet | widget tests: lista, pular com 0, envio, erro, guard |
| T15 | Tela 05 Protocolo | `success_page.dart`, router, testes | AC-18, AC-19 | T14 | M | sonnet | widget tests com clipboard mockado e timer |
| T16 | Store de protocolos + read model de acompanhamento | `features/tracking/{domain,application}/*`, mock, testes | AC-20, AC-21 | T13, T6 | M | sonnet | unit tests |
| T17 | Tela 06 + aba Meus protocolos + "Ver no mapa" | `features/tracking/presentation/*`, router, testes | AC-20, AC-21 | T15, T16 | M | sonnet | widget tests: lista/vazio/erro, copiar, ver no mapa |
| T18 | Integração do fluxo + layout + checklist de device | `integration_test/report_flow_test.dart`, `docs/specs/…` (checklist) | AC-22, AC-24 | T17, T12 | M | sonnet | integration verde; checklist manual preenchido |
| T19 | Docs: `IMPLEMENTATION_SPEC` §3.2/§6.1/§8, `PROGRESS`, ADRs (shell, 3/3 = duplicidade, mock rotulado) | `docs/*.md` | — | T18 | S | haiku | docs coerentes com o código |

Ordem sugerida: T1 → T2 → T3 → T3b; T7 pode correr em paralelo após T1. Depois de T3b: T4 → T5, T6 e T8. Depois T9, T10–T12, T13, T14–T17, T18 e T19. `security-reviewer` em T8, T9 e T11 (aviso de privacidade) e no final; `reviewer` após cada grupo.

## Test plan
- **Unit:**
  - Rascunho (AC-12, AC-15).
  - Tradução de erros/estados dos adaptadores, com o plugin isolado por um gateway fino e mocktail (AC-7, AC-11).
  - Regra mock de semelhantes e envio (AC-16, AC-17).
  - Store e read model (AC-20, AC-21).
- **Widget:**
  - Mapa (AC-2–5) e shell (AC-6).
  - Cada tela com fakes de câmera/GPS/galeria via override (AC-7–21).
  - Clipboard via `SystemChannels.platform` mockado.
  - Escala de texto e alvos de toque (AC-24).
- **Integração:** `integration_test` com fakes (AC-22).
- **Manual em device (Android físico + iOS):**
  - Pedido de permissão, negação, "Abrir configurações", GPS desligado.
  - Flash, galeria, background/retorno, apagamento dos temporários.
- **Estático:** analyze, diff do `pubspec`/manifests, grep por `http`/`dio`/DTO (AC-23).

## Risks and mitigations
- **R-9 — T3b (refatoração do mapa):**
  - `ref.watch` da região no `build` pode recarregar em dobro se sobrar algum `reload()` manual; a T3b remove os dois juntos.
  - A proteção contra corrida precisa de teste determinístico (completers controlados, não delays).
  - Tokens novos em `tokens.dart` conflitam com a T4 (paleta); por isso a T4 passa a depender de T3b.
  - As frações do sheet são recalculadas de novo na T6 (bottom nav); a T3b deixa o cálculo parametrizado pela área útil.
  - O handle morto do sheet só sai se o arraste real da T3 estiver no lugar; caso contrário, a T3b o substitui pelo arraste.
- **R-1 — DESCARTADO por decisão do usuário (2026-11-16):** o aviso "Rostos e placas serão borrados" não entra no app; nenhuma promessa de borrar é exibida. Permanecem como regras: foto só em memória, nunca enviada, logada ou persistida; temporários apagados; guard de release do `MOCK_MODE` continua valendo.
- **R-2 — mock com aparência de real:** confiança 87%, semelhança, fila, órgão e Confirmada. Mitigação: `DemoBadge` obrigatório (testado em widget tests) e origem mock documentada no código.
- **R-3 — localização é dado pessoal:**
  - Só when-in-use, sem background.
  - Coordenadas só no rascunho em memória, sem logs.
  - `security-reviewer` (opus) em T8 e T9.
- **R-4 — plugins nativos:**
  - Exigem device para verificação: emulador sem câmera e GPS simulado.
  - O `minSdk`/iOS 15 pode não bater com a versão resolvida.
  - O merge do manifest pode trazer permissões extras.
  - Mitigação: T8 isolada com build de debug e checklist em device; versões registradas.
- **R-5 — mock geográfico × GPS real:** as fixtures ficam em Porto Alegre. Mitigação: o mock gera as semelhantes relativas à localização do rascunho (A-2), e o mapa segue a região selecionada, não o GPS.
- **R-6 — Fase 3 instável e não commitada:**
  - Baseline vermelho, bug do pino, `toString` de erro.
  - T1–T3 vêm primeiro.
  - Recomendado um commit de checkpoint antes de T6/T8, que precisa de aprovação humana.
- **R-7 — router:** a reestruturação quebra smoke tests e a restrição M-2. Mitigação: T6 isolada, com testes de rota.
- **R-8 — contrato e harness:**
  - `docs/API_CONTRACT.md` voltou ao template: rodar `contract-auditor` para registrar os fatos de domínio, sem endpoints.
  - `docs/PROJECT_CONTEXT.md` foi inicializado por `/harness-init` em 2026-11-16 (`INITIALIZED`).
- **R-10 — pinos sobrepostos no mapa (A-14):** os mocks ficam a ±550 m do centro e os boxes de 48×52 se sobrepõem; só o pino do topo da pilha é tocável (a lista continua acessível). Menor correção sugerida pelo reviewer: projetar com escala ajustada à extensão real das demandas (fit-to-bounds com padding) e desenhar o pino selecionado por último; cluster só com dados reais. Tratar em tarefa posterior ou junto de T6/T18.
- **R-11 — sheet do mapa em casos extremos:** em paisagem ou faixa quase nula (`available <= _ctaRoom`) o sheet pode colapsar a 0; `NearbyDemandsSheet.collapsedMinHeight` reproduz à mão o padding de `StatusChip`/`DemandCard` e pode divergir se eles mudarem; sem teste de paisagem. Registrado como risco conhecido; o teste do primeiro card inteiro (1.0x, 1.3x, 360x640) mitiga a divergência.

## Assumptions
- **A-1 (Q-A, usuário):** o protótipo manda nas 6 telas, a 3/3 é Duplicidade e T19 atualiza a §3.2.
- **A-2 (Q-F, sem resposta, mock):**
  - Semelhantes = mesma categoria, ativas, dentro de `raioMatchingMetros`, ordenadas por distância.
  - No cenário `success`, o mock gera 2 semelhantes relativas à localização do rascunho (≈12 m e ≈38 m, "há 2/6 dias", alta/média).
  - "Mesmo problema" soma 1 relato.
  - Com 0 semelhantes, pula para o registro como novo.
  - Tudo rotulado e UNKNOWN para o backend.
- **A-3 (Q-G, sem resposta, mock):**
  - Código `REP-DEMO-NNNNNN`, claramente fictício (não `RPR-2026-…`), um por ocorrência.
  - Ao somar, o acompanhamento mostra a demanda existente.
  - Copy da variante nova (proposta): "Seu relato abriu uma nova demanda."
- **A-4 (Q-H, sem resposta):** o opt-in de e-mail não é renderizado (PII sem backend). Se entrar depois, vira tarefa com Sensitivity 2.
- **A-5 (Q-B/Q-C, usuário):**
  - Câmera, galeria, flash e GPS reais com `camera`/`image_picker`/`geolocator`.
  - Fakes só em testes.
  - "Ajustar pino" sobre o mapa estilizado.
- **A-6:** sem geocodificação reversa (exigiria `geocoding` ou um serviço externo, não aprovados). O card de local mostra coordenadas formatadas em vez de "Av. Ipiranga, 240".
- **A-7 (Q-I, usuário):** Meus protocolos só em memória, perdido ao fechar o app.
- **A-8 (Q-K):** adotar a paleta do protótipo.
- **A-9 (Q-L):** manter Sora; o protocolo usa algarismos tabulares, sem adicionar IBM Plex Mono.
- **A-10 (Q-M):** sem busca.
- **A-11 (Q-N):** o card do mapa seleciona o pino.
- **A-12 (Q-O):** "Continuar" verde; âmbar reservado para "Registrar"/"registrar novo".
- **A-13:** "Encaminhada" continua sendo o rótulo de `StatusDemanda.emAndamento`.
- **A-14:** os pinos do mapa são projetados só na faixa visível (entre o seletor de região e o topo do sheet colapsado, descontado o espaço do CTA), não na área inteira, para ficarem alcançáveis no estado colapsado. A função pura `projectToMapArea` não muda: a `MapPage` passa a ela as dimensões dessa faixa. Os pinos dos mocks são densos (a ±550 m do centro, num raio de 2000 m) e se sobrepõem entre si; o toque no centro de um pino só é garantido para o pino de cima da pilha.

## Open questions
| # | Question | Blocking? | Owner | Answer |
|---|---|---|---|---|
| R-1 | Aceita exibir "Rostos e placas serão borrados" sem processamento real? | — | Usuário | resolvido: aviso removido do escopo (2026-11-16) |
| A-6 | Endereço legível no card de local exigiria `geocoding` (pacote novo) ou um serviço externo. Manter coordenadas? | Não | Usuário | default: coordenadas |
| Q-F/G/H | Regra real de semelhança, formato oficial do protocolo, opt-in de e-mail | Não (mock rotulado) | Backend/Produto | UNKNOWN |

## Progress
<!-- The orchestrator updates this: task status, model used, escalations, gate results. -->
- 2026-11-16: T3b adicionada (aprovada pelo usuário após revisão do reviewer dos commits ac95dd0/a981dc8). T4, T6 e T8 passam a depender de T3b.
- 2026-11-16: T1 (haiku) DONE — 21 avisos de lint zerados. T2 (sonnet) DONE — erro/vazio do mapa, 2 testes corrigidos, baseline vazio. T3 (sonnet) DONE — MapMarker, rolagem ao card, arraste do sheet. T3b (sonnet) DONE — controller com `_load`/geração, `MapProjection`, tokens, `statusSemanticLabel`, ADR-001. Sem escalonamento de modelo.
- 2026-11-16: revisão do grupo T1–T3b (reviewer, sonnet): sem Critical; H1 (sheet sem fundo/sombra), H2/M1 (altura mínima frágil), M2–M5 corrigidos no fix round 1 (sonnet). Re-review diff-only: sem Critical/High. Gates após o round: format/lint/test PASS, 248 testes (qa, haiku).
- Fix round 2 (sonnet) DONE: M-b resolvido — testes de erro/vazio a 2.0x em 360x640 agora tocam "Tentar novamente" e `empty-register-cta` (hit-test real), sem bug encontrado. `quality.sh --skip build` PASS. Grupo T1–T3b FECHADO; riscos R-10/R-11 abertos. Commitado em `5bc9a8f` (autorizado pelo usuário).
- 2026-11-16: revisão do grupo T4–T7 (reviewer, sonnet): sem Critical; H1 (`_pumpMap` mascarava a regressão do sheet em 360x640 com a nav), M1–M4, L1, L6 em fix round 3 (sonnet). QA (haiku): format/lint/test/whitespace PASS, 311 testes. Registros: (L2) `protocol_detail_page.dart` é página extra, necessária à rota `/protocolos/:codigo` (T17 a completa); (L3) paleta: Resolvida (`DCE9F4/1F5C8B`) e Rejeitada (`F6E4E2/9A3B32`) são escolhas nossas, sem equivalente no protótipo, e o ponto do usuário no mapa segue `brandPrimary` (protótipo usa azul), desvios conscientes; (L5) a T9 deve incluir smoke test de que os providers de hardware têm override no bootstrap.
- 2026-11-16: T8 (sonnet) DONE com ressalva — `camera` 0.12.2, `image_picker` 1.2.4, `geolocator` 14.1.2 (aprovados pelo usuário), permissões Android/iOS mínimas, `docs/DEPENDENCIES.md`, ADR-002; `flutter build apk --debug` PASS; lint/format/whitespace PASS; `flutter test` NÃO RODOU (ambiente: "Flutter failed to delete a directory at build\unit_test_assets"; limpeza negada pela permissão, aguarda o usuário). security-reviewer (opus): sem Critical/High, 2 Medium (M-1 iOS `BYPASS_PERMISSION_LOCATION_ALWAYS=1` em builds de release; M-2 manifest de release não inspecionado) e 7 Low, em fix round 4 (docs/manifest/plist).
- 2026-11-16: Fix round 4 da T8 (sonnet) DONE — M-1 (flag iOS `BYPASS_PERMISSION_LOCATION_ALWAYS=1` documentada como pendência de release), M-2 (APK de release: `aapt2` lista `CAMERA`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `ACCESS_NETWORK_STATE` e a permissão de assinatura do androidx; sem `INTERNET`, áudio nem armazenamento), `camera.any` com `required=false`, textos do `Info.plist`, ADR-002 e `DEPENDENCIES.md` completados. `flutter build apk --debug` e `--release --dart-define=MOCK_MODE=true` PASS. Gates: format/lint/whitespace PASS; **test FAIL por ambiente** (`build\unit_test_assets` travada, verificado por mim nesta sessão). T8 NÃO fechada: falta rodar `flutter test` depois que o usuário limpar a pasta. Pendências extras: `applicationId` ainda `com.example.repara`; origem de `RECORD_AUDIO`/`READ_EXTERNAL_STORAGE` UNKNOWN (remoções mantidas); re-review de segurança diff-only das correções ainda não feito.
- 2026-11-16: T8 FECHADA. Pasta `build\unit_test_assets` limpa pelo usuário; `quality.sh --skip build` rodado por mim: PASS (format, lint, test, whitespace). Re-review de segurança (opus, diff-only): sem Critical/High/Medium; 3 Low de documentação (origem de `RECORD_AUDIO`, `READ_EXTERNAL_STORAGE`, alternativa do Xcode) corrigidos por haiku; build debug PASS. Checklist de release iOS: `BYPASS_PERMISSION_LOCATION_ALWAYS=1 flutter build ipa` e TestFlight sem ITMS-90683. Pendências de release: `applicationId` `com.example.repara`, `allowBackup`.
- 2026-11-16: T9 (sonnet) DONE — `GeolocatorLocationService`, `CameraPluginSession`, `ImagePickerGallery` atrás de gateways finos, `FotoTemporaria` (lê e apaga), providers de produção reais; `quality.sh --skip build` PASS e `flutter build apk --debug` PASS (relatado; mutações `enableAudio:true` e guarda de duplo toque verificadas). Decisões para a T10: flash por sonda (`setFlashMode`), sem API de "tem flash" no `camera` 0.12.2 (falso positivo possível, depende de aparelho); câmera negada no Android não distingue "permanente" (usar `locationServiceProvider.abrirConfiguracoes()` ou nova abstração); duplo toque devolve o mesmo `Future`; T10 deve desabilitar o obturador durante a captura e evitar push duplo; `LocationPronto.toString` agora sem precisão. Pendente: review (reviewer + security-reviewer opus) e aparelho físico.
- 2026-11-16: T9 revisada. Reviewer e security-reviewer (opus): sem Critical. Fix round 5 (sonnet) DONE: corrida `liberar()`/`inicializar()`, `FotoTemporaria` só apaga em Android/iOS (desktop devolve o original do usuário), `cameraSessionProvider` autoDispose, captura pendente antes do dispose, `on Object` nas fronteiras, `CameraSession.abrirConfiguracoes()`, timeout do GPS mantém a assinatura, sonda de flash removida (3 modos sempre; AC-10 "só se tiver flash" vira limitação a validar em aparelho). Re-review diff-only: sem Critical/High/Medium de segurança; 2 Medium de corrida da câmera (M-A dois controllers, M-B `_soltar` sem esperar a liberação) e Lows em fix round 6 (inclui flash iOS iniciando em `auto`, timeout da captura, primeiro plano do GPS). Ficam documentados e abertos: GPS contínuo (T10 cancela a assinatura quando fixar a coordenada), web/desktop fora de alvo, resíduos de cache, EXIF antes de upload (T13), `retrieveLostData`.
- 2026-11-16: Fix round 6 da T9 (sonnet) DONE — corrida câmera (`_aberturaEmCurso`, ordem abrir/liberar/abrir testada), `_soltar` espera a liberação em curso, reabertura após `resumed` durante a liberação, `setFlashMode(off)` após `initialize()` (iOS iniciava em `auto`), timeout de 5 s da captura pendente, primeiro plano do GPS lido do sistema; 3 mutações confirmadas. Gates por mim: format/lint/test/whitespace PASS. T9 FECHADA e commitada. Não houve terceiro re-review dos Medium da última rodada; cobertos por teste de mutação (revisão diff-only agendada junto da revisão do grupo T10–T12). Pendente de aparelho: AC-10 flash, negação permanente Android, flash iOS, background/volta, iOS só "Durante o uso".
- 2026-11-16: T10 (sonnet) DONE — `CapturePage` com texto explicativo de permissões antes do pedido (flag em memória `capturePermissionsExplainedProvider`), preview, obturador/galeria/flash, pill de GPS e estados de negação com a ação certa, `PopScope` + confirmação "Descartar ocorrência?", duplo toque protegido (`_busy`), 32 testes novos; `quality.sh --skip build` PASS (relatado). Desvios do protótipo: pill de GPS acima do preview (não sobreposta); preview real pode ter faixas. Galeria sem localização não abre o seletor ("Aguardando a localização…"). Revisão do grupo T10–T12 pendente (inclui o re-review dos Medium de corrida da câmera da T9).
- 2026-11-16: T11 (sonnet) DONE — `DetailsPage` (foto + "Refazer foto", categoria sugerida mock "confiança 87%" com `DemoBadge`, "Alterar" com `categoriasProvider`, descrição, card de local com coordenadas formatadas e precisão, "Continuar" verde com motivo), `formatCoordinates`, rota `/report/adjust-pin` com placeholder para a T12, guarda de rascunho incompleto na própria página (`pushReplacement` para a captura); 39 testes novos; `quality.sh --skip build` PASS (relatado). Sem aviso de borrar (R-1). A T14 só troca o destino do push em `_continue`; a T12 substitui `adjust_pin_page.dart`.
- 2026-11-16: T12 (sonnet) DONE — `AdjustPinPage` real (pino arrastável em `StylizedMapCanvas`, círculo de 100 m, clamp radial, botões de passo de 10 m, Confirmar/Cancelar, guarda sem localização), funções puras `unprojectFromMapArea`/`offsetMeters`/`coordinateAtOffset`/`distanceMeters` e `limitarDeslocamento`; `ReportDraftState` ganha `coordenadaGps`/`referenciaGps` (o limite é sempre relativo à leitura GPS original); `quality.sh --skip build` PASS (relatado). Ponto de UX para o reviewer: em 390x844 o botão "Ajustar pino" fica atrás da barra "Continuar" no estado inicial (o teste usa `ensureVisible`).
- 2026-11-16: Revisão do grupo T10–T12 (reviewer sonnet + security-reviewer opus): sem Critical/High; Medium: foto e local desencontrados ao "Refazer foto" e na galeria, `definirLocalizacao` podia sobrescrever ajuste manual, mensagem enganosa da galeria. Fix round 7 (sonnet) DONE: `limparFoto` limpa também a localização (a captura relê o GPS; o "voltar" preserva tudo, AC-15), `definirLocalizacao` ignora leitura com origem `ajustada`, clamp de 100 m também no controller, mensagens da galeria por estado, `_commitAndAdvance` não grava foto sem localização, texto do local "sua posição atual" (ADR-003), ajuda da descrição sem promessa de duplicidade, tokens `ReparaOpacity`, "Ajustar pino" visível sem rolar em 390x844. Gates por mim: format/lint/test/whitespace PASS. Grupo T10–T12 FECHADO. Não houve re-review diff-only desta rodada: entra na revisão do grupo T13–T15 (incluindo o que mudou em `report_draft_*`). Limitações documentadas: rótulo "sugerida" ao reabrir Detalhes; coordenada ajustada persiste se o usuário voltar (back) e tirar outra foto sem "Refazer foto".
- 2026-11-16: T13 (sonnet) DONE — `DemandaSemelhante`/`Semelhanca`, `ReparaRepository.demandasSemelhantes`/`registrarOcorrencia({demandaExistenteId})`, `ResultadoEnvio` com `demandaId`/`relatosTotais`/`somadoAExistente`, mock com 2 semelhantes relativos ao rascunho (≈12 m e ≈38 m, limiar de "alta" 25 m, só nos cenários success/slow), código `REP-DEMO-NNNNNN` injetável, `RegistroMock` em memória, `ReportSubmissionController` (estado selado, guarda anti-reentrada, retry, atalho 0 semelhantes), `resultadoEnvioProvider`; `NovaOcorrenciaDraft.toString` sem texto livre; `quality.sh --skip build` PASS (relatado). A T14 usa `DemoBadge` nos semelhantes; a T15 chama `reiniciar()` e `descartar()` ao voltar ao mapa.
- 2026-11-16: T14 (sonnet) DONE — `review_page.dart` -> `similar_demands_page.dart` (`git mv`), rota `/report/similar`, `SimilarDemandsPage` (3 de 3, lista com "Mais próximo" e `DemoBadge` em cada card, "É o mesmo problema" verde/outline, "Nenhum destes — registrar novo" âmbar, aviso "Na dúvida…", envio com tudo desabilitado e `PopScope`, banner de falha com retry, 0 semelhantes pula, guarda de rascunho incompleto), `SimilarDemandCard`; 24 testes novos; `quality.sh --skip build` PASS (relatado). Sucesso usa `pushReplacement` (duplicidade sai da pilha); a T15 precisa tratar o voltar do sistema em Protocolo (`PopScope`/`go('/')`). Retry sem semelhantes registra como novo na página (`_retry`), não no controller. Docs ainda citam `/report/review` (T19).
- 2026-11-16: T15 (sonnet) DONE — `SuccessPage` real (sem back, `PopScope` leva ao mapa; frases somado/novo com `DemoBadge`; código tabular selecionável com rótulo acessível; "Guarde-o"; "Copiar código" -> "Código copiado" 2,2 s com timer cancelado; "Voltar ao mapa"/"Acompanhar demanda" limpam rascunho e envio; guarda AC-19 sem resultado -> `/`), 19 testes; `quality.sh --skip build` PASS (relatado). Desvios: limpeza no dispose via `scheduleMicrotask` (Riverpod proíbe alterar provider no dispose; `StateError` capturado de forma estreita); `copyFailedMessage` extra para falha do Clipboard; `ProtocolDetailPage` ainda placeholder (T17).
- 2026-11-16: Revisão do grupo T13–T15 (reviewer sonnet + security-reviewer opus): sem Critical; 1 High (voltar durante a busca de semelhantes registrava uma ocorrência abandonada), Medium (retry fora do controller, `enviar` durante a busca, limpeza por microtask, `RegistroMock` para a T16) e Low. Fix round 8 (sonnet) DONE: token de geração no `ReportSubmissionController` (operações obsoletas descartadas; voltar durante a busca chama `reiniciar()`), regra "0 semelhantes registra como novo" só no controller, limpeza do rascunho/envio também ao iniciar um novo fluxo (`map_page._iniciarRegistro`), código mascarado em `toString` (`mascararCodigo`), `_conhecidas` sem posição, `Clipboard` com `on Object`, rótulo semântico com distância, tokens `iconXs`/`iconSuccess`, ADR-004 (requisitos de backend: código com CSPRNG >= 80 bits, idempotência, validação de `demandaExistenteId`; limites do código na URL e do Clipboard). Gates por mim: format/lint/test/whitespace PASS. Grupo T13–T15 FECHADO e commitado; re-review diff-only do High agendado. Limitação documentada: `reiniciar()` durante `Enviando` descarta o resultado só na UI (o mock já registrou).
- 2026-11-16: Re-review diff-only do High do grupo T13–T15 (reviewer): High RESOLVIDO (token `_gen` e guardas pós-await corretos; sem envio duplicado nem laço no `ref.listen`). Pendentes (rodada curta após a T16): Medium — `SimilarDemandsPage` só cancela a busca ao voltar pela UI; saída por outro caminho (go externo/shell) deixa a busca terminar e registrar sozinha: cancelar no `dispose` via `scheduleMicrotask` condicionado a `CarregandoSemelhantes`; Low — testes de `reiniciar()` seguido de novo `enviar()` com resposta tardia e do caminho `ref.listen` com `SemelhantesProntos([])`.
- 2026-11-16: T16 (sonnet) DONE — `AcompanhamentoDemanda`/`PassoAcompanhamento`/`EtapaAcompanhamento` (apresentação, mock), `ReparaRepository.acompanhamento(codigo)` no mock (código desconhecido e cenário error -> `dadosIndisponiveis` uniforme; etapa por dias em aberto: 0 aberta, 1–6 confirmada, 7–29 encaminhada, 30+ resolvida; fila `(número % 9) + 1`, relógio do próprio mock), `MeusProtocolosController` (memória, mais recente primeiro, sem duplicados), `acompanhamentoProvider` (autoDispose.family, `retry` desligado), ligação explícita no `ReportSubmissionController` ao entrar em `Enviado` (sobrevive à limpeza do resultado); `quality.sh --skip build` PASS (relatado). Para a T17: esconder a fila quando resolvida; `categoriasProvider` talvez precise do mesmo `retry: null`.
- 2026-11-16: T17 (sonnet) DONE — `MyProtocolsPage` (lista da sessão, vazio com explicação e "Registrar ocorrência", aviso de que a lista some ao fechar o app), `ProtocolDetailPage` (código + `CopyCodeButton` compartilhado, card da demanda com métricas, timeline com `DemoBadge`, fila escondida quando resolvida, loading/erro com retry, "Ver no mapa"), `formatarDataHora`, `rotuloSemanticoCodigo`, `categoriasProvider` com `retry` desligado; Parte B (correção do re-review): `SimilarDemandsPage` cancela a busca também no `dispose` (e o `PopScope` passou a usar microtask, pois o go_router dispara o pop durante o build) e testes de resposta tardia e do `ref.listen` vazio; `quality.sh --skip build` PASS (relatado). Limitação: "Ver no mapa" só seleciona a demanda se o id coincidir com a lista do mapa (os mocks são separados; o sheet não recolhe).
- 2026-11-16: Revisão do grupo T16–T17 (reviewer sonnet + security-reviewer opus): sem Critical/High; 1 Medium comum aos dois (o cancelamento da busca no `dispose` agia pelo estado global e podia cancelar a busca de uma nova visita). Fix round 9 (sonnet) DONE: `geracao`/`cancelarBusca(int)` no controller, a página guarda a geração que iniciou, `_agendarCancelamento` unificado (PopScope + dispose), teste de corrida e de dispose isolado (mutação confirmada: sem o dispose só o teste dedicado quebra; sem a guarda de geração o teste de corrida quebra); `adicionar` do store antes de `Enviado`; `DemoBadge` na timeline só em Confirmada e etapas com órgão; `DemoBadge` ao lado do `StatusChip`; validação do `:codigo` (`^[A-Z0-9-]{1,40}$`, `kProtocoloNaoEncontrado` uniforme); notas no ADR-004 (observers devem mascarar, `SelectableText`, recents sem `FLAG_SECURE`). Gates por mim: format/lint/test/whitespace PASS. Grupo T16–T17 FECHADO e commitado. Sem re-review diff-only desta rodada (cobertura por mutação); fica para a revisão final.
- 2026-11-16: T18 (sonnet) DONE — `test/helpers/report_flow_scenarios.dart` (9 cenários: fluxo "registrar novo" completo, "É o mesmo problema", AC-24 em 360x640 x1.3, galeria, cancelar sem/com rascunho sujo, "Refazer foto", sem localização, falha de envio + retry), `integration_test/report_flow_test.dart` e espelho `test/integration_like/report_flow_test.dart` (roda nos gates; 9/9 PASS), `docs/DEVICE_CHECKLIST.md` (tudo NÃO EXECUTADO: precisa de aparelho); 2 mutações confirmadas; nenhum bug real; `quality.sh --skip build` PASS (relatado). `flutter test integration_test/report_flow_test.dart -d windows`: NOT RUN ("Building with plugins requires symlink support": exige Modo Desenvolvedor do Windows; nada foi alterado no sistema).
- 2026-11-17: T19 (haiku) DONE — `ARCHITECTURE.md`, `IMPLEMENTATION_PROGRESS.md`, `IMPLEMENTATION_SPEC.md` coerentes com o código. Revisão final (reviewer sonnet): sem Critical/High; Medium de documentação (frase sobre `go` no ARCHITECTURE, "câmera/GPS falsos" no PROGRESS) e Low corrigidos por haiku; conformidade AC-1 a AC-31: todos cobertos por teste; dependem de aparelho AC-7 (diálogos), AC-10 (flash: 3 modos sempre), AC-11 (background/temporários) e, em parte, AC-22/AC-24 (o `integration_test` não rodou). QA (haiku): `bash .claude/harness/quality.sh` completo: format/lint/test/whitespace PASS, 796 testes, build NOT RUN (não configurado em `.harness/quality.conf`); espelho do fluxo 9/9. FECHAMENTO: spec `done`. Pendências abertas (ver `docs/DEVICE_CHECKLIST.md` e `docs/PROJECT_CONTEXT.md`): aparelho físico Android/iOS, build iOS com `BYPASS_PERMISSION_LOCATION_ALWAYS=1`, `applicationId`, `allowBackup`, R-10, R-11, R-12, `integration_test` em aparelho. Contagem de commits do trabalho: 5bc9a8f, 3d7dd3e, e6b9575, 39572a5, 5eef1e3, 14b8ebd, 748719f.
- R-12 (novo): se a localização for negada/desligada/indisponível, nem o obturador nem a galeria avançam (AC-9 manda desabilitar o obturador sem localização): o usuário não consegue registrar. Decisão de produto pendente (ex.: permitir continuar e escolher o local manualmente em Detalhes/"Ajustar pino"). Hoje mantido conforme a spec.
- Requisitos de segurança para a T9 (do security-reviewer): `enableAudio:false` com teste; liberar a câmera em `inactive`/`paused` e reinicializar em `resumed`, e `ref.onDispose(session.liberar)`; apagar o `XFile` temporário (câmera e galeria) ao ler os bytes e ao descartar/concluir; nunca logar coordenadas, precisão, bytes, caminhos ou EXIF, nem em `toString`; geolocator sem `foregroundNotificationConfig`, stream cancelado em background, só `requestPermission` (when-in-use), tratar `deniedForever`/serviço desligado; pedir permissão só na tela de captura; smoke test de override dos providers de hardware no bootstrap; EXIF removido antes de qualquer upload futuro. Checklist de aparelho: ver relatório (permissões do APK de release, diálogos, negar/permanente/configurações/GPS desligado, background/volta, temporários, iOS só "Durante o uso", sem diálogo de microfone, TestFlight sem ITMS-90683).
- 2026-11-16: Fix round 3 (sonnet) DONE — `LocationPill` 98→50 dp em 360x640 (`maxLines`/ellipsis), teste real do primeiro card com a nav, `copyWith` no rascunho, `modosFlash` único, `Coordenada.toString` sem lat/long, `refazerFoto` removido. Re-review diff-only: sem Critical/High/Medium; 2 Low abertos (sem teste de ellipsis do `LocationPill`; `initialLocation` do shell sem teste direto). `quality.sh --skip build` rodado por mim: PASS. Grupo T4–T7 FECHADO; nada commitado ainda.
- 2026-11-16: T7 (sonnet) DONE — `ReportDraftController`/`ReportDraftState`, `OrigemLocalizacao`, interfaces `LocationService.observar()`/`CameraSession`/`GalleryPicker`, providers de hardware que lançam `UnimplementedError` até a T9, fakes em `test/helpers/fakes/`; `quality.sh --skip build` PASS (relatado). `NovaOcorrenciaDraft` ficou intacto (DTO para a T13).
- 2026-11-16: T6 (sonnet) DONE — `StatefulShellRoute.indexedStack` (`/`, `/protocolos`), `AppShell`/`ReparaBottomNav` (64 dp), fluxo e `/protocolos/:codigo` no navigator raiz, placeholders de Meus protocolos/detalhe; `quality.sh --skip build` PASS (relatado). Para o reviewer: (a) `_pumpMap` em `map_page_test.dart` soma `bottomNavHeight` à altura física (nenhuma asserção alterada); em 360x640 reais com a nav o primeiro card inteiro não cabe no sheet colapsado (~45 dp, cai no modo peek); (b) `LocationPill` ocupa 98 dp de altura em 360x640 (68–166), consome o sheet (fora do escopo).
- 2026-11-16: T5 (sonnet) DONE — `PrimaryButtonVariant` (amber/flow/outline), `StepBadgeTone`, `StepProgress`, `FlowTopBar`, `DemoBadge`, galeria e testes; `quality.sh --skip build` PASS (relatado pelo implementer).
- 2026-11-16: T4 (haiku) DONE — paleta do protótipo nos tokens, teste AC-25; `quality.sh --skip build` PASS (relatado pelo implementer). Pontos a conferir na revisão do grupo: Resolvida/Rejeitada sem equivalente no protótipo (azul `DCE9F4/1F5C8B` e `F6E4E2/9A3B32`); ponto do usuário no mapa é azul no protótipo mas segue `brandPrimary`.
