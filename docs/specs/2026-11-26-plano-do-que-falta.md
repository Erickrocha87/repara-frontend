---
title: Plano do que falta (backend, painel web e app)
status: draft
approved-by:
level: L (plano geral, não é spec de uma tarefa)
created: 2026-11-26
areas: [backend (C:\repara\backend\repara-backend), painel web (C:\repara\frontend\repara-web), app (C:\repara\frontend\repara)]
---
# Plano do que falta

**Fontes:** git log/status dos três repositórios (lidos em 2026-11-26), spec `2026-11-24-backend-rotas-de-dados-do-painel.md` (Progress e "Modo autônomo"), `2026-11-23-backend-login-servidor-limite-e-revogacao.md` (BK10, Q18, Q19), `2026-11-22-integracao-frontend-backend.md` (T18, Progress), backend `docs/specs/2026-11-19-backend-gap-e-tarefas.md` (T14b, exclusão de conta), BC (`backend docs/API_CONTRACT.md`), `docs/PROJECT_CONTEXT.md` de cada repo, `DEVICE_CHECKLIST.md`, `DECISIONS.md` (M4), redesign `2026-11-18`.
Itens que não consegui confirmar no código ou no git estão marcados **UNKNOWN**.

**Planos por repositório:** `C:\repara\backend\repara-backend\docs\specs\2026-11-26-plano-pendencias-backend.md` · `C:\repara\frontend\repara-web\docs\specs\2026-11-26-plano-pendencias-painel.md` · `C:\repara\frontend\repara\docs\specs\2026-11-26-plano-pendencias-mobile.md`

## 1. Onde estamos

**Backend** (ramo `refactor/entities-migrations-repositories`, **56 commits à frente do remoto, sem push**)
- Rotas do cidadão, login Google do cidadão, login do servidor (BK1 a BK9) e as 15 rotas de dados do painel (RD1 a RD16, migrations V11 a V14): implementadas e commitadas. Gates verdes (último registro: 1811+ testes, build PASS).
- **Nada rodou em PostgreSQL, PostGIS, pgvector nem S3 real.** Todo fato de banco é `RT`. Na RD14 um bug de bloco de texto deixou quatro consultas com SQL inválido enquanto todos os testes passavam: a suíte de unidade não prova as consultas.
- Existe infra local (`docker-compose.yml` com banco próprio e MinIO); o matching depende da Voyage (`VOYAGE_API_KEY`).
- Docs desatualizados: `docs/PROJECT_CONTEXT.md` do backend ainda descreve V1..V7, dois controllers e "sessão não funciona".

**Painel web** (Next.js, `master`, **sem remoto configurado**)
- Login do servidor (PW1 a PW5), WD0 (contrato ressincronizado) e WD1 (adaptador HTTP de leitura): commitados.
- WD2 (adaptador de foto): em correção pós-revisão, **não commitada** (6 arquivos modificados e 5 novos no working tree).
- WD3 a WD7 pendentes. O painel ainda roda só em modo demo: WD7 liga o modo `api`.
- Nada rodou contra o backend real, o Google ou a Vercel. `docs/PROJECT_CONTEXT.md` desatualizado (diz que as rotas de dados são "propostas").

**App Flutter** (`main`, **17 commits à frente do remoto, sem push**)
- Integração T0 a T18 commitada (`3d8cd4c`): cliente HTTP, sessão, envio multipart, leituras, consulta, conta, vínculo Google com o adaptador `google_sign_in`.
- Não commitados: `docs/DEPENDENCIES.md` e as duas specs de backend (11-23, 11-24).
- Nada rodou em emulador, aparelho nem contra o backend real. `DEVICE_CHECKLIST.md`: nenhum item executado.
- Falta a config nativa do Google: no iOS não há `GIDClientID` nem URL scheme; no Android, o `applicationId` ainda é `com.example.repara`, o que impede o cliente OAuth Android.
- Redesign, fases B a E: **superadas** pela spec de integração na parte de API (1 a 5 fotos, Meus registros, consulta, Google e API real já existem). Restam só peças de UX: tela de resultado por status, minimapa, compartilhar e "Também vi este problema" (**UNKNOWN** se ainda são desejadas).

