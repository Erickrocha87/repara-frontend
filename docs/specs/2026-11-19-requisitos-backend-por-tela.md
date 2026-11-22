---
title: Requisitos do backend derivados das telas do app do cidadão
status: needs-input
approved-by:
level: M
created: 2026-11-19
areas: [app]
---
# Requisitos do backend por tela (relatório)

## Summary
Mapeia o que cada tela do app Flutter lê e grava e propõe o catálogo de endpoints e serviços internos que o backend Java precisa ter. Isto é um relatório de análise. Nada aqui é contrato. Hoje o único endpoint confirmado é `POST /ocorrencia` (`docs/API_CONTRACT.md`). Todo o resto é proposta e depende de decisão do backend (ver "Perguntas").

**Rótulos usados em todo o documento**
- **[CONF]**: confirmado em `docs/API_CONTRACT.md` (dono, 2026-11-18).
- **[TELA]**: derivado do código das telas, com `arquivo:linha` (linhas de 2026-11-19; caminhos relativos a `lib/features/` quando não indicado).
- **[PROP]**: proposta deste relatório, não confirmada; precisa de decisão do backend.

## Complexity
| Logic | Blast radius | Novelty | Sensitivity | Ambiguity | Verification | Total | Level |
|---|---|---|---|---|---|---|---|
| 0 | 0 | 0 | 1 | 2 | 0 | 3 | M |

- Sensitivity 1: o relatório trata de auth, sessão, código de rastreio e localização, mas não muda nenhum deles.
- Ambiguity 2: auth, posse dos registros anônimos, etapa de semelhantes e formato do código estão em aberto.
- Implementar o catálogo depois (backend e cliente HTTP) é **L**: sessões e tokens, contrato público, upload de PII e várias camadas ao mesmo tempo.

## Context
- Interface única de dados do app: `demands/domain/repositories/repara_repository.dart:17-52` (5 operações: `demandasProximas`, `categorias`, `demandasSemelhantes`, `registrarOcorrencia`, `acompanhamento`). Hoje só existe o mock (ADR-001).
- Rotas: `app/router/app_routes.dart:7-40`. Design das fases B a E: `docs/specs/2026-11-18-redesign-cidadao-mapa.md` (seção "Roadmap"). O arquivo `Cidadao.dc.html` não está no repositório.
- Requisitos do backend que já estão registrados: ADR-003 (local e ajuste de 100 m), ADR-004 (código de rastreio), ADR-006 (MapTiler e chave).

