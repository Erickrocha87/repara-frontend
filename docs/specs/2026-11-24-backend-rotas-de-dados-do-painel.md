---
title: Rotas de dados do painel do gestor no backend (T15): fila, detalhe, fotos, situação, revisão, separar/categoria, unir
status: draft
approved-by:
level: L
created: 2026-11-24
areas: [backend (repo C:\repara\backend\repara-backend), web-painel (repo C:\repara\frontend\repara-web)]
---
# Rotas de dados do painel no backend (T15)

## Summary
O login do servidor já existe no backend (spec `2026-11-23-backend-login-servidor-limite-e-revogacao.md`, V10), mas **nenhuma rota de dados do painel**: todo o resto de `/gestor/**` cai em `denyAll` (`J:config/SecurityConfig#securityFilterChain`). Esta spec desenha as 13 rotas que faltam (mapa de `W:docs/BACKEND_ROTAS_NECESSARIAS.md`), as 4 migrations que elas exigem, os locks contra o matching e as tarefas por etapa (0 a 9), incorporando as decisões do dono de 2026-11-24 (seção "Decisões do dono"). Tudo aqui é **PROPOSTA**: nenhuma rota existe e nada foi rodado em PostgreSQL (`RT`).

> **Aprovação pendente.** Cada migration (H1 a H4) e cada mudança de contrato público (H5) precisa de **aprovação explícita do dono** antes de implementar. Esta spec fica `draft` com `approved-by` vazio. A mudança de tabela da revisão foi aprovada em princípio pelo dono em 2026-11-24, mas o DDL abaixo (H3) ainda precisa do seu "ok".

**Fontes.** **BC** = `C:\repara\backend\repara-backend\docs\API_CONTRACT.md`. **J:** = `src/main/java/com/repara/`, **R:** = `src/main/resources/` do backend (lidos em 2026-11-24). **W:** = `C:\repara\frontend\repara-web\`. **SP** = spec `2026-11-22-painel-gestor-web.md`. **SL** = spec `2026-11-23-backend-login-servidor-limite-e-revogacao.md`.

## Complexity
| Logic | Blast radius | Novelty | Sensitivity | Ambiguity | Verification | Total | Level |
|---|---|---|---|---|---|---|---|
| 2 | 2 | 1 | 2 | 1 | 2 | 10 | L |

- Logic 2: compare-and-set de versão, locks ordenados contra o matching assíncrono, máquina de estados da demanda, rodadas de matching, união atômica.
- Blast 2: 4 migrations em banco persistente, rotas públicas mudam de comportamento (demandas unidas, status além de `ABERTA`), contrato novo back↔painel.
- Novelty 1: adapta padrões existentes (`PoliticasLimite`, `GestorAdminResource`, advisory lock do `MatchingService`, filtros de corpo).
- Sensitivity 2: autorização por papel e por recurso (fotos), dados pessoais de cidadãos (descrição, fotos), auditoria, migrations.
- Ambiguity 1: as decisões de produto principais foram dadas; restam perguntas não bloqueantes (cobertas por suposições).
- Verification 2: concorrência, PostGIS e o fluxo painel→backend só se provam com PostgreSQL real (o backend não tem Testcontainers).

## Fatos usados (A)
- **Esquema:** `demanda` sem versão; `ck_demanda_status` com 4 valores; `ck_demanda_encerrado_em` (encerrado_em ⇔ terminal); `numero_protocolo varchar(50)` (`R:db/migration/V3`). `ocorrencia.demanda_id` com `ck_ocorrencia_demanda` (demanda ⇔ `ASSOCIADA|NOVA_DEMANDA`); `usuario_id` nulo = anônimo (V3). `score.uq_score_par` e `matching_ocorrencia.uq_matching_par` (um par avaliado uma vez); `revisao_matching.matching_ocorrencia_id NOT NULL UNIQUE`, `decisao ASSOCIAR|NAO_ASSOCIAR`; `historico_status_demanda.gestor_id` nulo = sistema (V4). Índice parcial `idx_demanda_categoria_ativa` (V5). Última migration: `V10__login_gestor_google.sql`. `spring.jpa.hibernate.ddl-auto: validate` (`R:application.yaml`): entidades e colunas precisam bater.
- **Matching:** `J:matching/MatchingService#processarOcorrencia` roda em `READ_COMMITTED`, exige `PROCESSANDO` + embedding, toma `pg_advisory_xact_lock(TRAVA_MATCHING_NAMESPACE, categoria_id)` antes da consulta de candidatas (`J:repository/DemandaRepository#travarCategoriaParaMatching`) e nunca altera a linha da demanda ao associar. Candidatas = mesma categoria, `ABERTA|EM_ANDAMENTO`, dentro do raio (`DemandaRepository#buscarDemandasCandidatas`). `J:service/ScoreService#gerarScore` insere um `score` por candidata (falharia em `uq_score_par` numa segunda avaliação do mesmo par). `EM_REVISAO` nasce por decisão `REVISAR`, empate ambíguo (`J:matching/MotorDecisao#decidir`) ou desistência do varredor sem candidata (`J:repository/OcorrenciaRepository#encaminharParaRevisaoPorFalhas`).
- **Reprocessamento disponível:** o varredor processa `RECEBIDA` (gera embeddings) e `PROCESSANDO` com embedding (só matching), ambos com `atualizado_em` mais velho que 2 min (`J:service/VarredorEmbedding#executar`). Disparo imediato existe só no recebimento (`J:event/OcorrenciaRecebidaListener`, after-commit + `@Async`).
- **Gestor:** `GestorPrincipal(gestorId, sessaoId, papel, nome)`; autoridades `SERVIDOR_PUBLICO` e `ADMINISTRADOR` (o admin tem as duas, SL A2); limite por sessão como `PoliticasLimite#exigirGestorAdmin` (60/min, chave `sid`); `ErrorCode` só aditivo; `ViolacaoUnica` para traduzir 23505.
- **Painel:** portas em `W:src/server/painel/portas.ts`, tipos em `dominio.ts` (`versao: string`, `ImagemRef.id: string`, `DecisaoRevisao` `ASSOCIAR|NAO_ASSOCIAR`); requisitos 1 a 15 do adaptador em `W:src/server/painel/README.md`; `ID_FOTO = /^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$/` e `MAX_BYTES_FOTO = 16 MiB` (`W:src/server/painel/fotos.ts`).

