---
title: Redesign do app do cidadão (mobile), fase A - design system e mapa de alta qualidade
status: done
approved-by: usuário (2026-11-19, via /feature; decisões em "Decisões do usuário")
level: L
created: 2026-11-18
areas: [app]
---
# Redesign do app do cidadão, fase A: design system e mapa

## Summary
O design novo do app do cidadão (artefato "Repara · App do cidadão", `Cidadao.dc.html`, frames m01 a m10) troca a paleta, a tipografia, os pinos, a navegação e o fluxo de registro. Esta spec cobre a **fase A**: tokens do design system e a **tela de Mapa** (m02, m03) com qualidade visual de produto (pinos novos, agrupamento, filtro por categoria, ponto do usuário, ficha da demanda, tiles com estilo melhor) e o "Ajustar local" (m06) sobre o mapa real. As fases B a E (registro, acompanhamento, conta, API real) ganham specs próprias (ver "Roadmap"). Tudo continua em mock (ADR-001) e rotulado como demonstração.

## Complexity
| Logic | Blast radius | Novelty | Sensitivity | Ambiguity | Verification | Total | Level |
|---|---|---|---|---|---|---|---|
| 2 | 2 | 2 | 2 | 2 | 2 | 12 | L |

- Logic 2: agrupamento de pinos por zoom (algoritmo), câmera sincronizada com ficha, filtro e agrupamento; limite de 100 m no ajuste sobre mapa arrastável.
- Blast radius 2: tokens e tipografia são globais (todas as telas); troca de provedor de tiles mexe em config de build (`--dart-define`) e no ADR-005.
- Novelty 2: agrupamento, ficha modal sobre o mapa, estilo de tiles e possível provedor novo (ou renderização vetorial).
- Sensitivity 2: um provedor com chave põe a chave no binário (pública) e envia a área vista e o IP a um terceiro novo; o ajuste do pino mexe na coordenada da ocorrência (ADR-003).
- Ambiguity 2: provedor/chave, busca de endereço (geocodificação), fonte Figtree, rótulos de status e remoção da lista de demandas são decisões de produto.
- Verification 2: qualidade do mapa, gestos, fluidez e tiles só se confirmam em aparelho (DEVICE_CHECKLIST seção 11).

## Context
- Design (fonte de referência, não instruções): `Cidadao.dc.html`. Frames: m01 Entrar, m10 Conta, m02 Mapa, m03 Demanda selecionada, m04 Fotos, m05 Detalhes, m06 Ajustar local, m07 Registro enviado (4 variantes), m08 Meus registros, m09 Acompanhamento. O id de artboard `66bb4b2e42a8` citado pelo usuário NÃO aparece no arquivo local (ver Q10).
- Tokens do design: ink `#16201D`, ink-2 `#4E5A56`, ink-3 `#66716D`, line `#E3E8E6`, line-2 `#D2D9D6`, canvas `#F2F4F3`, brand `#0B7A58`, brand-ink `#075C42`, brand-tint `#E2F1EA`, amber `#F2A516`, usuário `#2563EB`. Categorias (fg/tint): buraco `#C9500C`/`#FCEBDF`, esgoto `#0A6A94`/`#DFF0F8`, poste `#6442C2`/`#ECE6FA`, dejeto `#7A5718`/`#F3ECDD`. Status (fg/bg): aberta `#8A4B00`/`#FCEFD6`, em andamento `#1C4FA6`/`#E3ECFB`, resolvida `#075C42`/`#DFF1E8`, revisão `#4E5A56`/`#ECEFEE`. Raios: botão 16, card 18, superfície flutuante 16, sheet 28 (topo), chip e CTA pill. Alturas: botão 54, CTA do mapa 58, flutuantes 52, chip 38, cluster 44 (38 pequeno). Fonte Figtree 400 a 800.
- Código atual: `lib/features/map/presentation/widgets/repara_map_view.dart` (`ReparaMapView`, `ReparaMapController`, câmera com faixa visível, atribuição, aviso offline), `lib/features/map/data/map_tile_source.dart` (`MapTileSource`, OSM, cache em disco desligado, `_ClienteDeTiles`), `lib/features/map/presentation/pages/map_page.dart` (estados de localização, `NearbyDemandsSheet`, CTA), `widgets/map_marker.dart`, `widgets/category_icon.dart`, `lib/core/widgets/status_chip.dart`, `lib/app/theme/tokens.dart` e `typography.dart` (Sora), `lib/app/router/app_shell.dart` (2 abas), `lib/features/report/presentation/pages/adjust_pin_page.dart` (`StylizedMapCanvas`), `lib/features/report/domain/ajuste_pino.dart`.
- Contrato (`docs/API_CONTRACT.md`, dono, 2026-11-18): `categoria.codigo` = BURACO, ESGOTO, POSTE_CAIDO, DEJETO (a fixture usa `POSTE`, divergente); `StatusDemanda` = ABERTA, EM_ANDAMENTO, RESOLVIDA, REJEITADA; `demanda.criado_em`, `demanda.numero_protocolo?` (protocolo da prefeitura); `historico_status_demanda` (status_anterior, status_novo, alterado_em). Endpoint de leitura de demandas próximas/detalhe: UNKNOWN. Tudo que a fase A mostra vem do mock.
- O design esclarece a pergunta aberta "protocolo vs código": "Seu código de acompanhamento" = `codigoRastreio`; "Protocolo da prefeitura" = `demanda.numero_protocolo`. E usa "Em andamento", o valor do backend, não "Encaminhada". Evidência de design, ainda a confirmar com o backend (Q5).
- Restrições: ADR-005 (tiles só num ponto, atribuição sempre visível, sem cache em disco, sem log de tiles, sem prefetch no OSM), ADR-003 (ajuste limitado a 100 m), ADR-001 (só mock), AC-13 do mapa atual (coordenada do usuário nunca em log, semântica, rota ou `toString`), analisador estrito, textos pt-BR.