## 2. Tarefas pendentes

Modelo segue o `core-planning`: S → haiku, M → sonnet, L → sonnet com `security-reviewer` em opus. Bloqueio: **D** = decisão do dono, **C** = credencial ou provisionamento, **A** = aparelho, **Ap** = aprovação (dependência, migration ou auth).

### Backend
| ID | Tarefa | Tam. | Modelo | Depende de | Bloqueado por |
|---|---|---|---|---|---|
| BE-0 | **Validação em banco real.** `docker compose` (PostGIS + pgvector + MinIO) e Flyway V1 a V14 de banco vazio, depois sobre um banco com dados (dump ou carga sintética). Roteiro de fumaça de todas as rotas do cidadão e `/gestor/**`: consultas nativas, JSON de datas, upload e leitura de foto no S3, corrida painel × matching na mesma categoria, `lock_timeout` → 503, reprocessar até voltar a `EM_REVISAO`, unir e consultar pelo código da absorvida. Registrar o resultado e tirar o `RT` só do que rodou | L | sonnet (execução) + opus (revisão) | — | C: `VOYAGE_API_KEY` só para o matching; o resto roda sem ela. Docker na máquina |
| BE-1 | Corrigir o que a BE-0 achar (uma tarefa por defeito, com teste de regressão) | UNKNOWN | sonnet | BE-0 | — |
| BE-2 | Matching com conjunto de referência limitado e `statement_timeout` (A-6, Medium de segurança adiado da RD9) | M | sonnet + opus sec | BE-0 | D: aprovar a mudança de comportamento |
| BE-3 | Endurecimento de deploy: tamanho do pool do banco acima de 7 (A-8), perfil de produção com `logServerErrorDetail=false` (RD7), roteiro da V14 sem `CONCURRENTLY` em horário de pouco uso | S | haiku | BE-0 | — |
| BE-4 | Pendências da união (RD15): registrar quais ocorrências se moveram, efeito no cidadão da absorvida, cadeias de união | M–L | sonnet + opus sec | BE-0 | D (seção 3, itens 2 e 3); Ap se pedir migration |
| BE-5 | Índice único em `numero_protocolo` (hoje é lock consultivo + consulta, A-5) | S | haiku | BE-0 | Ap: migration (opcional) |
| BE-6 | **Exclusão de conta** do cidadão: rota, revogação das sessões vinculadas e destino dos relatos (nunca voltar a anônimo; regra do plano de gap) | L | sonnet + opus sec | BE-0 | D: regra de produto e LGPD; Ap: provável migration |
| BE-7 | T14b: levar à conta os relatos feitos antes do vínculo (`ocorrencia.sessao_id` + as 6 restrições de segurança do plano de gap) | L | sonnet + opus sec | BE-0 | D + Ap: migration |
| BE-8 | Etapa 9: B9 endereço por geocodificação reversa, B10 relatos independentes, B13 "pessoas acompanham" | L | sonnet | BE-0 | D: provedor, custo, LGPD (Q6: "fica para o final") |
| BE-9 | Proxy de tiles e geocodificação (T15/T16 do plano de gap), para tirar a chave MapTiler do APK | M | sonnet | — | D: provedor de produção (Q2 do app) |
| BE-10 | Restringir o login do servidor a um domínio Workspace (`hd`) ou exigir 2FA (Q19) | S | sonnet + opus sec | — | D: Q19 |
| BE-11 | Atualizar o `docs/PROJECT_CONTEXT.md` do backend (está defasado) | S | haiku | — | — |