## Decisões do dono (2026-11-24, tratadas como fatos)
D1 transições: o servidor abre e fecha (`EM_ANDAMENTO`, `RESOLVIDA`, `REJEITADA`); reabrir encerrada é permitido com motivo obrigatório (coluna nova no histórico); protocolo é texto livre de 1 a 50 caracteres, um por demanda, imutável depois de definido, visível ao cidadão. D2 revisão: `EM_REVISAO` pode ser reprocessada; a decisão é gravada **por ocorrência** (`ASSOCIAR|NOVA_DEMANDA|REPROCESSAR`, demanda anulável, quem, quando); `ASSOCIAR` só aceita candidatas listadas. D3 `versao` só sobe em alteração manual; o matching automático não sobe. D4 unir: a demanda aberta pelo servidor sobrevive; só `ADMINISTRADOR`; só entre abertas; protocolo da absorvida vai para o histórico; quem acompanha a absorvida passa a ver a sobrevivente; absorvida marcada "unida", nunca apagada. D5 corrigir categoria: 1 ocorrência = muda a categoria da demanda; N = a ocorrência sai e volta ao matching. D6 privacidade: nome de servidores sim, identidade do cidadão nunca (só `identificada`); código de rastreio inteiro. D7 auditoria de ações em tabela nova. D8 busca por código só acha demandas (404 uniforme sem demanda). D9 B9 (endereço) fica para a etapa final. D10 limite padrão 60/min por sessão, mutações mais estritas. D11 só `unir` é de `ADMINISTRADOR`; nada é apagado. D12 foto: teto de 16 MiB no painel. D13 infra de produção fora de escopo.

## Acceptance criteria
**Fundação (etapa 1)**
- **AC-1** (autorização): cada rota nova tem matcher de método e caminho exatos antes do `denyAll`. `candidatas-uniao` e `unir` exigem `ADMINISTRADOR`; as demais, `SERVIDOR_PUBLICO`. Sem token = 401; token de dispositivo = 403; `SERVIDOR_PUBLICO` em `unir` = 403; `HEAD`/`OPTIONS` continuam negados. Toda resposta com dado traz `Cache-Control: no-store`. Teste de matriz no molde de `SecurityChainSliceTest`.
- **AC-2** (limites, chave `sid`, constantes no código como em `PoliticasLimite`): cada rota de leitura tem 60/min por sessão, com contador próprio. Exceções: `por-codigo` 30/min, fotos 300/min. As mutações (`situacao`, `separar`, `categoria`, decisão de revisão, `unir`) dividem um balde de 20/min; `unir` tem ainda 10/min próprio. Estourou = `429 LIMITE_EXCEDIDO` com `Retry-After` e `no-store`.
- **AC-3** (corpo): os `POST` de dados de `/gestor/**` aceitam só `application/json` (senão 415) com `Content-Length` declarado ≤ 4096 bytes (senão `413 CORPO_MUITO_GRANDE`), via um filtro depois do bearer (padrão `LimiteCorpoConsultaFilter`).
- **AC-4** (códigos novos, só aditivos em `ErrorCode` + `messages.properties`): `TRANSICAO_INVALIDA` (422), `PROTOCOLO_DEFINIDO` (409), `DEMANDA_ENCERRADA` (409), `OCORRENCIA_UNICA` (409). `CONFLITO` (409) fica para versão desatualizada, revisão já decidida, rodada vencida e categoria trocada durante o lock. Nenhuma resposta ecoa valor enviado.
- **AC-5** (privacidade): nenhuma resposta de `/gestor/**` contém `usuario_id`, nome, e-mail, `dispositivo_id`, latitude/longitude, embeddings, `chave_armazenamento`, chave de idempotência ou IP. O autor é só `identificada: boolean`. Nenhum log contém descrição, código de rastreio, protocolo, motivo, `q` ou nome. Teste com sentinelas nos logs capturados.

**Leitura da fila (etapa 2)**
- **AC-6**: `GET /gestor/contadores` → `200 {demandasNaoEncerradas, revisoes}`: demandas `ABERTA|EM_ANDAMENTO` não unidas e ocorrências `EM_REVISAO`.
- **AC-7**: `GET /gestor/categorias` → `200 [{id, codigo, nome}]`, ordenado como `GET /categorias`. A rota do cidadão não muda.
- **AC-8**: `GET /gestor/demandas?aba=abertas|encerradas&status=&categoriaId=&q=&pagina=&tamanho=` → `200 {itens: [DemandaResumo], total, totaisPorAba: {abertas, encerradas}}`.
  - `aba` obrigatória. `status` precisa pertencer à aba. `pagina` ≥ 1, `tamanho` de 1 a 100 (padrão 50), deslocamento ≤ 10 000. `q` tem até 100 pontos de código e nenhum caractere de controle. Violação: `400 VALIDACAO_FALHOU` com o `campo`.
  - `q` é parâmetro vinculado: dígitos casam com o `id` exato; os demais casam com `numero_protocolo` por `ILIKE` com `%`, `_` e `\` escapados (`ESCAPE '\'`).
  - Ordem nas abertas: `relatos DESC, criado_em ASC, id ASC`. Nas encerradas: `encerrado_em DESC, id DESC`. `relatos` = `COUNT(*)` das ocorrências (B10 aberto).
  - `totaisPorAba` aplica `categoriaId` e `q`, mas não `status`. Demandas unidas nunca aparecem.
  - `DemandaResumo` = `{id, categoria{id,codigo,nome}, status, relatos, criadoEm, atualizadoEm, encerradoEm?, numeroProtocolo?}`, com campos nulos omitidos, sem coordenadas, endereço ou bairro.
