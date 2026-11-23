# Repara — Progresso de implementação

> **HISTÓRICO (2026-11-22):** este arquivo descreve o protótipo em mock. Ele NÃO reflete mais o código:
> há cliente HTTP, sessão de dispositivo e conta (ADR-007). `MeusProtocolosController` foi removido
> (agora `MeusRegistrosController`), `REP-DEMO-NNNNNN` e "Refazer foto" não existem mais no código e
> "Encaminhada" não é mais etapa nem rótulo no código (só um nome de token de cor). O estado atual está em
> `docs/specs/2026-11-22-integracao-frontend-backend.md` (Progress) e em `docs/PROJECT_CONTEXT.md`.

> **Fonte de verdade do plano:** `docs/IMPLEMENTATION_SPEC.md`.
>
> Este arquivo existe para continuidade entre sessões/contextos. Antes de retomar,
> leia a spec, este progresso e inspecione o código atual. Não confie apenas na
> memória da conversa.

## Restrições ativas

- **Sem backend.** Nada de cliente de API, DTOs de rede, endpoints, auth ou regras de backend. A
  única chamada de rede é o tile do mapa (OSM, só demonstração, ADR-005).
- **Git:** o repositório existe (branch `main`). Commits e pushes só com pedido explícito
  do usuário.
- **Dados de negócio mockados**; câmera, galeria e GPS reais (ADR-002), fakes só em testes.
- **Usar o orquestrador do harness** para conduzir as fases; ele delega aos especialistas
  (`flutter-engineer`, `ui-reviewer`, `qa-engineer`, etc.).
- Uma fase por vez; parar ao final de cada fase e reportar evidências.

## Status das fases

| Fase | Status | Observação |
|---|---|---|
| 0 — Fundação | **Concluída (implementação + QA/revisão independentes)** | Revisão independente (2026-11-11) sem achados críticos/altos; gates verdes; `flutter run` manual pendente (sem device) |
| 1 — Design system | **Concluída (implementação + QA/revisão independentes)** | Tokens, tipografia, tema, 8 componentes base, galeria; gates verdes |
| 2 — Domínio/mocks | **Concluída (implementação)** | Gates verdes; 167 testes passando; `flutter run` manual pendente (sem device) |
| 3 — Tela Mapa | **Concluída e estabilizada** (T1–T3b da spec `2026-11-16-prototipo-fluxo-completo`; commit `5bc9a8f`) | Ver "Iniciativa atual" |
| 4 — Captura | **Substituída pelo fluxo real de registro** (T10 e T12 da spec de protótipo) | Ver "Iniciativa atual" |
| 5 — Etapas 2/3 e 3/3 | **Substituída pelo fluxo real** (T11, T13–T15); 3/3 é "Possível duplicidade" | Ver "Iniciativa atual" |
| 6 — Hardening/QA | Parcial: testes de integração com fakes (T18) feitos; aparelho físico pendente | Ver "Pendências" |

## Iniciativa atual: protótipo fluxo completo

Fonte: `docs/specs/2026-11-16-prototipo-fluxo-completo.md` (Tasks T1–T19, ACs, Progress). Status
abaixo segue o que a spec registra; nada aqui foi executado em aparelho.

| Tarefas | Estado | Observação |
|---|---|---|
| T1–T3b (mapa estabilizado) | Concluído | Commit `5bc9a8f`; revisões fechadas |
| T4–T5 (paleta, componentes, `DemoBadge`) | Concluído | |
| T6 (shell com bottom nav, fluxo em tela cheia) | Concluído | `StatefulShellRoute.indexedStack` |
| T7 (rascunho e interfaces de hardware, fakes de teste) | Concluído | |
| T8 (pacotes `camera` 0.12.2, `image_picker` 1.2.4, `geolocator` 14.1.2; permissões; ADR-002) | Concluído | `flutter build apk --debug` e release com `MOCK_MODE=true` PASS (relatado). Build iOS não feito (Windows) |
| T9 (adaptadores reais de GPS, câmera e galeria) | Concluído | Revisões e correções de corrida fechadas; decisões de flash em ADR-002 |
| T10–T12 (captura, detalhes, ajuste de pino) | Concluído | Revisão do grupo fechada |
| T13–T15 (semelhantes, envio mock, Protocolo) | Concluído | Revisão do grupo fechada; ADR-004 com requisitos de backend |
| T16–T17 (store, acompanhamento mock, "Meus protocolos") | Concluído | Revisão do grupo fechada |
| T18 (integração com fakes, checklist de aparelho) | Concluído, com ressalva | 9 cenários em `test/integration_like/` (relatado 9/9 PASS). `integration_test/` NÃO rodou no Windows (exige symlinks); `docs/DEVICE_CHECKLIST.md` NÃO EXECUTADO |
| T19 (docs) | Concluído nesta atualização | Não publica nem testa nada em aparelho |