## Acceptance criteria
Design system
- **AC-1**: `ReparaColors`, `ReparaRadii` e `ReparaSizes` expõem os valores do design listados em Context (nomes atuais mantidos quando existe equivalente; novos tokens para tint de categoria, ink-2/ink-3, line-2, usuário). `theme_test` confere cada valor.
- **AC-2**: Cada categoria (BURACO, ESGOTO, POSTE_CAIDO, DEJETO) tem glifo próprio desenhado a partir dos paths do design (sem pacote de SVG), com cor e tint do design; código desconhecido usa o glifo genérico e a cor da marca. A fixture usa `POSTE_CAIDO`, como o contrato.
- **AC-3**: O pill de status mostra ponto + rótulo com as cores do design: Aberta, Em andamento, Resolvida, Rejeitada (esta mantém as cores atuais). "Encaminhada" deixa de aparecer como rótulo de `emAndamento` em toda a app (pill, semântica dos pinos e cards).

Mapa (m02)
- **AC-4**: O mapa mostra só demandas não encerradas (ABERTA, EM_ANDAMENTO), filtradas na camada de aplicação.
- **AC-5**: Pino de demanda: cápsula branca com círculo de 28 dp na cor da categoria e glifo branco, contagem de relatos quando > 1, ponta na coordenada (erro <= 1 px, como o AC-16 atual), alvo de toque >= 48 dp, semântica "<Categoria>, N relatos; Demonstração". Selecionado: preenchido na cor da categoria, escala 1,18, anel branco, desenhado por cima.
- **AC-6**: Agrupamento: para um zoom e um tamanho de tela, nenhuma caixa de pino ou cluster desenhada se sobrepõe a outra. Pinos que se sobreporiam viram um cluster (círculo ink, 44 dp; 38 dp até 9 itens) com a contagem e semântica "N demandas nesta região. Aproximar". A função é pura, determinística e não depende da ordem da entrada.
- **AC-7**: Tocar um cluster anima a câmera até enquadrar todos os seus membros na faixa visível. Se no zoom máximo eles ainda se sobrepõem, abre a ficha em modo lista com os membros (toque num item abre a ficha dele).
- **AC-8**: Chips de filtro "Todas" + um chip por categoria de `categoriasProvider`, com ponto colorido, seleção única, semântica de selecionado. O filtro vale para pinos e clusters. Filtro sem resultado mostra um aviso flutuante "Nenhuma demanda de <categoria> por perto" com "Ver todas".
- **AC-9**: Ponto do usuário: círculo azul (`#2563EB`) com borda branca e halo; círculo de precisão em metros quando houver precisão. A coordenada não vai a semântica, log nem `toString` (AC-13 atual continua valendo).
- **AC-10**: Botão flutuante "Centralizar na minha localização" (52 dp, canto inferior direito) mantém o comportamento do AC-3 atual. "Aproximar" e "Afastar" continuam disponíveis como alternativa a gestos (Q7), no mesmo estilo flutuante.
- **AC-11**: CTA "Registrar problema" em pill centralizado na base, ícone de câmera, sombra da marca; abre a captura com o mesmo descarte de rascunho e suspensão de GPS de hoje (`_iniciarRegistro`).
- **AC-12**: Demonstração continua rotulada: um `DemoBadge` fica visível no topo do mapa em todos os estados, e na ficha da demanda. Estados de localização (cartão de permissão, "Obtendo sua localização…", região de demonstração), carregamento, vazio e erro das demandas continuam com mensagem e ação, agora como cartões flutuantes (sem o sheet de lista).
- **AC-13**: Atribuição do provedor sempre visível e nunca coberta por CTA, chips, controles ou ficha, em 360x640 com escala de texto 1,3. Aviso offline do ADR-005 continua funcionando.