- **AC-9**: `POST /gestor/demandas/por-codigo {codigo}` (≤ 64 caracteres) normaliza com `CodigoRastreioNormalizador` e responde `200 {id}` com a demanda da ocorrência. Código desconhecido, malformado ou de ocorrência sem demanda (`RECEBIDA|PROCESSANDO|EM_REVISAO`) dá **o mesmo** `404 RECURSO_NAO_ENCONTRADO` (teste byte a byte).

**Detalhe e ocorrências (etapa 3)**
- **AC-10** (H1): `demanda.versao` começa em 0 e só sobe por mutação manual do painel (D3). O matching automático não muda `versao` (teste: associar não altera). O matching grava `origem_vinculo = 'AUTOMATICA'` ao associar ou criar.
- **AC-11**: `GET /gestor/demandas/{id}` (`id` `[1-9][0-9]{0,18}`, senão 400) → `200 DemandaDetalhe`.
  - Campos: `DemandaResumo` + `versao` (inteiro), `raioAgrupamentoMetros` (de `categoria.raio_matching_metros`), `totalOcorrencias`, `transicoesPermitidas`, `historico` e `unioes`.
  - `historico` = `[{status, statusAnterior?, em, gestorNome?, motivo?}]`, do mais antigo ao mais novo. `unioes` = `[{demandaId, numeroProtocolo?, em, gestorNome}]` das demandas absorvidas por esta.
  - Id desconhecido e demanda unida dão o mesmo 404. `REJEITADA` aparece (o painel vê encerradas).
- **AC-12**: `GET /gestor/demandas/{id}/ocorrencias?pagina=&tamanho=` (`tamanho` de 1 a 100, padrão 10; requisito 9 do README) → `200 {itens, total}`, em `criado_em DESC, id DESC`.
  - Item: `{id, criadoEm, descricao, precisaoGps?, distanciaMetros, identificada, origem, revisadaPor?, imagens: [{id}]}`.
  - `distanciaMetros` = `ST_Distance` até a posição da demanda, arredondada para metro inteiro. `origem` vem de `origem_vinculo` (`AUTOMATICA|REVISAO|MANUAL`). `revisadaPor` é o nome do servidor da decisão de revisão que ligou a ocorrência.

**Fotos (etapa 4)**
- **AC-13**: `GET /gestor/imagens/{id}` (`id` `[1-9][0-9]{0,18}`) responde só os bytes de `ArmazenamentoImagem#ler`, com `Content-Type` igual a `imagem.tipo_conteudo` **somente** se for `image/jpeg` ou `image/png`, mais `Content-Length`, `Cache-Control: private, no-store`, `X-Content-Type-Options: nosniff` e `Content-Disposition: inline`. Nunca há redirect nem URL pré-assinada.
  - Autorização por recurso: a imagem precisa pertencer a uma ocorrência visível no painel (`ASSOCIADA|NOVA_DEMANDA` em demanda não unida, ou `EM_REVISAO`). Desconhecida ou não visível = o mesmo 404, sem corpo de bytes.
  - `tamanho_bytes` acima de 16 MiB = `500 ERRO_INTERNO`, com log só do id. Tipo fora da lista também é `500`.

**Situação e auditoria (etapa 5)**
- **AC-14** (transições, D1): `ABERTA` → `EM_ANDAMENTO|RESOLVIDA|REJEITADA`; `EM_ANDAMENTO` → `RESOLVIDA|REJEITADA`; `RESOLVIDA|REJEITADA` → `ABERTA|EM_ANDAMENTO` (reabertura). Qualquer outra (incluindo mesma situação, `EM_ANDAMENTO→ABERTA` e `RESOLVIDA↔REJEITADA`) = `422 TRANSICAO_INVALIDA`. `transicoesPermitidas` usa a mesma tabela (uma classe só, `RegrasTransicao`).
- **AC-15** (protocolo): `numeroProtocolo` é aparado, tem de 1 a 50 **pontos de código** (`codePointCount`, nunca `@Size`) e nenhum caractere de controle ou formatação. É obrigatório ao entrar em `EM_ANDAMENTO` se a demanda ainda não tem um, e aceito em qualquer transição enquanto for nulo. Valor diferente do já definido = `409 PROTOCOLO_DEFINIDO`; valor igual é ignorado.
- **AC-16** (reabertura, H2): `motivo` (1 a 500 pontos de código, aparado) é obrigatório quando sai de terminal (senão `400 VALIDACAO_FALHOU`, campo `motivo`) e proibido nos outros casos. Fica em `historico_status_demanda.motivo`, só nas rotas de gestor, nunca nas públicas nem em log.
- **AC-17**: `POST /gestor/demandas/{id}/situacao {status, versao, numeroProtocolo?, motivo?}` roda numa transação com o protocolo de locks (AC-28). A `versao` diferente da atual = `409 CONFLITO`, sem escrita. No sucesso:
  - `status` e `versao+1` são gravados;
  - `encerrado_em = agora` ao encerrar, ou nulo ao reabrir (CHECK V3);
  - entra uma linha de histórico com `gestor_id` e `status_anterior`;
  - entra a auditoria;
  - a resposta é `200 DemandaDetalhe`.
- **AC-18** (H2): toda mutação grava uma linha em `registro_acao_gestor` na mesma transação (falha no insert = rollback da ação). A linha leva quem fez, a sessão, a ação, os alvos e os valores enumerados, sem texto livre nem dado de cidadão. Uma purga diária apaga as linhas mais velhas que `repara.gestor.auditoria.acoes-retencao` (padrão proposto `P5Y`, Q1).