### Rotas atuais

`/` (mapa), `/protocolos`, `/protocolos/:codigo`, `/report/capture`, `/report/details`,
`/report/adjust-pin`, `/report/similar`, `/report/success` e `/dev/design-system` (só em debug).
Detalhes em `docs/ARCHITECTURE.md` e `docs/IMPLEMENTATION_SPEC.md` §6.3.

### Mock rotulado

A regra da spec (Summary) é que todo elemento sem fonte real leve o selo "Demonstração"
(`DemoBadge`). Os elementos mock previstos são: confiança da categoria sugerida, semelhança e
distância das duplicidades, fila, órgão e etapas do acompanhamento. As demandas do mapa são
geradas ao redor da origem (posição do usuário ou região de demonstração) e levam o selo
"Demonstração" no sheet e nos pinos. O código de protocolo é `REP-DEMO-NNNNNN`, fictício. Regras reais de
semelhança, formato oficial do protocolo e opt-in de e-mail seguem UNKNOWN.

### Pendências

- **Aparelho físico:** todo o `docs/DEVICE_CHECKLIST.md` está NÃO EXECUTADO: pedido e negação
  de permissão, "Abrir configurações", GPS desligado, flash, galeria, background e volta,
  apagamento de temporários, TalkBack, e o iOS "Durante o uso". Inclui a seção 11 (mapa real:
  tiles no release, User-Agent, modo avião, localização do mapa, gestos e layout).
- **iOS:** build não feito no Windows. Release precisa de `BYPASS_PERMISSION_LOCATION_ALWAYS=1
  flutter build ipa` (ADR-002). TestFlight sem ITMS-90683 ainda a conferir.
- **Release Android:** `applicationId` ainda `com.example.repara`; `android:allowBackup` no
  default (true) (ADR-002).
- **AC-10 (flash):** o controle sempre aparece (3 modos); "só se houver flash" é limitação a
  validar em aparelho (ADR-002).
- **R-10:** pinos sobrepostos. O layout de demonstração é espaçado para zoom >= 16 (AC-17, teste
  puro, fator 1,25 em `demo_layout.dart`); falta verificar em aparelho. Demandas reais futuras
  seguem sem tratamento de cluster.
- **R-11:** sheet do mapa em paisagem ou em faixa quase nula pode colapsar a zero; sem teste de
  paisagem.
- **R-12:** se a localização for negada, desligada ou indisponível, obturador e galeria não
  avançam. Decisão de produto pendente.
- **Testes:** `flutter test integration_test/report_flow_test.dart -d <dispositivo>` NOT RUN.
- **Backend:** `docs/API_CONTRACT.md` segue sem endpoints. Os requisitos para o protocolo estão
  em ADR-004.

## Iniciativa: mapa real navegável (tela 01)

Fonte: `docs/specs/2026-11-17-mapa-real-navegavel.md` (ACs, Test plan, Progress e status da spec,
que não mudam aqui). Aprovada pelo usuário (Q1 a Q8) em 2026-11-17.