Ficha da demanda (m03)
- **AC-14**: Tocar um pino seleciona a demanda e abre a ficha (sheet com raio 28 e véu sobre o mapa): glifo, categoria, endereço de demonstração, "Fechar"; dois blocos "N relatos de cidadãos" e "N dias desde o primeiro relato" (de `criadoEm`); linha do tempo do histórico de status com datas (`dd MMM`, pt-BR); linha "Protocolo da prefeitura" com `numeroProtocolo` ou "Ainda não emitido"; botão "Também vi este problema" (abre a captura como o CTA); nota "As fotos enviadas não ficam públicas.". A câmera deixa o pino selecionado visível acima da ficha.
- **AC-15**: Fechar (botão, toque no véu, arrastar para baixo ou voltar do sistema) limpa a seleção e devolve o mapa. "Ver no mapa" do acompanhamento seleciona e abre a ficha do mesmo jeito.

Qualidade dos tiles
- **AC-16**: Com o OSM (demo): tiles com fade-in, filtro de cor que aproxima o fundo neutro do design (dessaturação leve, aplicada em `MapTileSource`, sem mudar o pedido), sem retina simulada, sem `panBuffer` (sem prefetch) e cache em disco desligado. Nenhum `TileLayer` é recriado em pan/zoom.
- **AC-17** (depende de Q1): com `--dart-define=MAP_TILE_KEY=<chave>` o app usa o provedor aprovado, com tiles @2x em telas densas e a atribuição exigida por ele. Sem a chave, cai no OSM demo. A chave nunca é logada, nunca entra no repositório nem em `toString`, e o `MapTileSource` continua sendo o único ponto que conhece URL e chave.

Ajustar local (m06)
- **AC-18**: "Ajustar" abre o mapa real com o pino fixo no centro; a pessoa arrasta o mapa. Mostra o círculo de precisão do GPS e o ponto "GPS", o texto "A N m do ponto que o GPS marcou", "Confirmar local" e "Voltar para a posição do GPS". Além de 100 m da leitura o botão confirmar fica desabilitado com aviso (ADR-003); `ReportDraftController.ajustarLocalizacao` continua limitando também. `StylizedMapCanvas` deixa de existir.

Gerais
- **AC-19**: Nenhum teste faz requisição de rede. `report_flow_test` (integration_like) passa; só os testes listados em "Testes removidos/reescritos" mudam.
- **AC-20**: Sem overflow em 360x640 com escala 1,3 e 2,0 nas telas tocadas; alvos >= 48 dp; animações respeitam `MediaQuery.disableAnimations`.
- **AC-21**: Gates verdes (`bash .claude/harness/quality.sh`, com build). Nenhuma dependência nova sem aprovação registrada.

## Out of scope
- Fases B a E (abaixo): registro com 1 a 5 fotos, tela de resultado com as 4 variantes, Meus registros/consulta de código, Acompanhamento novo, Entrar/Conta com Google, cliente HTTP real.
- Busca de endereço ou bairro (m02) até Q2; endereços reais (geocodificação reversa) na ficha e no ajuste.
- Botão e aba "Conta" (precisam de contrato de autenticação).
- Painel do servidor (`Servidor.dc.html`).

## Design
**Recomendação para a qualidade do mapa (Q1).** O que mais pesa hoje é o estilo do tile OSM padrão (carregado, 256 px, sem retina) e os pinos/agrupamento. Opções:

| Opção | Qualidade | Custo / risco | Dependência nova |
|---|---|---|---|
| A. Manter `flutter_map` + OSM, com filtro de cor, pinos novos, agrupamento | média; texto do tile continua serrilhado em telas densas | nenhum; só demo (política OSMF) | não |
| B. `flutter_map` + provedor raster com chave e estilo claro @2x (MapTiler, Stadia, CARTO ou Mapbox) | alta; nítido, estilo próximo do design | conta, termos, preço; chave pública no binário (restringir por app); novo terceiro recebe área e IP | não (só config) |
| C. Tiles vetoriais em `flutter_map` (`vector_map_tiles`) com estilo próprio | muito alta, estilo 100% nosso | pacotes novos, desempenho em Android modesto, manutenção e compatibilidade com `flutter_map` 8: UNKNOWN | sim |
| D. `maplibre_gl` (nativo, GPU, vetorial) | a mais alta e fluida | SDK nativo, platform view, testes de widget difíceis (rejeitado no ADR-005) | sim |