**Revisão (etapa 6)**
- **AC-19** (H3): `ocorrencia.rodada_matching` começa em 1. `score` e `matching_ocorrencia` gravam a `rodada`, e a unicidade vira `(ocorrencia, demanda, rodada)`. Reprocessar ou reavaliar incrementa a rodada, e o matching nunca viola unicidade (teste: avaliar o mesmo par em duas rodadas).
- **AC-20**: `GET /gestor/revisoes?pagina=&tamanho=` (1 a 100, padrão 50, `criado_em ASC, id ASC`) → `{itens: [{ocorrenciaId, codigoRastreio, categoria, criadoEm, candidatas}], total}`.
  - `GET /gestor/revisoes/{ocorrenciaId}` → `{ocorrencia: {id, codigoRastreio, categoria, criadoEm, descricao, precisaoGps?, identificada, imagens}, rodada, candidatas: [...]}`. Cada candidata: `{demanda: DemandaResumo + versao, scoreLocalizacao, scoreImagem?, scoreDescricao?, scoreFinal, distanciaMetros, raioMetros, imagens (até 6, mais recentes)}`.
  - As candidatas são só as da rodada atual, por `scoreFinal DESC`, sem as unidas e com as encerradas (`status` visível). Ocorrência fora de `EM_REVISAO` = 404.
- **AC-21**: `POST /gestor/revisoes/{ocorrenciaId} {decisao, demandaId?, rodada}`. Ocorrência fora de `EM_REVISAO` ou `rodada` diferente = `409 CONFLITO`, sem escrita.
  - `ASSOCIAR` exige um `demandaId` entre as candidatas listadas da rodada (senão `400 VALIDACAO_FALHOU`, campo `demandaId`). Candidata encerrada = `409 DEMANDA_ENCERRADA` (requisito 15), sem escrita, e o item fica na fila. No sucesso, a ocorrência vira `ASSOCIADA` com `origem_vinculo='REVISAO'` e a demanda leva `versao+1`.
  - `NOVA_DEMANDA` cria uma demanda `ABERTA` na posição da ocorrência, com histórico (`gestor_id`), e a ocorrência vira `NOVA_DEMANDA`/`REVISAO`. `ASSOCIAR` e `NOVA_DEMANDA` respondem `200 {demandaId}`.
  - A decisão vai para `decisao_revisao`; a unicidade `(ocorrencia, rodada)` é a guarda final (23505 = `409 CONFLITO`).
- **AC-22** (`REPROCESSAR`): grava a decisão (sem demanda), faz `rodada_matching+1` e põe a ocorrência em `PROCESSANDO` se tem embedding de texto, senão em `RECEBIDA`. Responde `202` sem corpo. Depois do commit, um evento assíncrono dispara o matching (ou os embeddings); o varredor cobre falhas. A ocorrência pode voltar a `EM_REVISAO` numa rodada nova e ser decidida de novo.

**Separar e corrigir categoria (etapa 7)**
- **AC-23**: `POST /gestor/ocorrencias/{id}/separar {versao}` (`versao` da demanda atual) → `201 {demandaNovaId}`. Cria uma demanda `ABERTA` na posição da ocorrência, com histórico (`gestor_id`). A ocorrência vira `NOVA_DEMANDA`/`MANUAL`, e a demanda antiga leva `versao+1`. Recusas: demanda encerrada = `409 DEMANDA_ENCERRADA`; ocorrência única = `409 OCORRENCIA_UNICA`; versão velha = `409 CONFLITO`; ocorrência sem demanda ou desconhecida = 404.
- **AC-24**: `POST /gestor/ocorrencias/{id}/categoria {categoriaId, versao}`. Categoria desconhecida ou igual à atual = `400 VALIDACAO_FALHOU` (campo `categoriaId`). Encerrada, versão velha e 404 como no AC-23. Os locks das duas categorias são tomados em ordem crescente.
  - **1 ocorrência:** muda a categoria da demanda e da ocorrência, faz `versao+1` e responde `200 {demandaId, reavaliacao: false}`.
  - **N ocorrências:** a ocorrência sai (`demanda_id` nulo), troca de categoria, faz `rodada_matching+1` e vai para `PROCESSANDO` ou `RECEBIDA` como no AC-22, tudo **num único UPDATE**, para respeitar `ck_ocorrencia_demanda`. A demanda antiga leva `versao+1`, e a resposta é `200 {reavaliacao: true}`. O matching dispara depois do commit.

**Unir (etapa 8)**
- **AC-25** (H4): uma demanda absorvida tem `unida_a_id`, `unida_em` e `unida_por_id` preenchidos e **mantém** status, protocolo e histórico. Ela fica excluída de: candidatas do matching, `GET /demandas`, `GET /demandas/{id}` (404 igual a desconhecida), fila, contadores, busca e candidatas de união. Testes de regressão nas rotas públicas.
- **AC-26**: `GET /gestor/demandas/{id}/candidatas-uniao?q=` → `200 [{demanda: DemandaResumo + versao, distanciaMetros}]`: até 20, mesma categoria, `ABERTA|EM_ANDAMENTO`, não unidas, diferentes de `id`, da mais próxima para a mais distante. `q` segue a regra do AC-8 (requisito 13; teste com `' OR 1=1 --`, `%`, `a&b=c`, `../x`).
- **AC-27**: `POST /gestor/demandas/{id}/unir {origemId, versao, versaoOrigem}`, só `ADMINISTRADOR`. Validações:
  - `origemId == id` ou categorias diferentes = `400` (campo `origemId`);
  - qualquer uma desconhecida ou unida = 404;
  - qualquer uma encerrada = `409 DEMANDA_ENCERRADA`;
  - qualquer versão velha = `409 CONFLITO`.

  Numa transação (AC-28), as ocorrências da origem passam para `id` com `origem_vinculo='MANUAL'`. A origem é marcada unida, as duas levam `versao+1`, e a auditoria é gravada. A resposta é `200 DemandaDetalhe` da sobrevivente. O cidadão que consulta um código da absorvida passa a ver status, protocolo e linha do tempo da sobrevivente (a ocorrência agora aponta para ela). O teste usa `POST /ocorrencia/consulta`.