| Tarefas | Estado | Observação |
|---|---|---|
| T1 (pacotes, `INTERNET`, texto do iOS, ADR-005) | Concluído | `flutter_map` 8.3.2, `latlong2` 0.10.1; permissões do APK de release conferidas com `aapt2` |
| T2 (`observar(pedirPermissao:)`) | Concluído | Mapa abre sem diálogo; captura sem mudança |
| T3 (demandas de demonstração ao redor da origem) | Concluído | `demandasDemonstracaoAoRedor` em `demo_layout.dart`; AC-17 por teste puro |
| T4 (`MapOriginController`) | Concluído | Estados selados; leitura única; `toString` sem coordenada |
| T5 (fonte de tiles, `http` 1.6.0 direto) | Concluído | Cache em disco desligado; aviso de falha real; `http` aprovado em 2026-11-18 |
| T6 (`ReparaMapView`) | Concluído | Atribuição, controles, aviso de tiles, pinos na coordenada |
| T7 (integração na `MapPage`, seletor removido) | Concluído | `selectedRegionProvider`, `mockRegions` e `LocationPickerSheet` removidos |
| T8 (docs e checklist de aparelho) | Concluído nesta atualização | Checklist seção 11 NÃO EXECUTADO |

Pendências:
- Revisão final (`reviewer` e `security-reviewer`) e verificação em aparelho antes de `done` (spec,
  Rollout). A re-revisão da rodada de correções de T6/T7 segue pendente (spec, Progress).
- Gates com build e conferência de permissões do APK (AC-21): repetir na rodada final.
- Tiles OSM só para demonstração. Provedor com chave para o release (Q2) e troca do
  `applicationId` (Q8) seguem em aberto.
- Decisão de produto: CTA "Registrar" oculto com o sheet expandido em telas apertadas (confirmar).
- Limitação conhecida (ADR-005): com `silenceExceptions`, o `errorTileCallback` do flutter_map não
  dispara para falhas de rede reais; o aviso de tiles vem do cliente HTTP embrulhado.

## Fase 0 — o que foi feito

Dependências e assets (registro completo em `docs/DEPENDENCIES.md`):

- `pubspec.yaml`: `flutter_riverpod ^3.5.0`, `go_router ^18.1.4`, `intl ^0.20.3`,
  `flutter_localizations` (SDK); dev: `mocktail ^1.0.5` (desvio aprovado),
  `integration_test` (SDK), `flutter_lints` (template).
- `assets/fonts/Sora.ttf` (SIL OFL), registrada como família `Sora` na seção
  `fonts:` do `pubspec.yaml`.
- `assets/images/capture_placeholder.png` (prévia fake de câmera).

Implementação:

- `lib/app/theme/`: `tokens.dart` (cores, espaçamento, raios, durações, sombras),
  `typography.dart` (escala Sora variável com `fontVariations`, sem import de
  `dart:ui`), `app_theme.dart` (tema claro e tema de captura).
- `lib/main.dart`: entry point delegando para `bootstrap()`.
- `lib/app/bootstrap.dart`: `ProviderScope` + `runApp` + contenção de erros de
  configuração (erro de config nunca é engolido; vira tela de erro).
- `lib/app/app.dart`: `ReparaApp` com `MaterialApp.router`, locale `pt_BR`,
  `supportedLocales`, títulos pt-BR.
- `lib/app/configuration_error_app.dart`: tela de fallback para falha de
  configuração.
- `lib/app/router/app_router.dart`: `AppRoutes` + `appRouterProvider` +
  `buildAppRouter`; rota `/` (`MapPage` placeholder com CTA “Registrar”) e fluxo
  `/report/{capture,details,review,success}` como rotas filhas de `/` (hoje `review` é `/report/similar`) (mantém o
  affordance de voltar para o mapa). `/dev/design-system` fica para a Fase 1.
- `lib/core/config/app_config.dart`: `MOCK_MODE`/`MOCK_SCENARIO` via
  `--dart-define`; mock desabilitado por padrão em release (`_defaultMockMode =
  !kReleaseMode`) com `releaseMockDisabledMessage` explicativa; cenário inválido
  lança `AppConfigError` com a lista de valores aceitos.
- `lib/features/map/presentation/pages/map_page.dart`: placeholder identificável.
- `lib/features/report/presentation/pages/`: stubs `capture`, `details`, `review` (hoje `similar_demands_page.dart`),
  `success` com textos pt-BR exatos, marcados como “stub da Fase 0; implementação na
  Fase 4/5”.

Testes:

- `test/helpers/pump_app.dart`: `pumpApp` com overrides (tipo `Override` importado de
  `package:flutter_riverpod/misc.dart` — não exportado pelo barrel principal no
  Riverpod 3.5).
- `test/widget_test.dart`: smoke tests — boot na rota `/` com o título “Repara”;
  “Registrar” abre o stub de captura e voltar retorna ao mapa (tap no tooltip
  localizado, pois `tester.pageBack()` assume o tooltip “Back” em inglês); rotas do
  fluxo resolvem para suas páginas stub (com pump de um widget vazio entre rotas —
  trocar overrides de providers funcionais já criados não reexecuta o `create` no
  Riverpod 3.5).
- `test/core/config/app_config_test.dart`: parsing de cenário; cenário inválido falha
  com mensagem clara; guardas de release.
- `test/app/bootstrap_test.dart`: modo mock inicializa o app real; erro de
  configuração mostra a tela de fallback.

Quality gates adaptados para repositório não-git:

- `tool/quality.ps1` e `tool/quality.sh`: pulam `git diff --check` com aviso quando
  não há `.git`. No `.ps1`, as linhas de SKIP usam hífen ASCII em vez de travessão:
  o Windows PowerShell 5.1 não interpreta UTF-8 sem BOM (pwsh não está instalado).
  O `.sh` mantém o travessão.

## Fase 0 — evidências (2026-11-11)

Comandos executados e códigos de saída:

| Comando | Resultado |
|---|---|
| `dart format .` | exit 0 — 18 arquivos, 0 alterados |
| `flutter analyze` | exit 0 — “No issues found!” |
| `flutter test` | exit 0 — 8 testes, todos passando |
| `powershell -ExecutionPolicy Bypass -File tool/quality.ps1` | exit 0 — “QUALITY GATES: PASS (skipped: git whitespace check - not a git repository)” |
| `bash tool/quality.sh` | exit 0 — “QUALITY GATES: PASS (skipped: git whitespace check — not a git repository)” |

`flutter run` NÃO foi executado (sem device/emulador nesta sessão); a inicialização
do app é coberta pelos smoke tests de widget. O critério de aceite “flutter run abre
o app sem erro” permanece como verificação manual pendente.

Decisões registradas em 2026-11-11 (também na spec §2.1/§Fase 0 e em
`docs/DEPENDENCIES.md`):

- `mocktail` 1.0.5 dev-only aprovado como desvio da spec; fakes escritos à mão
  continuam como padrão para serviços do app.
- Quality gates adaptados em vez de `git init`; `git init` + baseline commit ficam
  pendentes de aprovação separada.
- `MOCK_MODE` confirmado como padrão de desenvolvimento: `true` em
  debug/profile, `false` em release (opt-in explícito apenas para builds de
  demonstração).
- Fonte Sora em uso (asset disponível, conforme a regra da spec §Fase 0).

## QA independente (qa-engineer, 2026-11-11)

**Concluída.** Os gates da Fase 0 foram executados de forma independente pelo
`qa-engineer`; a tabela de evidências do implementador acima foi reproduzida
integralmente (mesmos comandos, mesmos códigos de saída):

| Comando | Resultado |
|---|---|
| `flutter pub get` | exit 0 |
| `dart format .` (checagem de formatação) | exit 0 — “Formatted 18 files (0 changed)” |
| `flutter analyze` | exit 0 — “No issues found!” |
| `flutter test` | exit 0 — 8 testes, todos passando |
| `powershell -ExecutionPolicy Bypass -File tool/quality.ps1` | exit 0 — imprime o SKIP explícito da checagem de whitespace do git: “SKIP: no .git directory - repository not initialized …” |
| `bash tool/quality.sh` | exit 0 — imprime o SKIP explícito: “SKIP: no .git directory — repository not initialized …” |

`flutter run` NÃO foi executado (sem device/emulador) e é o único critério
manual em aberto da Fase 0.