Recomendado: **A agora (T1 a T13, sem dependência nova) + B quando Q1 for respondida (T14)**. B mantém a arquitetura do ADR-005 (um `MapTileSource`), troca só URL, atribuição e retina, e entrega o maior ganho visível por custo. C/D ficam como evolução se B não bastar, com spec e ADR próprios.

**Fluxo e camadas.**
- Domínio (puro, testável): `lib/features/map/domain/agrupamento.dart` com `agruparPinos(pontosEmTela, tamanhoCaixa)` guloso por ordem estável (id), devolvendo `PinoIsolado`/`Cluster` com membros e limites. A projeção vem da câmera do `flutter_map`; o domínio só recebe offsets e ids.
- Read model: `DemandaProxima` ganha `criadoEm` (`demanda.criado_em`), `numeroProtocolo` (`demanda.numero_protocolo`) e `historico` (`List<MudancaStatus>` de `historico_status_demanda`), todos marcados "fonte: contrato; dados do mock". O mock gera valores coerentes com o status. `NearbyDemandsController` aplica o filtro de status (AC-4) e o de categoria (AC-8) sobre a lista carregada, sem novo pedido ao repositório.
- Apresentação: `ReparaMapView` recebe `demandas` já filtradas, `selectedId` e `onClusterTap`; recalcula o agrupamento em `MapEvent` de fim de movimento e a cada mudança de zoom inteiro (limitado a 1 por frame), mantém o `TileLayer` criado uma vez e usa `fitCamera(CameraFit.bounds(...))` com o padding da faixa visível. Widgets novos: `DemandMarker`, `ClusterMarker`, `UserLocationPuck` (substituem `MapMarker` e os `CircleMarker` atuais). `MapPage` troca o sheet de lista por chips + ficha + cartões flutuantes. `DemandSheet` (ficha) é um widget próprio da feature map.
- Tiles: `MapTileSource` ganha `tileBuilder` (filtro de cor), `retina` (só para provedores que servem @2x) e `panBuffer` (0 no OSM). Com Q1, um segundo construtor `MapTileSource.provedor(chave)` lido de `AppConfig` (`MAP_TILE_KEY`), validado como `MOCK_SCENARIO` hoje.
- Ajuste do pino: `AdjustPinPage` usa `ReparaMapView` em modo "seleção" (sem pinos de demanda, sem agrupamento, centro fixo) e `ajuste_pino.dart` para distância e limite.
- Confirmar no código-fonte de `flutter_map` 8.3.2 (pub cache) os nomes `tileBuilder`, `panBuffer`, `keepBuffer`, `retinaMode`, `fitCamera`/`CameraFit.bounds` antes de usar; se faltar algo, registrar e adaptar sem trocar de versão.