**Concorrência (todas as mutações)**
- **AC-28**: uma transação `READ_COMMITTED` por mutação, nesta ordem:
  1. leitura sem lock das categorias envolvidas;
  2. `pg_advisory_xact_lock(TRAVA_MATCHING_NAMESPACE, categoria)` para cada categoria distinta, em ordem crescente;
  3. `SELECT … FOR UPDATE` das demandas, por id crescente;
  4. `SELECT … FOR UPDATE` das ocorrências, por id crescente;
  5. nova checagem de categoria (mudou = `409 CONFLITO`), `versao` e estados;
  6. escrita.

  `SET LOCAL lock_timeout = '5s'`; timeout = `503 SERVICO_INDISPONIVEL`. Qualquer erro = rollback total. Teste unitário da ordem (mock do repositório). Teste manual de corrida contra PostgreSQL: NOT RUN até existir banco.

## Design
**Por que essas escolhas**
- **Versão manual, não `@Version`:** o JPA subiria a versão em qualquer UPDATE da entidade, e D3 diz que só a ação manual sobe. Com o lock de linha já tomado, a comparação em Java seguida de `versao = versao + 1` é atômica. No fio vai um inteiro; o adaptador converte para a `string` do domínio.
- **Lock de categoria primeiro:** o matching só toma esse lock e associa sem travar a demanda. Tomar o mesmo lock serializa painel e matching por categoria (o matching não associa a uma demanda que está sendo encerrada ou unida), e a ordem fixa (categorias crescentes, depois linhas por id) evita deadlock. O painel só mexe em ocorrências `ASSOCIADA|NOVA_DEMANDA|EM_REVISAO`, nunca nas que o matching processa.
- **Rodadas em vez de apagar pares:** reprocessar reavalia as mesmas demandas. Apagar `score`/`matching_ocorrencia` perderia o rastro (D11), e pular pares já vistos esvaziaria a reavaliação. A rodada mantém a idempotência do worker por rodada e serve também para `decisao_revisao` (uma decisão por ocorrência e rodada).
- **Decisão por ocorrência (D2), tabela nova:** `revisao_matching` (V4) fica intacta e sem uso (legado; ninguém escreve nela, `RT`: nenhuma linha conhecida). Nada é removido.
- **"Aberta" para unir = `ABERTA` e `EM_ANDAMENTO`:** (1) D4 manda levar o protocolo da absorvida para o histórico, e protocolo só existe a partir de `EM_ANDAMENTO` ou depois de uma reabertura, então só `ABERTA` tornaria a regra quase vazia; (2) é a definição de "não encerrada" do painel (`STATUS_ABERTOS`, aba da fila) e das candidatas do matching; (3) duas equipes que abriram protocolos para o mesmo buraco são o caso real de duplicata. Encerradas ficam de fora (`DEMANDA_ENCERRADA`).
- **Marca de unida em colunas, não status novo:** um quinto status quebraria `ck_demanda_status`, `ck_historico_*` e o enum público. Com colunas, as rotas públicas só filtram `unida_a_id IS NULL`, sem mudar o formato do JSON. O "histórico" da união (protocolo da absorvida, quando, quem) sai de `demanda WHERE unida_a_id = :id` (campo `unioes` do AC-11), sem pôr linhas que não são de status em `historico_status_demanda`, o que mudaria a `linhaDoTempo` pública.
- **Origem MANUAL em coluna:** não é derivável hoje (SP B3). `origem_vinculo` registra quem fez a última ligação da ocorrência à demanda.
- **Fotos em bytes pelo backend:** atende os requisitos 1 a 8 do README (bearer do servidor, sem URL pré-assinada). O tamanho real das imagens recodificadas é UNKNOWN (D12); o teto de 16 MiB vale nos dois lados.
- **Alternativa descartada:** `If-Match`/ETag no lugar de `versao` no corpo. Rejeitada porque as Server Actions do painel já mandam a `versao` no corpo, e cabeçalho não acrescenta nada aqui.

**Migrations propostas** (números provisórios: a próxima livre no momento de implementar; a T14b do app também disputa a próxima. Cada uma só adiciona ou relaxa, no padrão da V10. Nenhuma tem dado pessoal.)
| # | Arquivo | Conteúdo |
|---|---|---|
| **H1** | `V11__painel_versao_origem.sql` (etapa 3) | `demanda ADD versao BIGINT NOT NULL DEFAULT 0`, `ck_demanda_versao CHECK (versao >= 0)`. `ocorrencia ADD origem_vinculo VARCHAR(20)`, `ck_ocorrencia_origem_vinculo CHECK (origem_vinculo IS NULL OR origem_vinculo IN ('AUTOMATICA','REVISAO','MANUAL'))`. Backfill: `UPDATE ocorrencia SET origem_vinculo='AUTOMATICA' WHERE demanda_id IS NOT NULL` (até hoje só o matching ligava ocorrências). |
| **H2** | `V12__painel_situacao_auditoria.sql` (etapa 5) | `historico_status_demanda ADD motivo VARCHAR(500)`, `ck_historico_motivo CHECK (motivo IS NULL OR char_length(motivo) BETWEEN 1 AND 500)`, `ck_historico_reabertura_motivo CHECK (NOT (status_anterior IN ('RESOLVIDA','REJEITADA') AND status_novo IN ('ABERTA','EM_ANDAMENTO')) OR motivo IS NOT NULL)`. Tabela `registro_acao_gestor` (detalhe abaixo) + `idx_registro_acao_gestor_em (em)` + `idx_registro_acao_gestor_demanda (demanda_id)`. |
| **H3** | `V13__painel_revisao_rodadas.sql` (etapa 6) | `ocorrencia ADD rodada_matching SMALLINT NOT NULL DEFAULT 1 CHECK (rodada_matching >= 1)`. `score ADD rodada SMALLINT NOT NULL DEFAULT 1`; `DROP CONSTRAINT uq_score_par`; `ADD CONSTRAINT uq_score_par_rodada UNIQUE (ocorrencia_id, demanda_id, rodada)`. `matching_ocorrencia ADD rodada SMALLINT NOT NULL DEFAULT 1`; `DROP CONSTRAINT uq_matching_par`; `ADD CONSTRAINT uq_matching_par_rodada UNIQUE (ocorrencia_id, demanda_candidata_id, rodada)`. Os índices novos começam por `ocorrencia_id`, então a nota da V5 continua valendo. Tabela `decisao_revisao` (detalhe abaixo). `revisao_matching` não muda. |
| **H4** | `V14__painel_uniao.sql` (etapa 8) | `demanda ADD unida_a_id BIGINT REFERENCES demanda(id)`, `ADD unida_em TIMESTAMPTZ`, `ADD unida_por_id BIGINT REFERENCES gestor(id)`. `ck_demanda_unida CHECK ((unida_a_id IS NULL) = (unida_em IS NULL) AND (unida_a_id IS NULL) = (unida_por_id IS NULL))`, `ck_demanda_unida_outra CHECK (unida_a_id IS NULL OR unida_a_id <> id)`. `idx_demanda_unida_a (unida_a_id) WHERE unida_a_id IS NOT NULL`. `idx_demanda_categoria_ativa` é recriado com `AND unida_a_id IS NULL` (DROP + CREATE do índice parcial, sem perda de dado). |