**Re-verificação final independente (qa-engineer, 2026-11-11, estado
pós-correções M-1/M-2):** `dart format --output=none --set-exit-if-changed .`
exit 0 (18 arquivos, 0 alterados), `flutter analyze` exit 0 (“No issues
found!”), `flutter test` exit 0 — **9/9 testes**, incluindo o de regressão de
overflow; `tool/quality.ps1` e `tool/quality.sh` exit 0 com o SKIP do git
reportado explicitamente. Sem introdução de rede/DTO/auth/persistência
(greps reexecutados). Veredito do QA: **Fase 0 pode ser fechada**, com
`flutter run` pendente de verificação manual com device (sem bloqueio).

### Revisão independente (ui-reviewer, 2026-11-11)

Sem achados críticos ou altos. Desdobramento registrado:

- **M-1 (médio) corrigido:** `lib/app/configuration_error_app.dart` agora centra
  o conteúdo quando cabe e rola quando não cabe (`SingleChildScrollView`
  envolvendo a `Column` existente, com o `Padding` movido para dentro do
  scroll), preservando textos, tokens e estilos. Teste de regressão adicionado
  em `test/app/bootstrap_test.dart` (“configuration error screen does not
  overflow at 2.0 text scale on a small screen”; escala de texto 2.0 em
  superfície lógica 360×640 — antes da correção falhava com overflow de
  1596 px). Gates reexecutados após as correções: verdes, 9 testes passando
  (incluindo o de regressão).
- **M-2 (médio) documentado:** a restrição de navegação do fluxo de relato
  (push/pop entre etapas, nunca `context.go`; `SuccessPage` sem back automático
  do AppBar) foi registrada no doc comment “Deferred work” de
  `lib/app/router/app_router.dart`.
- **Achados baixos (L-1 a L-7):** registrados como follow-ups com fase-alvo
  (lista abaixo).

### Follow-ups da revisão (achados baixos, com fase-alvo)

- **L-1** — inconsistência de estilo de import (`package:` vs relativo em
  `lib/`) → **Fase 1**.
- **L-2** — validar `MOCK_MODE` como o `MOCK_SCENARIO` é validado (string bruta
  + `AppConfigError`, em vez do fallback silencioso de `bool.fromEnvironment`)
  → **Fase 2**.
- **L-3** — teste direto do glue try/catch do `bootstrap()` (extrair uma
  factory pura de root-app) → **Fase 1/2**.
- **L-4** — cachear `AppTheme.light`/`ReparaTypography.textTheme` como
  `static final` em vez de getters por acesso → **Fase 1** (arquivos de tema
  pré-existentes).
- **L-5** — `errorBuilder` pt-BR no GoRouter (a página de erro padrão renderiza
  em inglês; inalcançável hoje) → **Fase 1+**.
- **L-6** — observar o import de `Override` de
  `package:flutter_riverpod/misc.dart` em upgrades do Riverpod.
- **L-7** — informativo: `ConfigurationErrorApp` não fixa locale; adicionar
  apenas se algum dia ganhar widgets localizados.
- **M-2 (restrição a levar para o plano das Fases 4/5):** navegação intra-fluxo
  com push/pop (nunca `context.go` entre etapas) e `SuccessPage` sem back
  automático (“Voltar ao mapa” via `go('/')` + limpeza do rascunho) — já
  registrada em `lib/app/router/app_router.dart`.

## Próximos passos (Fase 1)

1. Componentes base do design system e galeria `/dev/design-system` (apenas debug).
2. Reconciliar tipografia com a spec §5.2: label 12/600 + caption 12/500.
3. Follow-ups da revisão independente com alvo na Fase 1/1+: L-1 (estilo de
   import), L-3 (factory pura testável do `bootstrap()`), L-4 (cache de tema),
   L-5 (`errorBuilder` pt-BR).
4. Fase 2 depois: domínio, repositório mock, providers; mover `MockScenario` para
   `features/demands/data/mock/` (tarefa documentada em
   `lib/core/config/app_config.dart`); incluir L-2 (validação de `MOCK_MODE`).

## Comando para retomar com o orquestrador

```bash
opencode run --agent orchestrator --auto "Leia AGENTS.md, docs/IMPLEMENTATION_SPEC.md e docs/IMPLEMENTATION_PROGRESS.md. A Fase 0 está implementada, revisada e com QA verde (exceto flutter run, sem device). Planeje a Fase 1 de acordo com a spec e o usuário; não a execute sem aprovação. Não inicialize git. Pare ao final e reporte evidências."
```