## Tasks
| ID | Title | Files | ACs | Depends on | Level | Model | Done when |
|---|---|---|---|---|---|---|---|
| T1 | Tokens do design (cores, raios, tamanhos, sombras) | `lib/app/theme/tokens.dart`, `app_theme.dart`, `test/app/theme_test.dart` | AC-1 | - | S | haiku | `theme_test` confere os valores novos; gates verdes |
| T2 | Fonte Figtree (só se Q3 = sim e o arquivo for fornecido) | `assets/fonts/`, `pubspec.yaml` (fonts), `typography.dart`, `docs/DEPENDENCIES.md` (licença OFL) | AC-1 | T1 | S | haiku | `typography` usa Figtree com pesos 400 a 800; testes de tema verdes |
| T3 | Glifos e estilos de categoria + fixture `POSTE_CAIDO` | `category_icon.dart` (vira painter + fg/tint), `demands/data/mock/fixtures.dart`, testes de category_icon e mock | AC-2 | T1 | M | sonnet | 4 glifos desenhados, teste por código e fallback; testes do mock verdes |
| T4 | Pill de status novo e rótulo "Em andamento" | `core/widgets/status_chip.dart`, usos de `statusSemanticLabel`, testes que esperam "Encaminhada" | AC-3 | T1 | S | haiku | nenhuma ocorrência de "Encaminhada" como rótulo de `emAndamento`; testes atualizados |
| T5 | Read model: `criadoEm`, `numeroProtocolo`, `historico`; filtros de status e categoria | `demanda_proxima.dart`, novo `mudanca_status.dart`, `mock_repara_repository.dart`, `demo_layout.dart`, `nearby_demands_controller.dart`/`state` | AC-4, AC-8, AC-14 | T3 | M | sonnet | testes unitários de mock e controller (filtros, histórico coerente com status) |
| T6 | Agrupamento puro | novo `map/domain/agrupamento.dart`, `test/features/map/domain/agrupamento_test.dart` | AC-6 | - | M | sonnet | testes: sem sobreposição, determinismo com entrada embaralhada, um ponto, pontos idênticos, 0 pontos |
| T7 | `DemandMarker`, `ClusterMarker`, `UserLocationPuck` | `map/presentation/widgets/` (novos), testes de widget | AC-5, AC-6, AC-9 | T1, T3 | M | sonnet | ancoragem da ponta, tamanhos, semântica e estado selecionado testados |
| T8 | Qualidade de tiles no OSM | `map_tile_source.dart`, `test/features/map/data/map_tile_source_test.dart`, `test/helpers/fakes/fake_tile_provider.dart` | AC-13, AC-16 | - | M | sonnet | filtro, fade, `panBuffer` 0, sem retina, cache desligado e cliente de falhas testados |
| T9 | `ReparaMapView` v2: agrupamento, toque em cluster, novos marcadores, controles flutuantes | `repara_map_view.dart`, `repara_map_view_test.dart` | AC-5 a AC-7, AC-9, AC-10, AC-13 | T6, T7, T8 | M | sonnet | testes de widget: clusters por zoom, `fitCamera` no toque, ancoragem, `TileLayer` não recriado |
| T10 | `MapPage` novo: chips, CTA pill, cartões flutuantes, selo demo, sem sheet de lista | `map_page.dart`, `map_location_states.dart`, novo `category_filter_chips.dart`, `map_page_test.dart` | AC-8, AC-10 a AC-13, AC-20 | T5, T9 | M | sonnet | testes de página (estados, filtro, CTA, atribuição em 360x640 x1,3) |
| T11 | Ficha da demanda (m03) e modo lista do cluster | novo `demand_sheet.dart`, `map_page.dart`, `core/formatting/data_hora.dart` se faltar formato | AC-7, AC-14, AC-15 | T4, T5, T10 | M | sonnet | testes: abrir, fechar (4 jeitos), "Também vi", "Ver no mapa", protocolo ausente |
| T12 | Barra de abas no estilo do design (2 abas mantidas) | `app_shell.dart`, `app_shell_test.dart` | AC-20 | T1 | S | haiku | visual por tokens; testes do shell verdes |
| T13 | Ajustar local no mapa real | `adjust_pin_page.dart`, `repara_map_view.dart` (modo seleção), `adjust_pin_page_test.dart` | AC-18 | T9 | M | sonnet | arrastar, distância, limite 100 m, voltar ao GPS testados; `report_flow_test` verde |
| T14 | Provedor com chave @2x (bloqueada por Q1) | `map_tile_source.dart`, `core/config/app_config.dart`, testes de config e tiles | AC-17 | T8 | L | sonnet | chave por `--dart-define`, fallback OSM, chave fora de logs/`toString`; security-reviewer (opus) sem achados altos |
| T15 | Remover código morto | `git rm` de `stylized_map.dart`, `nearby_demands_sheet.dart`, `demand_card.dart`, `map_marker.dart`, `map_header.dart`, `location_pill.dart` se sem uso, e seus testes; `design_system_gallery.dart` | AC-19 | T10, T11, T13 | S | haiku | `flutter analyze` sem import órfão; galeria mostra os componentes novos |
| T16 | Documentação | `docs/DECISIONS.md` (ADR-006: mapa v2 e provedor), `PROJECT_CONTEXT.md`, `DEVICE_CHECKLIST.md` (seção 11), `DEPENDENCIES.md` se T2/T14 | - | T15 | S | haiku | docs batem com o código; checklist de aparelho atualizado |

Revisão: `reviewer` + `security-reviewer` (sonnet) após T1 a T8 e após T9 a T13; `security-reviewer` em opus para T14. QA: testes focados por tarefa, gates completos com build no fim.

Testes removidos/reescritos (precisam de aprovação): `nearby_demands_sheet_test`, `demand_card_test`, `stylized_map_test`, `map_header_test`, `location_pill_test` (removidos com os widgets, se sem uso); `map_marker_test` (substituído pelos testes de T7); `map_page_test` e `adjust_pin_page_test` (reescritos onde afirmam o sheet de lista ou o `StylizedMapCanvas`); expectativas de "Encaminhada" (T4) e de cores (T1) atualizadas para os valores novos.