`registro_acao_gestor`:
- Colunas: `id BIGINT IDENTITY PK`, `acao VARCHAR(30) NOT NULL`, `em TIMESTAMPTZ NOT NULL`, `gestor_id BIGINT NOT NULL FK gestor`, `sessao_gestor_id UUID` (sem FK, como na V10), `demanda_id BIGINT FK demanda`, `demanda_destino_id BIGINT FK demanda`, `ocorrencia_id BIGINT FK ocorrencia`, `status_anterior VARCHAR(20)`, `status_novo VARCHAR(20)`, `categoria_anterior_id INTEGER FK categoria`, `categoria_nova_id INTEGER FK categoria`, `decisao VARCHAR(20)`.
- `acao` tem CHECK com `SITUACAO_ALTERADA`, `DEMANDA_REABERTA`, `PROTOCOLO_DEFINIDO`, `REVISAO_DECIDIDA`, `OCORRENCIA_SEPARADA`, `CATEGORIA_CORRIGIDA` e `DEMANDAS_UNIDAS`. Todas entram já na V12, para não trocar o CHECK depois.
- Não guarda texto livre nem IP.

`decisao_revisao`:
- Colunas: `id BIGINT IDENTITY PK`, `ocorrencia_id BIGINT NOT NULL FK`, `rodada SMALLINT NOT NULL`, `decisao VARCHAR(20) NOT NULL CHECK IN ('ASSOCIAR','NOVA_DEMANDA','REPROCESSAR')`, `demanda_id BIGINT FK demanda`, `gestor_id BIGINT NOT NULL FK gestor`, `decidido_em TIMESTAMPTZ NOT NULL`.
- `uq_decisao_revisao_rodada UNIQUE (ocorrencia_id, rodada)`.
- `ck_decisao_revisao_demanda CHECK ((decisao = 'REPROCESSAR') = (demanda_id IS NULL))`. Em `ASSOCIAR`, `demanda_id` é a escolhida; em `NOVA_DEMANDA`, a criada (A4).

Entidades (`ddl-auto: validate`): `Demanda` (+`versao`, unida), `Ocorrencia` (+`origemVinculo`, `rodadaMatching`), `Score`/`MatchingOcorrencia` (+`rodada`), `HistoricoStatusDemanda` (+`motivo`), novas `RegistroAcaoGestor` e `DecisaoRevisao` (enum novo `DecisaoRevisaoGestor`; o `DecisaoRevisao` legado continua).

**Código tocado** (camadas atuais: `resource` → `service` → `repository`):
- Rotas e serviços novos: `GestorDemandaResource`, `GestorRevisaoResource`, `GestorImagemResource`, `GestorOcorrenciaResource`, com seus serviços.
- Peças compartilhadas novas: `TravaPainel` (AC-28), `RegrasTransicao`, `AuditoriaAcoes`, `RegistroAcaoGestorPurga`, o evento `OcorrenciaReavaliacaoEvent` com seu listener e `LimiteCorpoPainelFilter`.
- Alterados: `MatchingService`/`ScoreService` (rodada, `origem_vinculo`, candidatas sem unidas), `DemandaRepository#buscarPorArea`/`#buscarDetalhe`/`#buscarDemandasCandidatas` (`unida_a_id IS NULL`), `SecurityConfig`, `PoliticasLimite`, `ErrorCode`.

**Contrato público (H5)**
- Aditivo: 13 rotas `/gestor/**` e 4 `internalCode`.
- Muda comportamento sem mudar o formato:
  - demanda unida some de `GET /demandas` e dá 404 em `GET /demandas/{id}`;
  - `EM_ANDAMENTO`, `RESOLVIDA`, `REJEITADA`, `numeroProtocolo` e `encerradoEm` passam a ser produzidos pelo código (BC "Answers to the open items" fica falso);
  - a `linhaDoTempo` e o `historico` públicos ganham linhas de gestor, inclusive reaberturas (sem `motivo` nem nome);
  - uma ocorrência pode trocar de demanda e de `statusOcorrencia` depois de consolidada (separar, categoria, unir).
- BC é atualizado em cada etapa (`RT` mantido).

**Etapa 9 (futura, fora desta spec):** B9 endereço/bairro por geocodificação reversa (provedor, custo, LGPD: decisão do dono), B10 relatos independentes e B13 "pessoas acompanham".