## Decisões que continuam pendentes (histórico de 2026-11-11; as pendências atuais estão em "Iniciativa atual")

- Etapas 2/3 e 3/3 (Q1), “Encaminhada” (Q2), “Iluminação apagada” (Q3), controles da
  captura (Q4), busca/Trocar (Q5).
- Repositório git já existe (ver "Restrições ativas").

## Fase 2 — o que foi feito (2026-11-12)

### Arquivos criados (source — 18 novos arquivos Dart)

**Entidades de domínio (`lib/features/demands/domain/entities/`):**
- `categoria.dart` — `Categoria` com id, codigo, nome, raioMatchingMetros; ==, hashCode, toString
- `coordenada.dart` — `Coordenada` representação local de geography(Point); não é DTO
- `demanda.dart` — `Demanda` com todos os campos do contrato §3; campos opcionais: numeroProtocolo, encerradoEm
- `demanda_proxima.dart` — `DemandaProxima` read model de UI; doc comment explicitando que tituloExibicao, enderecoFormatado, relatos, distanciaMetros, posicaoMapa **não existem no backend**

**Falhas e repositório (`lib/features/demands/domain/`):**
- `failures/repara_failure.dart` — sealed class `ReparaFailure` com 5 variants: dadosIndisponiveis, envioFalhou, localizacaoIndisponivel, capturaFalhou, desconhecida; mensagens pt-BR seguras para display
- `repositories/repara_repository.dart` — interface `ReparaRepository` com demandasProximas, categorias, registrarOcorrencia

**Domínio do fluxo de relato (`lib/features/report/domain/`):**
- `nova_ocorrencia_draft.dart` — `NovaOcorrenciaDraft` rascunho local (não é payload de API); `isReadyToSubmit` valida categoria + localização + descrição não vazia
- `resultado_envio.dart` — `ResultadoEnvio` mock (resposta real desconhecida); formato `REP-DEMO-NNNNNN`

**Dados mockados (`lib/features/demands/data/mock/`):**
- `mock_scenario.dart` — `MockScenario` MOVIDO de `app_config.dart`; reexportado de lá para compatibilidade
- `fixtures.dart` — 12 demandas conforme spec §7.2 + 13ª RESOLVIDA fora do raio; constantes `kFixturesCentro`, `kFixturesCategorias`, `kFixturesDemandas`, `kFixtureDemandaForaDoRaio`
- `mock_repara_repository.dart` — `MockReparaRepository` com cenários success/empty/error/slow; latência configurável via `defaultDelay` (padrão 350ms, 0ms em testes); nunca lança Exception genérica

**Utilitários de formatação (`lib/core/formatting/`):**
- `plural.dart` — `pluralRelatos(n)`, `pluralDemandas(n)` pt-BR correto
- `distance.dart` — `formatDistance(metros)` → "180 m" / "1,5 km"

**Domínio do mapa (`lib/features/map/domain/`):**
- `map_region.dart` — `MapRegion` com nome, centro (Coordenada), raioMetros
- `mock_regions.dart` — 3 regiões mockadas (Centro Histórico, Bela Vista, Moinhos de Vento)

**Application layer (`lib/features/demands/application/`):**
- `nearby_demands_state.dart` — sealed class `NearbyDemandsState`: Loading, Success(demands, selectedId?), Empty, Error(failure)
- `nearby_demands_controller.dart` — `NearbyDemandsController extends AsyncNotifier<NearbyDemandsState>`; build() despacha via Future.microtask; reload(); selectDemanda(id); nunca engole exceção
- `demands_providers.dart` — `mockScenarioProvider`, `reparaRepositoryProvider`, `selectedRegionProvider` (NotifierProvider), `nearbyDemandsControllerProvider` (`selectedDemandIdProvider` foi removido na T3b, sem uso)

### Arquivos modificados (1)

- `lib/core/config/app_config.dart` — removeu enum `MockScenario` (movido para `mock_scenario.dart`); adicionou `import` + `export` para manter compatibilidade com testes existentes

### Follow-ups aplicados nesta fase