## Test plan
- Unidade: agrupamento (AC-6), filtros e histórico do mock (AC-4, AC-8), distância/limite do ajuste (AC-18), config da chave (AC-17), `MapTileSource` (AC-16).
- Widget: marcadores (AC-5, AC-9), `ReparaMapView` com `FakeTileProvider` (AC-6, AC-7, AC-13), `MapPage` (AC-8, AC-10 a AC-12, AC-20 em 360x640 x1,3 e x2,0), ficha (AC-14, AC-15), ajuste (AC-18), tema (AC-1 a AC-3).
- Integração: `test/integration_like/report_flow_test.dart` (AC-19).
- Manual em aparelho (DEVICE_CHECKLIST 11): fluidez de pan/zoom com 50+ pinos, nitidez dos tiles, fade, aviso offline, atribuição, ponto do usuário, ficha com gestos, ajuste do pino. Sem aparelho, fica NOT RUN.

## Risks and mitigations
- Recalcular clusters a cada quadro trava em Android modesto: recalcular só no fim do movimento e em troca de zoom inteiro; teste com 200 pontos dentro de orçamento.
- Filtro de cor sobre tiles OSM continua sendo OSM: política OSMF proíbe distribuição; release público exige T14 (B) ou servidor próprio.
- Chave do provedor é pública no binário (extraível do APK); restringir por origem/app NÃO a protege em cliente nativo (o `HttpClient` do Dart não envia Origin/Referer e o User-Agent é falsificável). Mitigações: chave dedicada por app/ambiente com só os serviços necessários, teto rígido de cota e alertas de uso, procedimento de rotação, chave SEPARADA para geocodificação (T17) e, em produção, tiles/geocodificação via proxy no backend; nunca no git; registrar no ADR-006. Novo terceiro recebe área e IP: aviso de privacidade antes do release.
- Mudar tokens globais altera telas fora do mapa (registro, acompanhamento) antes das fases B/C: aceitável, pois as telas usam tokens; a revisão visual dessas telas entra nas fases seguintes.
- Remover o sheet de lista tira a alternativa em lista para leitor de tela: pinos e clusters são botões semânticos e o cluster tem modo lista (AC-7); reavaliar com Q4.
- "Em andamento" na pill e "Encaminhada" na linha do tempo do acompanhamento convivem até a fase C: registrado como dívida da fase C.
- APIs do `flutter_map` 8.3.2 podem não ter algum parâmetro: verificar no código do pacote antes (Design) e adaptar sem trocar de versão.

## Rollout
Sem flags. Ordem T1 a T16 mantém o build verde a cada tarefa. T14 só depois de Q1; sem ela a fase A fecha com o OSM demo (A).

## Roadmap (specs futuras)
- **Fase B, registro** (m04, m05, m07): 1 a 5 fotos com contador e miniaturas (contrato: `fotos` 1 a 5, 10 MB cada, 50 MB total), Detalhes com grade 2x2 de categorias e cartão de local com minimapa, remoção (Q6) da etapa de Semelhantes antes do envio, tela de resultado com as variantes Processando/Somado/Nova/Em revisão (`StatusOcorrencia`; como o app sabe o desfecho é UNKNOWN, só `{status: RECEBIDA, codigoRastreio}` está no contrato), "Também vi este problema" com categoria pré-selecionada.
- **Fase C, acompanhamento** (m08, m09): aba "Meus registros", consulta de código, aviso "Salvos só neste aparelho" (persistência local exige regra de `allowBackup` do ADR-002 e talvez pacote novo), linha do tempo com o protocolo da prefeitura, compartilhar (pacote novo `share_plus`: aprovação).
- **Fase D, entrada e conta** (m01, m10): Google opcional e vínculo de registros; bloqueada pelo contrato de autenticação (UNKNOWN) e por pacotes novos.
- **Fase E, API real**: `POST /ocorrencia` multipart e leituras, quando o backend publicar endpoints e auth.

## Assumptions
- O artboard pedido é o conjunto de telas do cidadão em `Cidadao.dc.html` (Q10).
- A fase A usa só dados do mock; os campos novos do read model seguem nomes do contrato, sem endpoint.
- Os paths SVG dos glifos do design podem ser redesenhados em `CustomPainter` (traços simples).