## 1. Inventário por tela
| Tela (rota) | Lê | Grava / ação | Capacidade de backend | Fonte |
|---|---|---|---|---|
| Entrar (`/entrar`) | nada | "Continuar sem conta" (hoje só um flag em memória); "Continuar com o Google" (hoje sem fluxo) | sessão anônima; login Google | [TELA] `account/presentation/pages/entrar_page.dart:47-55` |
| Mapa (`/`) | demandas perto do centro, num raio de 2000 m; categorias para os chips | filtro por categoria (feito no cliente); o app só mostra ABERTA e EM_ANDAMENTO (filtro no cliente) | demandas por área, com filtro; categorias | [TELA] `demands/application/nearby_demands_controller.dart:142-177`, `:105-125`; `map/domain/map_region.dart:8`; `demands/application/demands_providers.dart:35` |
| Ficha da demanda (sheet no mapa) | categoria, endereço, relatos, `criadoEm`, histórico de status, `numeroProtocolo` | "Também vi este problema" (abre a captura) | detalhe da demanda com histórico; endereço | [TELA] `map/presentation/widgets/demand_sheet.dart:14-19`, `:50-51`, `:72-79`, `:137-143`; `demands/domain/entities/demanda_proxima.dart:30-60` |
| Busca de endereço (no mapa) | lugares para o texto digitado, com viés pelo centro do mapa | nada | geocodificação (hoje direto no MapTiler) | [TELA] `map/domain/geocoding_source.dart:100-108`; `map/presentation/pages/map_page.dart:586` |
| Captura (`/report/capture`) | GPS e câmera do aparelho | foto (câmera ou galeria) e coordenada no rascunho | nenhuma (só local) | [TELA] `report/presentation/pages/capture_page.dart:26-37` |
| Detalhes (`/report/details`) | categorias; categoria sugerida (mock: a primeira da lista, "87%") | categoria, descrição obrigatória (sem limite de tamanho) | categorias; **classificador de categoria** (se a sugestão virar real) | [TELA] `report/presentation/pages/details_page.dart:29-32`, `:49-51`, `:214-215` |
| Ajustar local (`/report/adjust-pin`) | leitura do GPS e precisão | coordenada ajustada (até 100 m da leitura) | o backend revalida os 100 m (ADR-003) | [TELA] `report/presentation/pages/adjust_pin_page.dart:73`, `:140`; `report/application/report_draft_state.dart:27-34` |
| Semelhantes (`/report/similar`) | demandas ativas parecidas (distância, relatos, idade, alta/média) | "É o mesmo problema" (envia com `demandaExistenteId`) ou "registrar novo" | busca de semelhantes antes do envio; envio somado a uma demanda | [TELA] `report/presentation/pages/similar_demands_page.dart:21-31`; `report/application/report_submission_controller.dart:45-81`; `demands/domain/entities/demanda_semelhante.dart:1-37` |
| Protocolo / sucesso (`/report/success`) | `codigoRastreio`, `somadoAExistente`, `relatosTotais` | copiar código; "Acompanhar demanda" | resposta do envio; desfecho do matching | [TELA] `report/presentation/pages/success_page.dart:47-69`; `report/domain/resultado_envio.dart:17-30` |
| Meus protocolos (`/protocolos`) | lista de códigos (hoje só em memória) | "Registrar ocorrência" | listar as ocorrências do usuário ou do aparelho | [TELA] `tracking/application/meus_protocolos_controller.dart:3-23`; `tracking/presentation/pages/my_protocols_page.dart:33-41` |
| Acompanhamento (`/protocolos/:codigo`) | categoria, status, relatos, dias em aberto, "#N na fila", linha do tempo de 4 etapas com órgão | copiar código; "Ver no mapa" (abre a demanda) | rastreio por código; detalhe da demanda | [TELA] `tracking/presentation/pages/protocol_detail_page.dart:64-74`, `:86`; `tracking/domain/acompanhamento_demanda.dart:17-22`, `:40-45`, `:95-96`; `tracking/presentation/widgets/protocol_summary_card.dart:98-104` |
| Conta (`/conta`) | estado anônimo; quantidade de registros | Google e "Levar os N registros deste aparelho" (os dois hoje desabilitados) | perfil; login Google; vincular registros anônimos à conta | [TELA] `account/presentation/pages/account_page.dart:35-55`, `:60`, `:142`, `:159-164` |
| Fase B (design m04, m07) | resultado do envio em 4 variantes: Processando / Somado / Nova / Em revisão | 1 a 5 fotos | status assíncrono da ocorrência | [PROP], a partir da spec `2026-11-18-redesign-cidadao-mapa.md` (Roadmap) e do `StatusOcorrencia` [CONF] |

Nenhuma tela pede push, e-mail ou compartilhamento. Push está fora de escopo (`docs/IMPLEMENTATION_SPEC.md:104`). Compartilhar é da fase C e precisa de um pacote novo.

## 2. Catálogo de endpoints para o cliente
Convenções [PROP]: JSON em camelCase (só `codigoRastreio`, `categoriaId` e `statusCode` estão confirmados), datas em ISO-8601 UTC, erros no envelope `StandardError` [CONF] com um conjunto de `internalCode` a definir, e `Authorization: Bearer <token>` (esquema UNKNOWN [CONF]).