- **L-1 parcial**: novos arquivos usam imports `package:repara/...` (não relativos)
- **MockScenario movido**: conforme planejado em PROGRESS §Fase 0 e doc comment de app_config.dart

### Testes criados (11 novos arquivos)

- `test/features/demands/domain/entities/categoria_test.dart` — equality, hashCode, toString
- `test/features/demands/domain/entities/coordenada_test.dart` — equality, hashCode, toString
- `test/features/demands/domain/entities/demanda_test.dart` — equality, hashCode, campos opcionais
- `test/features/demands/domain/entities/demanda_proxima_test.dart` — equality, hashCode, toString
- `test/features/demands/domain/failures/repara_failure_test.dart` — 5 variants, mensagens, sem stack trace
- `test/features/report/domain/nova_ocorrencia_draft_test.dart` — isReadyToSubmit: 7 casos (true/false)
- `test/features/report/domain/resultado_envio_test.dart` — equality, hashCode, toString
- `test/features/demands/data/mock/mock_repara_repository_test.dart` — success/empty/error/slow × demandasProximas/categorias/registrarOcorrencia; IDs incrementais
- `test/core/formatting/plural_test.dart` — 0, 1, 2, 10 relatos/demandas
- `test/core/formatting/distance_test.dart` — 50m, 180m, 999m, 1000m, 1500m, 2000m
- `test/features/demands/application/nearby_demands_controller_test.dart` — load→success/empty/error, ReparaFailure preservada, selectDemanda, reload, selectedId limpo após reload

### Evidências dos quality gates (2026-11-12)

| Comando | Resultado |
|---|---|
| `dart format .` | exit 0 — 70 arquivos, 0 alterados |
| `flutter analyze` | exit 0 — "No issues found!" |
| `flutter test` | exit 0 — **167/167 testes** passando (todos os testes das Fases 0, 1 e 2) |
| `powershell -ExecutionPolicy Bypass -File tool/quality.ps1` | exit 0 — "QUALITY GATES: PASS" (aviso LF/CRLF do git em app_config.dart — não é erro de código) |

`flutter run` NÃO foi executado (sem device/emulador nesta sessão).

### Nota técnica: StateProvider não disponível no flutter_riverpod 3.5.0

`StateProvider` está em `riverpod/legacy.dart`, não no barrel público do `flutter_riverpod`.
Os providers de seleção foram implementados com `NotifierProvider<_Notifier, T>` privados
em `demands_providers.dart`, que é a abordagem recomendada no Riverpod 3.x.

## Próximos passos (Fase 3 — Tela Mapa) — histórico, concluído

A Fase 3 consome diretamente os providers e entidades da Fase 2.

**Questões abertas a confirmar antes da Fase 3:**
- Q5: "Trocar" abre sheet com mockRegions (proposta padrão — confirmar)?
- Q5b: Busca por lupa (P2 opcional) — incluir ou remover o ícone?
- Q10: "Ver lista" expande o sheet para ~85% (proposta padrão — confirmar)?

**Entregáveis da Fase 3:**
1. `lib/features/map/application/` — providers de região e seleção já criados na Fase 2; adicionar estado de loading/error para o mapa em si se necessário
2. `lib/features/map/presentation/widgets/` — MapHeader, StylizedMapCanvas (CustomPaint), MapMarker, NearbyDemandsSheet, DemandCard, LocationPickerSheet
3. `lib/features/map/presentation/pages/map_page.dart` — substituição real do placeholder
4. Estados: Loading (skeleton), Success, Empty, Error com retry
5. Interações: tap no pino → seleciona demanda + rola card; "Ver lista" → expande sheet; "Registrar" → navega para captura; "Trocar" → abre picker
6. Testes de widget para todos os estados e interações principais

## Decisões que continuam pendentes (histórico de 2026-11-11; as pendências atuais estão em "Iniciativa atual")

- Etapas 2/3 e 3/3 (Q1), "Encaminhada" (Q2), "Iluminação apagada" (Q3 — ja implementado como tituloExibicao), controles da captura (Q4), busca/Trocar (Q5).
- Repositório git já existe (ver "Restrições ativas").