## Tasks
Backend (`RD*`, repo backend) e painel (`WD*`, repo `repara-web`). Toda tarefa termina com `./mvnw test` (backend) ou lint + typecheck + `npm test` + build (painel) verdes. Revisão: `security-reviewer` em **opus** depois de RD1, RD6, RD8, RD11, RD15 e WD2; `reviewer` por etapa.

| ID | Etapa | Título | ACs | Depende de | Nível | Modelo |
|---|---|---|---|---|---|---|
| RD1 | 1 | Fundação: matchers de todas as rotas (rota ainda sem handler responde 404 ao servidor), `PoliticasLimite` novas, `LimiteCorpoPainelFilter`, 4 `ErrorCode` + mensagens, `TravaPainel`, validador de pontos de código | AC-1 a AC-5, AC-28 (helper) | H5 | L | sonnet |
| RD2 | 2 | `GET /gestor/contadores` e `/gestor/categorias` | AC-6, AC-7 | RD1 | M | sonnet |
| RD3 | 2 | Fila (consulta nativa, `q` escapado, deslocamento limitado) e `POST por-codigo` | AC-8, AC-9 | RD1 | M | sonnet |
| RD4 | 3 | V11 + entidades + matching grava `AUTOMATICA` sem tocar `versao` | AC-10 | H1, RD1 | M | sonnet |
| RD5 | 3 | Detalhe (`RegrasTransicao`, histórico com `gestorNome`) e ocorrências paginadas | AC-11, AC-12 | RD4 | L | sonnet |
| RD6 | 4 | `GET /gestor/imagens/{id}` com autorização por recurso | AC-13 | RD5 | L | sonnet |
| RD7 | 5 | V12 + `HistoricoStatusDemanda.motivo` + `RegistroAcaoGestor` + `AuditoriaAcoes` + purga | AC-16 (esquema), AC-18 | H2, RD4 | M | sonnet |
| RD8 | 5 | `POST situacao`: transições, protocolo, reabertura, CAS, locks, histórico e auditoria | AC-14 a AC-17, AC-28 | RD5, RD7 | L | sonnet |
| RD9 | 6 | V13 + rodada em `ScoreService`/`MatchingService` + `DecisaoRevisao` | AC-19 | H3, RD4 | L | sonnet |
| RD10 | 6 | `GET /gestor/revisoes` (lista e detalhe por rodada) | AC-20 | RD9 | M | sonnet |
| RD11 | 6 | Decisão: `ASSOCIAR`, `NOVA_DEMANDA` e `REPROCESSAR` + evento after-commit | AC-21, AC-22, AC-28 | RD7, RD10 | L | sonnet |
| RD12 | 7 | Separar | AC-23, AC-28 | RD8 | L | sonnet |
| RD13 | 7 | Corrigir categoria (casos 1 e N) | AC-24, AC-28 | RD9, RD11 | L | sonnet |
| RD14 | 8 | V14 + exclusão das unidas no matching, nas rotas públicas e no painel + regressão pública | AC-25 | H4, RD8 | L | sonnet |
| RD15 | 8 | Candidatas e `unir` (`ADMINISTRADOR`) | AC-26, AC-27, AC-28 | RD14 | L | sonnet |
| RD16 | todas | BC da etapa (rotas, erros, limites, mudanças públicas, `RT`) | doc | fim de cada etapa | S | haiku |
| WD0 | — | contract-auditor ressincroniza `W:docs/API_CONTRACT.md` (inclusive o login, já divergente) | doc | RD16 por etapa | S | sonnet |
| WD1 | 2-3 | Adaptador HTTP de leitura (contadores, categorias, fila, por-código, detalhe, ocorrências; `versao` número→string, `imagens[].id` número→string) | req. 9, 13 | WD0, RD3, RD5 | M | sonnet |
| WD2 | 4 | Adaptador de `foto` | req. 1 a 8 | WD0, RD6 | L | sonnet |
| WD3 | 5 | Situação: porta com `motivo`, novos códigos; telas: reabrir encerrada com motivo, protocolo só leitura depois de definido (muda SP AC-20/AC-21) | req. 10, 11 | WD1, RD8 | M | sonnet |
| WD4 | 6 | Revisão: porta paginada, `rodada`, `NOVA_DEMANDA`/`REPROCESSAR`, `DEMANDA_ENCERRADA` → `requisicaoInvalida(["demandaId"])`; tela com "Reprocessar" (muda SP AC-27) | req. 15 | WD1, RD11 | M | sonnet |
| WD5 | 7 | Separar/categoria: porta com `versao`, `OCORRENCIA_UNICA`, `DEMANDA_ENCERRADA` | req. 14 | WD1, RD13 | M | sonnet |
| WD6 | 8 | Unir: `versaoOrigem` em `UnirDemandas`/`CandidataUniao`, ação visível só para `ADMINISTRADOR` (muda SP AC-22) | req. 12, 13 | WD1, RD15 | M | sonnet |
| WD7 | 8 | Liga o modo `api` em `criarPainel` (login, admin e repositório) e remove `AdaptadorIndisponivelError` do caminho real | SP AC-5..27 | WD1 a WD6 | M | sonnet |

Ordem: RD1 → (RD2 ∥ RD3) → RD4 → RD5 → RD6 → RD7 → RD8 → RD9 → RD10 → RD11 → (RD12 ∥ RD13) → RD14 → RD15. O painel acompanha cada etapa depois do seu RD16 e WD0. Sem H1 o trabalho para em RD4; sem H3, em RD9 (as etapas 7 e 8 dependem da rodada); sem H4, em RD14.