| ID | Método e path | Request | Response | Auth | Erros | Tela | Prioridade | Rótulo |
|---|---|---|---|---|---|---|---|---|
| E1 | `POST /sessoes/anonimas` | `{installationId (uuid), plataforma, versaoSistema?, versaoAplicativo?}` | `{token, expiraEm?}`; faz upsert de `dispositivo` pelo `installation_id` e cria uma `sessao_anonima` | nenhuma | 400, 429 | Entrar | MVP | [PROP] (tabelas [CONF]) |
| E2 | `POST /auth/google` | `{idToken, installationId}` | `{token, usuario: {id, nome, email}}` | nenhuma | 400, 401 (idToken inválido), 409 | Entrar, Conta | Depois (fase D) | [PROP] |
| E3 | `DELETE /sessoes/atual` | nada | 204; preenche `revogado_em` | sessão | 401 | Conta (sair; ainda não está no design) | Depois | [PROP] (coluna [CONF]) |
| E4 | `GET /me` | nada | `{tipo: ANONIMO\|USUARIO, nome?, email?, totalOcorrencias}` | sessão | 401 | Conta | Depois | [PROP] |
| E5 | `POST /me/vincular-ocorrencias` | `{}` (as ocorrências do dispositivo da sessão anônima) | `{vinculadas: n}`; preenche `ocorrencia.usuario_id` | sessão de conta + prova da sessão anônima | 401, 409 | Conta ("Levar os N registros") | Depois | [PROP] |
| E6 | `GET /categorias` | nada | `[{id, codigo, nome}]` (`raioMatchingMetros` opcional, ver G11) | sessão ou pública | 5xx | Mapa (chips), Detalhes | MVP | [PROP] (tabela [CONF]) |
| E7 | `GET /demandas` | `bbox=oeste,sul,leste,norte` (ou `lat,lng,raio`), `categoriaId?`, `status?` (padrão ABERTA,EM_ANDAMENTO), `limite` (teto de 500) | `{itens: [{id, categoriaId, status, latitude, longitude, relatos, criadoEm, numeroProtocolo?, endereco?}], truncado}` | sessão ou pública | 400 (bbox grande demais), 429 | Mapa | MVP | [PROP] |
| E8 | `GET /demandas/{id}` | nada | resumo + `historico: [{statusAnterior?, statusNovo, alteradoEm}]` (sem `gestor_id`) | sessão ou pública | 404 | Ficha; "Ver no mapa" | MVP | [PROP] (`historico_status_demanda` [CONF]) |
| E9 | `POST /demandas/semelhantes` | `{categoriaId, latitude, longitude}` | `[{id, distanciaMetros, relatos, criadoEm, semelhanca}]`, da mais próxima à mais distante | sessão | 400, 429 | Semelhantes | Só se Q4 = manter | [PROP] |
| E10 | `POST /ocorrencia` | multipart: `categoriaId`, `fotos` (1 a 5, até 10 MB cada e 50 MB no total), `latitude`, `longitude`, `descricao` | `{status: "RECEBIDA", codigoRastreio}` | UNKNOWN | `StandardError` (400) | Semelhantes / Detalhes (envio) | MVP | **[CONF]** |
| E10+ | extensões de E10 | header `Idempotency-Key`; campos `precisaoGps`, `origemLocalizacao` (GPS/AJUSTADA/GALERIA), `latitudeGps`/`longitudeGps` (leitura original), `demandaExistenteId?` (se Q4 = manter) | igual | sessão | 409 (idempotência), 413, 415, 422 | Envio | MVP | [PROP] (G3, G6, G13; ADR-003/004) |
| E11 | `POST /ocorrencias/consulta` | `{codigoRastreio}` (no corpo, fora da URL e dos access logs) | `{codigoRastreio, status (StatusOcorrencia), categoriaId, criadoEm, demanda?: {id, status, relatos, criadoEm, numeroProtocolo?, historico}}` | nenhuma (o código é a credencial de leitura) | 404 uniforme, 429 | Acompanhamento; resultado da fase B (polling) | MVP | [PROP] (requisitos do ADR-004) |
| E12 | `GET /me/ocorrencias` | `cursor?`, `limite?` | `{itens: [{codigoRastreio, status, categoriaId, criadoEm, demandaId?}], proximoCursor?}`; escopo: o dispositivo (anônimo) ou o `usuario_id` (conta) | sessão | 401 | Meus protocolos; contagem na Conta | MVP (se Q3 = servidor) | [PROP] |
| E13 | `GET /geocoding/busca` | `q` (3 caracteres no mínimo), `proximidade` (arredondada a 3 casas) | `[{nome, descricao, latitude, longitude, limites?}]` | sessão | 429, 502 | Busca no mapa | Antes do release público | [PROP] (ADR-006 já prevê o proxy) |
| E14 | `GET /tiles/{z}/{x}/{y}` (proxy) | nada | imagem | sessão ou assinatura | 429 | Mapa, Ajustar local | Opcional | [PROP] (ADR-006) |