## Open questions
| # | Question | Blocking? | Owner | Answer |
|---|---|---|---|---|
| Q1 | Provedor de tiles para qualidade: (A) só OSM demo com filtro; (B) provedor raster com chave @2x (qual: MapTiler, Stadia, CARTO, Mapbox; conta, termos, preço, quem guarda a chave); (C/D) vetorial com pacote novo. Recomendado: A agora + B. | Sim, para T14 | usuário | |
| Q2 | "Buscar endereço ou bairro" exige geocodificação (serviço externo; Nominatim não permite autocompletar). Implementar com qual provedor, ou deixar fora da fase A (padrão)? | Sim, para a busca | usuário | |
| Q3 | Trocar Sora por Figtree (OFL)? Se sim, fornecer o arquivo TTF variável (download é ação externa). Padrão: manter Sora até o arquivo chegar. | Não | usuário | |
| Q4 | Remover a lista "N demandas por perto" do mapa, como no design? Padrão: sim. | Não | produto | |
| Q5 | Usar "Em andamento" (valor do backend) e não "Encaminhada"; "Protocolo da prefeitura" = `numero_protocolo` e "código de acompanhamento" = `codigoRastreio`. Confirmar com backend. | Não | produto/backend | |
| Q6 | Fase B: tirar a tela de Semelhantes antes do envio (o design deixa o agrupamento para o backend)? | Não (fase B) | produto | |
| Q7 | Manter botões de zoom (acessibilidade, alternativa a pinça) embora o design só mostre "Centralizar"? Padrão: manter. | Não | produto | |
| Q8 | Mapa mostra só demandas não encerradas (nota RF10 do design)? Padrão: sim. | Não | produto | |
| Q9 | Aba e botão "Conta" ficam fora até existir contrato de autenticação? Padrão: sim. | Não | produto | |
| Q10 | O id `66bb4b2e42a8` não está no arquivo local; confirmar que é o board do cidadão (m01 a m10). | Não | usuário | |

## Decisões do usuário (2026-11-19)
- Q1: provedor **MapTiler**, estilo **Streets v2** (trocado de Pastel para Streets v2 por decisão do usuário em 2026-11-19 (pastel ficou sem vida)) (raster @2x, `MAP_TILE_KEY` por `--dart-define`; a chave não entra no repositório: o usuário a passa na execução, e o ambiente bloqueou criar arquivo local de chave). Aprovado como dependência de serviço externo; sem pacote novo.
- Q2: busca de endereço com a **geocodificação do MapTiler** (chave SEPARADA da dos tiles, ver docs/DEPENDENCIES.md). Nova tarefa T17.
- T14 (revisão): a chave é pública; restringir por origem/app não protege clientes nativos. Mitigações em docs/DEPENDENCIES.md (chave por app/ambiente, teto de cota, rotação, proxy no backend em produção). Release sem `MAP_TILE_KEY` usa OSM demo, o que conflita com a política da OSMF: decisão de produto a rever.
- Q3: trocar Sora por **Figtree** (OFL); o orquestrador/implementer baixa os TTF do repositório oficial google/fonts.
- Q4 sim (sem lista no mapa); Q5 sim (Em andamento; protocolo = `numero_protocolo`; código = `codigoRastreio`); Q6 só fase B; Q7 manter zoom; Q8 sim; Q10 confirmado (board do cidadão, código RPR-7K2M-Q9XT).
- Q9: **implementar Entrar (m01) e Conta (m10)**; acesso anônimo apenas "libera passagem" (sem auth real). Nova tarefa T18. Google sem contrato/pacote: botão presente mas sem fluxo real (aviso "em breve"); registrado como decisão.
- Remoção/reescrita dos testes listados em "Testes removidos/reescritos": aprovada ("pode seguir").
- Commit: só o usuário aprova depois (não commitar).

## Tarefas adicionadas
| ID | Title | Files | ACs | Depends on | Level | Model | Done when |
|---|---|---|---|---|---|---|---|
| T17 | Busca de endereço (m02) com geocodificação MapTiler | `map/data/geocoding_source.dart` (+ interface em domain), `map_page.dart`, providers, testes com fake | novo AC-22 | T14 | M | sonnet | campo de busca com debounce, resultados, câmera vai ao resultado, falha tratada; texto digitado não vai a log; testes sem rede |
| T18 | Entrar (m01) e Conta (m10) com acesso anônimo | `features/account/...`, `app_router.dart`, `app_shell.dart` | novo AC-23 | T12 | M | sonnet | tela Entrar com "Continuar sem entrar" que libera o app, Google desabilitado/"em breve", aba/tela Conta; sem token, sem persistência de credencial |