### Frontend web (painel)
| ID | Tarefa | Tam. | Modelo | Depende de | Bloqueado por |
|---|---|---|---|---|---|
| WD2 | Fechar a correção do adaptador de foto (trata o 503 com `Retry-After` e espaça as miniaturas), revisão do diff e commit | L (em curso) | sonnet + opus sec | WD1 | — (outro agente trabalhando) |
| WD-A16 | Rota de foto sem a conferência `GET /gestor/me` por foto, em modo `api` (A-16). Muda o fluxo de autenticação: precisa de ADR | M | sonnet + opus sec | WD2 | Ap: dono (auth) |
| WD3 | Situação: porta com `motivo`, novos códigos (`TRANSICAO_INVALIDA`, `PROTOCOLO_DEFINIDO`, 409 com `campo` `numeroProtocolo`), reabrir com motivo de uma linha, protocolo só leitura depois de definido | M | sonnet | WD1 | — |
| WD4 | Revisão: porta paginada (`candidatas` é contagem), `rodada`, `NOVA_DEMANDA`/`REPROCESSAR`, 400 em `demandaId` = "recarregue" (A-10), `DEMANDA_ENCERRADA` | M | sonnet | WD1 | — |
| WD5 | Separar e categoria: corpo com `demandaId` + `versao` (A-9), `OCORRENCIA_UNICA`, `DEMANDA_ENCERRADA`, `reavaliacao` | M | sonnet | WD1 | — |
| WD6 | Unir: `versaoOrigem`, ação só para `ADMINISTRADOR`, `unioes` no detalhe, aviso de que é irreversível | M | sonnet | WD1 | D: resultado da seção 3, item 2, se mudar a regra |
| WD7 | Ligar o modo `api` em `criarPainel` (login, admin e repositório) e tirar `AdaptadorIndisponivelError` do caminho real | M | sonnet + opus sec | WD2 a WD6, WD-A16 | Ap: WD-A16 |
| WD8 | Ponta a ponta: painel em modo `api` contra o backend local (login real, fila, foto, todas as mutações) | M | sonnet | WD7, BE-0 | C: cliente OAuth do painel (Q18) |
| WD9 | Atualizar `docs/PROJECT_CONTEXT.md` do painel (rotas não são mais propostas; estado WD*) | S | haiku | WD7 | — |

### Mobile (app Flutter)
| ID | Tarefa | Tam. | Modelo | Depende de | Bloqueado por |
|---|---|---|---|---|---|
| MB-0 | `contract-auditor` ressincroniza o `docs/API_CONTRACT.md` do app com o BC. Efeitos do painel no cidadão: `statusOcorrencia` pode voltar a `PROCESSANDO`/`RECEBIDA`, a ocorrência pode trocar de demanda, status repetido na linha do tempo após reabertura, `REJEITADA` volta a aparecer se reaberta. Conferir se `etapas_acompanhamento.dart` aguenta isso (**UNKNOWN**) | S–M | sonnet | — | — |
| MB-1 | Ajustes no acompanhamento que a MB-0 apontar | S–M | haiku/sonnet | MB-0 | — |
| MB-2 | Emulador contra o backend local (seção do DEVICE_CHECKLIST): sessão, envio de 5 fotos, consulta, paginação, logout | M | sonnet | BE-0 | A: emulador Android |
| MB-3 | Aparelho físico: câmera, GPS, permissões, tiles no APK de release, secure storage, release recusando `http`, `integration_test` | M | — (humano + qa) | MB-2 | A: aparelho; iOS exige Mac/Xcode |
| MB-4 | `applicationId` definitivo (Android e bundle id iOS) | S | haiku | — | D: nome do pacote |
| MB-5 | Config nativa do Google (T18): cliente Android (pacote + SHA-1), `GIDClientID` e URL scheme no iOS; vínculo real em aparelho | M | sonnet + opus sec | MB-4 | C: clientes OAuth do app; A: aparelho |
| MB-6 | Q5: pular a tela Entrar quando já há sessão guardada (padrão da spec: sim) | M | sonnet | — | — |
| MB-7 | Tela "Excluir conta" | M | sonnet | BE-6 | D (com a BE-6) |
| MB-8 | Habilitar "Levar os registros anteriores" | M | sonnet | BE-7 | D (com a BE-7) |
| MB-9 | MapTiler: logo e links de atribuição clicáveis, conferir `streets-v2` com pedido real, cota e alertas da chave | S–M | sonnet | — | Ap: dependência de link (`url_launcher`); C: chave de produção |
| MB-10 | Sobras do redesign (resultado por status, minimapa, compartilhar com `share_plus`, aviso de dados enviados à Voyage) | M cada | sonnet | — | D: quais ainda valem; Ap: `share_plus` |
| MB-11 | R-12: quem nega a localização não consegue registrar ("escolher no mapa") | M | sonnet | — | D: produto |
| MB-12 | Atualizar `PROJECT_CONTEXT.md` (T18 consta "em andamento", mas está commitado; falta só a config nativa) | S | haiku | — | — |