## Test plan
- **Unidade (backend):**
  - `RegrasTransicao`: tabela completa, incluindo os casos proibidos;
  - validador de protocolo e motivo: emoji conta 1 ponto de código, caracteres de controle, aparar;
  - `TravaPainel`: ordem das categorias e linhas (mock que registra as chamadas);
  - CAS: versão velha não escreve;
  - matching: não sobe `versao`, grava a rodada, duas rodadas do mesmo par;
  - decisão: candidata fora da lista, encerrada, rodada vencida, 23505;
  - corrigir categoria: 1 e N, num único UPDATE;
  - união: origem com protocolo;
  - auditoria na mesma transação (falha = rollback);
  - purga com `Clock` fixo.
- **Slice de cadeia:**
  - matriz de autoridades (AC-1);
  - 413/415/429 com `Retry-After`;
  - `no-store`;
  - 404 uniformes byte a byte (por-código, foto, detalhe da unida);
  - cabeçalhos da foto;
  - logs sentinela (AC-5);
  - `q` malicioso vira parâmetro vinculado.
- **Regressão pública:** `GET /demandas`, `GET /demandas/{id}` e `POST /ocorrencia/consulta` com demanda unida e com status de gestor; `motivo` nunca aparece.
- **Painel:** adaptadores com `fetch` falso, conferindo método, URL exata, cabeçalhos, corpo, `redirect: "error"`, mapeamentos (`409 CONFLITO` vs `DEMANDA_ENCERRADA`), paginação de ocorrências limitada e foto estrangeira = 404/403, nunca bytes.
- **Manual (NOT RUN; exige PostgreSQL + PostGIS + pgvector):**
  - Flyway V11 a V14 sobre um banco com dados;
  - consultas nativas;
  - corrida painel × matching na mesma categoria e deadlock com duas categorias;
  - `lock_timeout`;
  - reprocessar até voltar a `EM_REVISAO`;
  - painel na Vercel contra o backend.

  Testcontainers seria dependência nova (D1, aprovação humana).

## Risks
- **Migrations em banco persistente (H1 a H4):** o backfill da V11 e o `DROP/ADD` das unicidades da V13 rodam em tabelas com dados. Se houver linhas editadas à mão (`RT`), o CHECK de reabertura da V12 pode falhar. Mitigação: testar num dump antes.
- **Lock de categoria longo:** o painel espera o matching em curso da categoria. Mitigação: `lock_timeout` de 5 s → 503.
- **A ocorrência muda de demanda depois de consolidada:** o cidadão vê `statusOcorrencia` e a linha do tempo mudarem (separar, categoria, unir). A sobrevivente pode estar `ABERTA` e a absorvida em `EM_ANDAMENTO` com protocolo: quem acompanhava a absorvida deixa de ver aquele protocolo (Q3).
- **Fila por `COUNT(*)`:** a ordenação por relatos custa uma subconsulta por linha. Pode pedir índice ou contador depois (sem medição; UNKNOWN).
- **Fotos:** o tamanho recodificado real é UNKNOWN. A página da demanda pode pedir até 500 miniaturas (100 ocorrências × 5), o que pressiona o limite de 300/min e o `ArmazenamentoImagem#ler`, que lê tudo em memória.
- **Limitador em memória:** uma instância só; um restart zera os contadores (`LimitadorEmMemoria`).
- **Verificação:** tudo é `RT` até rodar em PostgreSQL real.

## Assumptions
- **A1**: `EM_ANDAMENTO → ABERTA` e `RESOLVIDA ↔ REJEITADA` direto não são permitidos (D1 não citou; é preciso reabrir antes). Reabrir para `EM_ANDAMENTO` exige protocolo (já definido ou enviado).
- **A2**: "único por demanda" = um protocolo por demanda, sem unicidade global (Q2).
- **A3**: a decisão de revisão (`ASSOCIAR`/`NOVA_DEMANDA`), separar e categoria são alterações manuais e sobem a `versao` das demandas tocadas (D3).
- **A4**: em `decisao_revisao`, `demanda_id` também guarda a demanda criada em `NOVA_DEMANDA` (é o que permite `revisadaPor`). Só `REPROCESSAR` fica nulo.
- **A5**: `candidatas-uniao` também é de `ADMINISTRADOR`, porque só serve ao `unir` (D11).
- **A6**: um órgão só (SP Q11): qualquer `SERVIDOR_PUBLICO` vê todas as demandas e fotos.
- **A7**: a demanda unida dá 404 também no painel, e a união aparece em `unioes` da sobrevivente.
- **A8**: os limites (60, 30, 300, 20 e 10 por minuto), `lock_timeout` de 5 s, `motivo` com até 500, até 20 candidatas, até 6 fotos por candidata e o deslocamento de 10 000 são padrões propostos.
- **A9**: a auditoria cobre só ações (D7), não leituras nem visualização de fotos (Q4).

## Open questions
| # | Question | Blocking? | Owner |
|---|---|---|---|
| Q1 | Retenção de `registro_acao_gestor`: proposta de 5 anos, alinhada ao prazo quinquenal contra a Fazenda Pública (Decreto 20.910/1932); confirmar com o jurídico, junto com a tabela de temporalidade do órgão | Não (padrão configurável) | jurídico/dono |
| Q2 | O protocolo deve ser único entre demandas (índice parcial em `numero_protocolo`)? | Não (A2) | dono |
| Q3 | O cidadão que acompanhava a absorvida deve continuar vendo o protocolo dela? Hoje passa a ver só o da sobrevivente | Não | dono |
| Q4 | Registrar quem viu fotos e descrições (auditoria de leitura, LGPD)? | Não (A9) | jurídico/dono |
| Q5 | Testcontainers (D1) para provar locks e consultas nativas no CI? | Não (manual) | dono |
| Q6 | Ordem de entrega de B9 (etapa 9) e o provedor de geocodificação | Não | dono |

**Aprovações necessárias antes de implementar:** H1 (V11), H2 (V12), H3 (V13, aprovada em princípio em 2026-11-24, DDL pendente), H4 (V14), H5 (contrato público e BC), D1 (Testcontainers, opcional).