Não implicado pelas telas atuais: push (registro de token de push), e-mail ou senha do cidadão, sugestão automática de categoria (E15, `POST /categorias/sugestao` com a foto; só se Q12 = sim).

## 3. Funções internas do backend (não expostas ao app)
| ID | Serviço | O que faz | Rótulo e fonte |
|---|---|---|---|
| S1 | Sessões | Token opaco gerado com CSPRNG; guarda só o hash (`token_hash`); valida `revogado_em`/`expira_em`; atualiza `ultimo_acesso_em` | tabelas [CONF]; regras [PROP] |
| S2 | Identidade Google | Verifica o ID token (assinatura, `aud`, `iss`, `exp`); cria ou vincula `usuario` | [PROP]; G15 |
| S3 | Recepção da ocorrência | Valida os campos [CONF] e um limite de tamanho da descrição [PROP]; checa o MIME pelo conteúdo; remove EXIF; aplica idempotência e rate limit por dispositivo/IP; revalida os 100 m (ADR-003); grava com `status=RECEBIDA` | regras de campo [CONF]; resto [PROP] |
| S4 | Armazenamento de fotos | Envio para S3 privado com chave aleatória (`chave_armazenamento`), `tipo_conteudo`, `tamanho_bytes`; nunca devolve URL pública ("As fotos enviadas não ficam públicas", `demand_sheet.dart:49`) | tabela [CONF]; política [PROP] |
| S5 | Código de rastreio | Gerado no servidor, com CSPRNG e ao menos 80 bits; único; cabe em `varchar(20)` | ADR-004 + coluna [CONF]; ver G14 |
| S6 | Matching assíncrono | Leva RECEBIDA a PROCESSANDO. Candidatas: demandas ativas da mesma categoria a até `raio_matching_metros`. Calcula os scores de geo, texto e imagem (embeddings de 1024 dimensões) e o `score_final`. Toma a decisão ASSOCIAR, REVISAR ou CRIAR_DEMANDA, grava `matching_ocorrencia` (só inserção) e leva a ocorrência a ASSOCIADA, EM_REVISAO ou NOVA_DEMANDA, ligando `demanda_id` | enums e tabelas [CONF]; limiares e fila [PROP] |
| S7 | Revisão do gestor | Cria `revisao_matching` (ASSOCIAR/NAO_ASSOCIAR) e muda a ocorrência. O efeito de NAO_ASSOCIAR é UNKNOWN | [CONF] parcial |
| S8 | Ciclo da demanda | Transições de `StatusDemanda`, `encerrado_em`, `historico_status_demanda` (sistema ou gestor), `numero_protocolo` preenchido pelo gestor | [CONF] |
| S9 | Agregados de leitura | `relatos` = contagem de ocorrências por demanda; posição da demanda (a da 1ª ocorrência ou um centróide: UNKNOWN); índice espacial para E7 | [PROP] |
| S10 | Geocodificação reversa | Endereço da demanda, calculado na criação (se Q7 = sim) | [PROP] |
| S11 | Antiabuso | Rate limit em E1, E9, E10 e E11; resposta uniforme e de tempo parecido em E11 (ADR-004) | [PROP] |
| S12 | Vínculo de conta | Move as ocorrências do dispositivo (`usuario_id` nulo) para o usuário (E5) | [PROP] |
| S13 | Privacidade/LGPD | Retenção de fotos e coordenadas; exclusão de conta; logs sem código nem coordenada | [PROP] |
| S14 | Painel do gestor (outro cliente) | Fila de revisão, mudança de status, protocolo da prefeitura. Fora das telas do cidadão | [PROP] |