## 3. Decisões do dono
| # | Decisão | Recomendação | Bloqueia |
|---|---|---|---|
| 1 | **A-16**: rota de foto sem conferência de sessão por foto | Aprovar com ADR: o BFF já valida a sessão na página. O paliativo (espaçar miniaturas) deixa a página lenta | WD-A16 → WD7 |
| 2 | **União (RD15):** o cidadão da absorvida pode ver a situação regredir ou perder o protocolo | Recusar a união quando a absorvida tem protocolo ou está mais avançada que a sobrevivente (sem migration). Alternativa: a sobrevivente herda o protocolo (revê A-12) | BE-4, WD6 |
| 3 | **União sem volta** e sem registro das ocorrências movidas; cadeias somem do painel | Aceitar por ora (só admin, auditoria existe); registrar as ocorrências movidas só se precisar desfazer | BE-4 |
| 4 | Confirmar A-12 (protocolo da absorvida continua ocupado) e A-15 (busca privilegia privacidade) | Confirmar as duas | nada, só fecha pendência |
| 5 | A-6: limitar o matching e definir `statement_timeout` | Aprovar como tarefa própria antes do deploy | BE-2 |
| 6 | **Exclusão de conta** (LGPD; a Google Play exige exclusão para apps que criam conta) | Fazer antes de publicar o app com login Google; relatos ficam anonimizados de forma irreversível, nunca voltam ao aparelho | BE-6, MB-7, publicação |
| 7 | T14b (levar relatos anteriores à conta) | Adiar para depois do lançamento; o botão segue desabilitado | BE-7, MB-8 |
| 8 | `applicationId` definitivo | Decidir já (ex.: domínio do projeto invertido) | MB-4, MB-5, release |
| 9 | Q19: `hd` do Workspace ou 2FA para servidores | Restringir ao domínio Workspace do órgão, se existir | BE-10 |
| 10 | Testcontainers (D1/Q5, adiado) | Reabrir depois da BE-0: o bug de bloco de texto mostrou que a unidade não prova SQL | proteção contra regressão |
| 11 | Índice único do protocolo (migration) | Baixa prioridade; fazer junto do próximo pacote de migrations | BE-5 |
| 12 | Provedor de mapa e geocodificação de produção (Q2) e proxy | MapTiler com chave dedicada e cota; proxy só se a cota vazar | BE-9, MB-9, release |
| 13 | Sobras do redesign e aviso de privacidade (Voyage, QN2) | Aviso de privacidade: sim, antes do lançamento. O resto: escolher só o que for usado | MB-10 |
| 14 | Retenção da auditoria (Q1, 5 anos) | Confirmar com o jurídico | nada (configurável) |
| 15 | `lib/main.dart` foi resetado para o HEAD durante o redesign (PROJECT_CONTEXT do app) | Conferir se alguma mudança sua se perdeu | — |

## 4. Ações que só você pode fazer
- **Push / backup:** backend (56 commits só locais), app (17 commits só locais). O painel **não tem remoto**: criar o repositório e fazer o push. Hoje há risco real de perder trabalho.
- **Autorizar commits:** docs pendentes do app (`DEPENDENCIES.md`, specs 11-23 e 11-24, este plano) e a WD2 quando passar na revisão.
- **Provisionar clientes OAuth no Google Cloud:**
  - painel: Web, com URIs de retorno da Vercel (produção e preview) e o secret (Q18);
  - app: Web (`GOOGLE_CLIENT_ID` do backend e do app), Android (pacote final + SHA-1) e iOS.