- **AC-22**: busca de endereço usa só o `GeocodingSource` (único ponto que conhece URL e chave), com viés para a posição do mapa, sem autocompletar a cada tecla (debounce), com estados carregando/vazio/erro; nunca loga o texto nem a coordenada.
- **AC-23**: Entrar mostra as ações do design; o acesso anônimo entra no app sem autenticação real; Conta mostra o estado anônimo; nenhum fluxo de credenciais é simulado como real.

## Progress
Resumo (2026-11-19). Todas as tarefas T1 a T18 concluídas sem escalonamento de modelo. Modelos: haiku em T1, T2, T4, T12, T15 e na checklist da T16; sonnet em T3, T5 a T11, T13, T14, T17, T18 e nas rodadas de correção. Revisões: reviewer + security-reviewer (sonnet) após T1-T8, após T9-T13 e no fim (T14-T18); security-reviewer opus em T14. Gates finais: format, lint, 1289 testes e whitespace PASS; build NOT RUN (não configurado). Desvios da spec: T14 usa MapTiler (Q1), T17/T18 adicionadas (Q2/Q9), Figtree como fonte variável, N/S/L/O restaurados no ajuste do pino, fator de espaçamento do layout demo 1.25 -> 1.5 (AC-17 do mapa anterior intacto), pino selecionado fora do agrupamento. Pendências: verificação em aparelho (DEVICE_CHECKLIST 11), restrições/cota da chave no painel MapTiler, links e logo de atribuição, seções 7 e 9 da checklist ainda no desenho antigo, projectToMapArea/unprojectFromMapArea e ReparaSizes.locationPillHeight sem uso (limpeza opcional).

### T18 notes (implementer)
- `features/account`: `AcessoController` (Notifier, `naoIniciado | anonimo`, in memory only, no token or PII), `EntrarPage` (`/entrar`, outside the shell), `AccountPage` (third tab "Conta", `/conta`), `GoogleButton`. Phase D owns persistence, the anonymous session (`sessao_anonima`), `installation_id` and real auth; the backend contract is UNKNOWN (docs/API_CONTRACT.md).
- Gate: `buildAppRouter(acessoLiberado:)`; `appRouterProvider` passes a reader of the access state. Redirect: not released and not `/entrar` -> `/entrar`; released and `/entrar` -> map. No gate when the param is null (most tests build the router directly). "Continuar sem conta" sets the state and `go('/')`, so system back from the map does not return to Entrar. `pumpApp(acesso:)` and `report_flow_scenarios` start released by default (`test/helpers/acesso_overrides.dart`).
- Design m01/m10 copy kept; deviations for honesty: the "criar uma depois e levar seus registros junto" promise became "Criar conta ainda não está disponível nesta versão de demonstração"; "Seus registros ficam só neste aparelho" became "só neste aparelho, enquanto o app estiver aberto" (protocol list is in memory); Google button on Entrar shows "Entrar com Google ainda não está disponível nesta versão de demonstração." and does nothing else; on Conta the Google button and the "Levar os N registros" checkbox are disabled. `DemoBadge` on both screens. No "Trocar de acesso" (not in the design). Tab label stays "Meus protocolos" (repo term; design says "Meus registros"). Button label is the design's "Continuar sem conta".
- Device check pending: visual match of the Entrar hero (simplified decorative pins instead of the SVG city map).

### T17 notes (implementer)
- Search via `GeocodingSource` (domain) and `MapTilerGeocodingSource` (data, only place with URL and key); `MapSearchController` (min 3 chars, 450 ms debounce, one request in flight, generation token); `MapSearchField` + `MapSearchResults` in `MapPage` between the demo badge and the chips. `GEOCODING_KEY` falls back to `MAP_TILE_KEY`; with neither the field is hidden (choice: no disabled field, the layout does not need it). Proximity = map camera centre rounded to 3 decimals. Results card ends above the attribution and CTA (AC-13); opening the ficha or a cluster list closes the search. Verified API facts and UNKNOWNs (429, bbox order, terms, caching) in docs/DEPENDENCIES.md. Device check pending: real request with a key, keyboard behavior with the shell Scaffold resizing the body.

### T14 notes (implementer)
- MAP_TILE_KEY read in AppConfig (validated, never in toString/errors); MapTileSource.maptiler/paraChave; mapTileSourceProvider falls back to OSM without key; @2x chosen by devicePixelRatio >= 2 in ReparaMapView. MapTiler URL form and open items in docs/DEPENDENCIES.md (style id unverified, attribution links and free-plan logo pending).