## 4. Divergências entre o modelo do app (mock) e o do backend
| # | Divergência | Evidência | Proposta |
|---|---|---|---|
| G1 | As etapas "Confirmada" e "Encaminhada", o órgão e a "#N na fila" não existem no backend | `acompanhamento_demanda.dart:17-22`, `:40-45`, `:95-96`; `protocol_summary_card.dart:98-104` | Linha do tempo vinda de `historico_status_demanda` + `StatusOcorrencia`; tirar fila e órgão (Q9) |
| G2 | "Protocolo" e "código": o app chama o `codigoRastreio` de "Protocolo de acompanhamento" e de "Meus protocolos"; "Protocolo da prefeitura" é o `numero_protocolo` | `success_page.dart:48`; `my_protocols_page.dart:32`; `demand_sheet.dart:50` | Já decidido no design (spec do redesign, Q5); falta o backend confirmar. Renomear os rótulos na fase C |
| G3 | A coluna `precisao_gps` existe, mas `POST /ocorrencia` não tem esse campo; o app tem o dado | `report_submission_controller.dart:174-180` | Campo `precisaoGps` (E10+) |
| G4 | `dispositivo_id` é obrigatório na ocorrência, mas não está no request; `installation_id` "é gerado pelo app" e o app não gera nenhum | API_CONTRACT (dispositivo) | Sessão de E1 no header; o app gera e persiste o `installationId` |
| G5 | Meus protocolos fica só em memória; quem é dono de uma ocorrência anônima não está definido | `meus_protocolos_controller.dart:3-23` | Q3 |
| G6 | O envio leva `demandaExistenteId`, que não existe no contrato | `report_submission_controller.dart:66-81` | Q4 |
| G7 | A resposta do envio não tem `demandaId`, `relatosTotais` nem `somadoAExistente`; o desfecho é assíncrono | `resultado_envio.dart:22-30`; `success_page.dart:62-69` | Tela de resultado com "Processando" e polling em E11 (fase B) |
| G8 | O app envia 1 foto; o contrato aceita de 1 a 5 | `report/domain/nova_ocorrencia_draft.dart:25` | Fase B |
| G9 | `enderecoFormatado`, `tituloExibicao` e `distanciaMetros` são de demo | `demanda_proxima.dart:30-45` | Distância calculada no cliente; endereço: Q7 |
| G10 | A semelhança é alta/média no app; no backend são scores de 0 a 1 | `demanda_semelhante.dart:1-5` | Faixas definidas pelo backend (E9) |
| G11 | `Categoria.raioMatchingMetros` está no modelo do app, mas o app só o usa no mock | `categoria.dart:13`; `mock_repara_repository.dart:165` | Não expor (regra do servidor) ou expor como informativo |
| G12 | Falhas do app: dadosIndisponiveis, envioFalhou e outras; não existe "não encontrado", "limite" nem "validação" | `demands/domain/failures/repara_failure.dart:12-26`; `acompanhamento_demanda.dart:11-15` | Definir `internalCode`s e mapear para falhas tipadas |
| G13 | A origem do local (GPS, ajustada, galeria) e a leitura original do GPS não chegam ao servidor (ADR-003) | `origem_localizacao.dart:2-8`; `report_draft_state.dart:27-34` | Campos de E10+ |
| G14 | Formato do código: o mock usa `REP-DEMO-NNNNNN`; o design usa `RPR-7K2M-Q9XT` (8 caracteres base32, cerca de 40 bits); o ADR-004 pede 80 bits ou mais; a coluna é `varchar(20)` | `mock_repara_repository.dart:226`; spec do redesign "Decisões do usuário" | Q6 |
| G15 | Uma conta Google não tem senha, mas `usuario.hash_senha` e `nome_usuario` são obrigatórios e não há coluna para o `sub` do provedor | tabela `usuario` [CONF] | Mudança de schema no backend (Q5) |
| G16 | Uma demanda com um único relato expõe no mapa o ponto exato do cidadão | E7 + `demanda.localizacao` | Q10 (arredondar a posição ou mostrar só a partir de N relatos) |