- **Segredos e variáveis (BK10):**
  - backend: `SECURITY_JWT_SECRET`, `VOYAGE_API_KEY`, `ARMAZENAMENTO_*`, `GOOGLE_CLIENT_ID`, `GESTOR_GOOGLE_CLIENT_ID`, `REPARA_PAINEL_CHAVES`, `REPARA_GESTOR_ADMINS_INICIAIS`, `REPARA_GESTOR_AUDITORIA_CHAVE_IP`;
  - painel: `PAINEL_CHAVE_IP`/`PAINEL_IP_CLIENTE` e o secret OAuth;
  - app: `MAP_TILE_KEY`.
- **Infra e deploy:** PostgreSQL com PostGIS e pgvector, armazenamento S3, host do backend (URL, TLS, se há proxy com `X-Forwarded-For`), deploy na Vercel, assinatura do APK/IPA e publicação.
- **Aparelhos:** Android físico (MB-3, MB-5). iOS precisa de Mac com Xcode.
- **Dependências a aprovar (se quiser as tarefas):** `url_launcher` (MB-9), `share_plus` (MB-10), Testcontainers (decisão 10).
- **Migrations a aprovar:** BE-4 (se houver registro da união), BE-5, BE-6, BE-7.
- **Para a BE-0:** Docker funcionando na máquina e a `VOYAGE_API_KEY` local.

## 5. Ordem recomendada
**Fase 0. Arrumar a casa (curta):** fechar e commitar a WD2; commitar os docs do app; push dos dois repos; criar o remoto do painel. Tomar as decisões 1, 2, 5 e 8.

**Fase 1. Validação em banco real (concordo que vem primeiro):** BE-0, depois BE-1. Em paralelo, MB-0 e MB-1 (só documentação e lógica, sem banco). Assim que o backend local estiver estável, MB-2 no emulador. Motivo: 14 migrations e dezenas de consultas nativas nunca rodaram; tudo o que vier depois (painel em modo `api`, app real) depende disso, e um defeito de esquema achado tarde custa uma migration nova em banco com dados.

**Fase 2. Painel completo:** WD3 a WD6 (podem andar em paralelo depois da WD1; não dependem da BE-0), WD-A16, WD7, WD8 (precisa do cliente OAuth do painel) e WD9. BE-2 e BE-3 em paralelo.

**Fase 3. Pré-lançamento:**
- app: MB-4, MB-5, MB-6, MB-3 (aparelho), MB-9, aviso de privacidade (MB-10 parcial);
- backend: BE-6 com MB-7 (exclusão de conta), BE-4 conforme a decisão 2, BE-10, BE-11, MB-12;
- deploy (BK10) e publicação.

**Fase 4. Depois do lançamento:** BE-7 com MB-8 (T14b), BE-8 (etapa 9), BE-9, BE-5, MB-11, o resto das sobras do redesign e Testcontainers.

### Riscos principais
- **Banco real nunca exercitado:** a V13 faz `DROP/ADD` de unicidades e a V14 trava a tabela `demanda`. O CHECK de reabertura da V12 pode falhar em linhas editadas à mão. Testar num dump antes de qualquer banco persistente.
- **Classe de bug invisível aos testes:** SQL montado por concatenação ou bloco de texto. Sem Testcontainers, só a BE-0 e os roteiros manuais pegam.
- **Trabalho só local:** 73 commits sem push e um repositório sem remoto.
- **Matching:** depende da Voyage (cota, custo, LGPD) e segura travas sem limite de tempo (A-6). Com isso, o painel pode responder 503 em categoria movimentada.
- **Limitadores em memória:** valem para uma instância só e zeram no restart. Escalar horizontalmente exige outro desenho.
- **Fotos:** teto de 8 simultâneas no servidor e 300/min por sessão; uma foto recodificada acima de 16 MiB dá 500 no painel (limitação aceita).
- **App:** chave MapTiler extraível do APK; `com.example.repara` trava o OAuth Android; nada verificado em aparelho; limitação M4 da sessão aceita (ADR-007).
- **Docs defasados:** `PROJECT_CONTEXT` do backend, do painel e do app, e o `API_CONTRACT` do app frente ao BC. Agentes futuros podem planejar em cima de fatos velhos (BE-11, WD9, MB-0, MB-12).