## 5. Ordem sugerida de entrega
1. Base do contrato: convenções (G12, nomes, datas), E1 (sessão anônima), E6.
2. E10 + E10+ com S3, S4, S5 e um S6 mínimo (só geo; na dúvida, NOVA_DEMANDA).
3. E11 (rastreio) e E12 (meus registros). Liberam as fases B e C do app.
4. E7 e E8 (mapa e ficha). Liberam a troca do mock do mapa.
5. S6 completo (texto e imagem), S7 e S8 com o painel do gestor; E9 se Q4 = manter.
6. E2, E4, E5 e E3 (conta Google, fase D).
7. E13 e E14 (proxy) antes do release público; push só se o produto pedir.

No app, cada passo entra atrás de `ReparaRepository` (ADR-001), sem mudar as telas, exceto G1, G7 e G8.

## Out of scope
Implementar o backend ou o cliente HTTP; editar `docs/API_CONTRACT.md` (o `contract-auditor` só registra fatos depois que o backend confirmar); o painel do gestor em detalhe.

## Tasks
Nenhuma tarefa de implementação. Próximos passos: (a) o usuário ou o backend responde Q1 a Q12; (b) o `contract-auditor` registra no `API_CONTRACT.md` só o que o backend confirmar; (c) uma spec por fase (B, C, D, E) para o cliente HTTP.

## Risks and mitigations
- Propostas tratadas como contrato: cada linha leva o rótulo [PROP]; o `API_CONTRACT.md` não muda.
- Código de rastreio fraco (G14) permite adivinhar e ler ocorrências alheias: 80 bits ou mais, rate limit e resposta uniforme (ADR-004).
- Localização: E7 (G16) e E9 revelam onde o cidadão estava; o proxy de geocodificação e de tiles centraliza IP e área vista: aviso de privacidade e retenção mínima (S13).
- Fotos com EXIF ou rostos: remover o EXIF (S3) e manter o bucket privado (S4).
- Envio duplicado em reenvios: `Idempotency-Key` (E10+).
- O backend vira gargalo do MapTiler se fizer proxy (E13/E14): cache curto no servidor, conferindo os termos da MapTiler (UNKNOWN).

## Open questions
| # | Pergunta | Bloqueia? | Dono | Padrão recomendado |
|---|---|---|---|---|
| Q1 | Esquema de auth: token opaco Bearer emitido por E1 a partir do `installationId`? Ele expira? | Sim (E1 e tudo o que exige sessão) | backend | Bearer opaco, sem expiração (`expira_em` nulo), revogável |
| Q2 | `POST /ocorrencia` exige sessão? | Sim (E10) | backend | Sim, a sessão anônima de E1 (rate limit e posse) |
| Q3 | Meus protocolos: lista no servidor por sessão/dispositivo (E12) ou códigos guardados só no aparelho? | Sim (fase C) | produto/backend | Servidor (E12), com os códigos também guardados localmente |
| Q4 | Manter a etapa de Semelhantes antes do envio (E9 + `demandaExistenteId`) ou deixar o matching só no servidor? | Sim (fase B) | produto | Remover; o servidor decide (S6) e o resultado mostra a variante |
| Q5 | Login Google no MVP? Haverá cadastro com e-mail e senha para o cidadão? | Não (fase D) | produto | Google depois, na fase D; sem senha para o cidadão |
| Q6 | Formato do código de rastreio (G14) | Sim (S5) | backend/produto | 16 caracteres base32 (80 bits); a separação em grupos é só de exibição no cliente |
| Q7 | A ficha mostra endereço? Se sim, o backend faz a geocodificação reversa e guarda o resultado (coluna nova) | Não | produto | Sim, guardado na criação da demanda |
| Q8 | Proxy de geocodificação e tiles no backend antes do release? | Não (release) | produto/backend | Sim antes do release público; no MVP o app segue chamando o MapTiler direto |
| Q9 | Linha do tempo do acompanhamento só com os dados reais (G1)? | Não (fase C) | produto | Sim |
| Q10 | Mostrar no mapa uma demanda com 1 relato na posição exata (G16)? | Não | produto/privacidade | Arredondar para cerca de 50 m |
| Q11 | Consulta por área: bbox ou centro + raio? Qual o teto de itens? | Não | backend | bbox e 500 itens |
| Q12 | A sugestão de categoria em Detalhes vira um classificador real (E15)? | Não | produto | Não no MVP; remover a sugestão mock |

## Progress
