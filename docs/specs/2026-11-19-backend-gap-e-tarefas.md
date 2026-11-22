---
title: Backend Repara - inventário, lacunas para o app do cidadão e mapa de tarefas
status: needs-input
approved-by:
level: L
created: 2026-11-19
areas: [backend (repo externo C:\repara\backend\repara-backend), app (consumidor)]
---
# Backend: inventário, lacunas e tarefas

## Summary
Compara o código real do backend (`C:\repara\backend\repara-backend`, Java/Spring) com o relatório de necessidades do app (`docs/specs/2026-11-19-requisitos-backend-por-tela.md`, E1..E14, S1..S14, G1..G16, Q1..Q12) e propõe as tarefas que faltam no backend, em ordem. O backend **não tem harness** (sem `.claude/`, `docs/`, `CLAUDE.md`; o `.gitignore` ignora `CLAUDE.md`). Esta spec mora no repo do app só como plano; nada foi alterado no backend.

**Rótulos:** **[CODE]** = confirmado no código do backend (`caminho:linha`, linhas de 2026-11-19, relativas a `src/main/java/com/repara/` quando não indicado); **[OWNER]** = declarado pelo dono em `docs/API_CONTRACT.md`; **[PROP]** = proposta.

**Evidência não executada:** `git status`/`git log` do backend, `./mvnw test`, subida da aplicação: **NOT RUN** (só Read/Grep/Glob). O reflog local mostra só o clone em `2fa2d64` (`.git/logs/refs/heads/main`); existe o ramo remoto `refactor/entities-migrations-repositories` (`.git/packed-refs`). Se há trabalho não commitado: UNKNOWN (as datas de modificação sugerem edições recentes em `SecurityConfig`, `JwtConfig`, `SessionResource`, `SessaoService`, `JwtService`, `application.yaml`).

## Complexity
| Logic | Blast radius | Novelty | Sensitivity | Ambiguity | Verification | Total | Level |
|---|---|---|---|---|---|---|---|
| 2 | 2 | 2 | 2 | 2 | 2 | 12 | L |

- Logic 2: validação de sessão por requisição, idempotência, rate limit, matching assíncrono com concorrência.
- Blast radius 2: define o contrato público consumido pelo app; migrations em banco persistente.
- Novelty 2: verificação de ID token Google, proxy de geocodificação, primeiro handler global de erros.
- Sensitivity 2: sessões/JWT, código de rastreio como credencial de leitura, upload com EXIF, localização do cidadão, fotos enviadas a terceiro (Voyage).
- Ambiguity 2: convenção de rotas, modelo de token, formato do código, migrations e dependências pendentes de decisão.
- Verification 2: Postgres+PostGIS+pgvector, MinIO e Voyage; contrato verificado contra o app.

## 1. Inventário do backend (estado em 2026-11-19)
**Stack [CODE]:** Spring Boot 4.1.1 (`pom.xml:8`), Java 21 (`pom.xml:30`), Maven Wrapper 3.3.4 / Maven 3.9.16 (`.mvn/wrapper/maven-wrapper.properties`), Spring Security + oauth2-resource-server + nimbus-jose-jwt 10.0.2 (`pom.xml:72-89`), JPA/Hibernate com `hibernate-spatial` e `hibernate-vector` (`pom.xml:111-118`), Flyway (`pom.xml:53-71`), AWS SDK v2 S3 BOM 2.56.0 (`pom.xml:35-63`), Lombok, Jackson 3 (`tools.jackson`, `exception/auth/JwtAuthenticationEntryPoint.java:11`). Postgres 16 + PostGIS 3.5 + pgvector (`docker/dockerfile`), MinIO (`docker-compose.yml:24-35`). Porta 8090, sem context-path (`application.yaml:33-34`). `ddl-auto: validate` (`application.yaml:23`). Virtual threads ligadas (`application.yaml:5-7`).

| Item | Estado | Evidência e observações |
|---|---|---|
| Migrations V1-V7 | DONE | V1 extensões; V2 usuario/gestor/dispositivo/sessao_anonima/categoria; V3 demanda/ocorrencia/imagem com CHECKs (`ck_ocorrencia_demanda`, `ck_demanda_encerrado_em`); V4 score/matching/revisao/historico; V5 índices (GiST, anti-spam `idx_ocorrencia_dispositivo_categoria_criado`); V6 4 categorias; V7 `vector(1024)`. Batem com `docs/API_CONTRACT.md` [OWNER]. |
| Entidades x migrations | DONE com 2 desvios | Colunas e tipos batem (validados por `ddl-auto: validate` na subida, NOT RUN). Desvios de tipo de id nos repositórios: `CategoriaRepository extends JpaRepository<Categoria, Long>` com id `Integer` (`repository/CategoriaRepository.java:8`, `entity/Categoria.java:22`); `SessaoAnonimaRepository<SessaoAnonima, Long>` com id `UUID` (`repository/SessaoAnonimaRepository.java:6`, `entity/SessaoAnonima.java:29`). Podem falhar em `findById` (NOT RUN). |
| `POST /ocorrencia` | PARTIAL, quebrado | Rota `ocorrencia` (`resource/OcorrenciaResource.java:13,19-23`), multipart via `@ModelAttribute`, 201. Request validado (`dto/OcorrenciaRequest.java:9-13`). **Bug:** `OcorrenciaMapper#toEntity` nunca define `dispositivo` (`mapper/OcorrenciaMapper.java:21-26`), mas `dispositivo_id` é NOT NULL (`V3:47`, `entity/Ocorrencia.java:55-57`): todo envio falha. Exige auth (`config/SecurityConfig.java:29`) mas não usa o principal. |
| Código de rastreio | PARTIAL | `SecureRandom`, 6 caracteres de alfabeto de 32 = **30 bits** (`service/OcorrenciaService.java:35-37,86-92`); sem nova tentativa em colisão (a UNIQUE vira 500). Conflita com ADR-004 (>= 80 bits). |
| Upload/armazenamento | PARTIAL | Chave `ocorrencias/{id}/{uuid}.ext` (`config/ArmazenamentoS3.java:30`); MIME pelo header do cliente, só jpeg/png/webp (`:23-28`), sem checar bytes; sem remover EXIF; compensação de upload só no loop (`service/OcorrenciaService.java:62-71`), falha no commit deixa objeto órfão (TODO em `ArmazenamentoS3.java:13`). Limites 10 MB/50 MB (`application.yaml:15-18`). Bucket criado na subida (`config/ArmazenamentoConfiguration.java:37-46`). |
| Sessão anônima | PARTIAL, quebrado | Ver seção 2. |
| JWT/segurança | PARTIAL | HS256 com segredo base64 de `SECURITY_JWT_SECRET` (`config/JwtConfig.java:25-54`, `application.yaml:70-72`); emissor `repara-api`, `sub` = id do dispositivo, `exp` 30 dias, claims `tipo=ANONIMO`, `device_id`, `authorities=[ANONIMO]` (`security/JwtService.java:23-43`). Decoder não valida `iss` (`JwtConfig.java:49-53`). CSRF off; só `/api/v1/sessoes/anonimas` é público (`SecurityConfig.java:24-29`). |
| Erros | PARTIAL | `StandardError` (`exception/error/StandardError.java:6-19`, `NON_EMPTY`) só em 401 (`JwtAuthenticationEntryPoint.java:28-36`) e 403. O 403 lê chaves `general.forbidden.*` de `MessageSource` (`JwtAccessDeniedHandler.java:21-23,46-48`), mas não existe `messages.properties`: lança `NoSuchMessageException`. Não há `@RestControllerAdvice`: 400/413/415/404/500 saem no formato padrão do Spring. |
| Matching (S6) | DONE (com ressalvas) | Evento após commit + `@Async` (`event/OcorrenciaRecebidaListener.java:18-26`); reivindicação RECEBIDA→PROCESSANDO (`repository/OcorrenciaRepository.java:23-32`); embeddings Voyage `voyage-multimodal-3.5` 1024 de texto e de cada foto (`service/EmbeddingOcorrenciaService.java:33-69`, `config/VoyageGeradorEmbedding.java`, retry 3x em 5xx/429/IO); varredor a cada 5 min destrava e reprocessa (`service/VarredorEmbedding.java:23-54`); candidatas da mesma categoria, ativas, no raio (`repository/DemandaRepository.java:14-28`); scores geo/texto/imagem com pesos renormalizados (`service/ScoreService.java:26-116`); decisão com limiares e margem de ambiguidade, ASSOCIAR exige imagem (`matching/MotorDecisao.java:16-47`, `application.yaml:36-51`); grava `score` e `matching_ocorrencia` e aplica o desfecho, criando demanda + histórico (`matching/MatchingService.java:41-113`). Ressalvas: sem teto de tentativas (falha permanente reprocessa para sempre); duas ocorrências simultâneas no mesmo ponto podem criar duas demandas (sem trava); a demanda fica no ponto exato da 1ª ocorrência (`V3:13-14`). |
| Revisão do gestor (S7) | PARTIAL | Só entidade e repositório (`matching/RevisaoMatching.java`, `matching/RevisaoMatchingRepository.java`); sem serviço, rota ou auth de gestor. |
| Ciclo da demanda (S8) | PARTIAL | Só o histórico inicial ABERTA (`MatchingService.java:106-110`) e `StatusDemanda#isTerminal`; sem transições. |
| Leituras para o app | MISSING | Nenhum controller além de ocorrência e sessão. Peças prontas: `OcorrenciaRepository#findByCodigoRastreio`, `#countByDemandaId` (`:17,21`), `HistoricoStatusDemandaRepository`, `CategoriaRepository#findByCodigo`, índice GiST. |
| Testes | PARTIAL, provavelmente não compilam | 7 classes em `src/test`. `CalculadoraScoreTest`, `MotorDecisaoTest` e `SinalGeoTest` usam tipos que não existem no `main` (`com.repara.service.score.CalculadoraScore`, `SinalGeo`, `MotorDecisao#decidirCandidata(ScoresSinais,double)`, `AvaliacaoCandidata` com 4 outros campos, `OcorrenciaAnaliseResponse` de 5 argumentos): `test-compile` deve falhar (NOT RUN). `PdsReparaApplicationTests#contextLoads` precisa de Postgres, MinIO, `VOYAGE_API_KEY` e `SECURITY_JWT_SECRET`. Nenhum teste de controller, sessão ou segurança. |
| Config/segredos | PARTIAL | Credenciais de dev com padrão no YAML (`application.yaml:10-12,54-57`); `VOYAGE_API_KEY` e `SECURITY_JWT_SECRET` sem padrão (a app não sobe sem eles). `show-sql: true` (`:21`). Sem perfis. `docker/init` referenciado no compose (`docker-compose.yml:14`) não existe. README vazio. Sem CI. |

## 2. Sessão anônima: estado exato
- Rota real: `POST /session/anonymous` (`resource/SessionResource.java:11,17`). O `SecurityConfig` libera `/api/v1/sessoes/anonimas` (`config/SecurityConfig.java:27`): **a rota real exige token, então ninguém consegue obter um token (401)**.
- O parâmetro `Dispositivo dispositivo` não tem `@RequestBody` (`SessionResource.java:18`): é ligado de query/form, não de JSON, e é a própria entidade (mass assignment de `id`, `criadoEm`, `ultimoAcessoEm`).
- `SessaoService#gerarTokenAnonimo` gera o token com `dispositivo.getId()` **antes** de salvar o dispositivo (`service/SessaoService.java:19-26`): o id é nulo e `JwtService.java:29` (`dispositivoId.toString()`) lança NPE.
- Sem upsert por `installation_id`: a 2ª chamada do mesmo aparelho viola a UNIQUE (`V2:31`). Sem `@Transactional` envolvendo dispositivo + sessão.
- `sessao_anonima.token_hash` = SHA-256 hex do JWT (`JwtService.java:45-58`), mas `expira_em` fica nulo enquanto o JWT expira em 30 dias.
- Validação por requisição: só assinatura e `exp` do JWT (resource server). **Revogação não funciona:** nada consulta `sessao_anonima` (`revogado_em`). `ultimo_acesso_em` nunca é atualizado. Sem logout. Sem renovação: depois de 30 dias o app pede outro token com o mesmo `installationId`.
- Resposta: JWT como `String` crua (`SessionResource.java:18-20`), sem `expiraEm`.

## 3. Contrato confirmado no código [CODE] (distinto do declarado pelo dono)
| Fato | Evidência | Relação com [OWNER] |
|---|---|---|
| `POST /ocorrencia`, `multipart/form-data`, resposta **201** `{status, codigoRastreio}` | `OcorrenciaResource.java:13,19-21`; `dto/OcorrenciaResponse.java:7-9` | Confirma; acrescenta o 201 |
| Campos `categoriaId` (Long, obrigatório), `fotos` (1 a 5), `latitude` (-90..90), `longitude` (-180..180), `descricao` (não vazia) | `dto/OcorrenciaRequest.java:9-13` | Confirma |
| Tipos de foto aceitos: `image/jpeg`, `image/png`, `image/webp`; outro tipo vira 500 | `ArmazenamentoS3.java:23-28` | Novo |
| `codigoRastreio` com 6 caracteres de `ABCDEFGHJKLMNPQRSTUVWXYZ23456789` | `OcorrenciaService.java:35-36` | Novo; conflita com ADR-004 |
| `POST /ocorrencia` exige `Authorization: Bearer <JWT>` | `SecurityConfig.java:29,31-35` | Responde Q2 |
| JSON em camelCase (records sem estratégia de nomes; `StandardError` com `statusCode`, `internalCode`) | `OcorrenciaResponse.java`, `StandardError.java:14-18` | Responde parte da pergunta de nomes |
| 401 = `{statusCode:401, message:"Não autorizado", description:"Usuário não autenticado"}` | `JwtAuthenticationEntryPoint.java:28-32` | Novo |
| Sessão: `POST /session/anonymous` devolve JWT HS256 em texto (rota hoje inacessível) | seção 2 | Responde Q1 em parte |
O `contract-auditor` só deve registrar estes fatos em `docs/API_CONTRACT.md` depois que o dono decidir QB1 (a rota de sessão vai mudar).

## 4. Lacunas contra o relatório do app
**Endpoints**
| ID | Status no backend | Delta | Tarefa |
|---|---|---|---|
| E1 sessão anônima | PARTIAL, quebrado | Rota, JSON, upsert, ordem, transação, `expiraEm` | T3 |
| E2 Google | MISSING | Verificar ID token via JWKS do Google (nimbus já presente, sem dependência nova) + schema | T13 |
| E3 revogar | MISSING | Rota + checagem de `revogado_em` | T4 |
| E4 `GET /me`, E5 vincular | MISSING | | T14 |
| E6 categorias | MISSING | Serviço e dados prontos; só o endpoint (sem `raioMatchingMetros`, G11) | T8 |
| E7 demandas por área | MISSING | Consulta bbox + contagem de relatos + arredondamento (G16) | T9 |
| E8 demanda + histórico | MISSING | | T10 |
| E9 semelhantes | MISSING | O código não tem `demandaExistenteId`: matching só no servidor. Recomendo não implementar (Q4) | — |
| E10 envio | PARTIAL, quebrado | Gravar dispositivo da sessão; código 80 bits; MIME real; EXIF; erros | T4, T5, T6, T2 |
| E10+ extensões | MISSING | `precisao_gps` já existe na tabela e na entidade (`Ocorrencia.java:67-68`), falta no request; idempotência, origem e leitura do GPS exigem migration | T7 |
| E11 consulta por código | MISSING | `findByCodigoRastreio` existe | T11 |
| E12 meus registros | MISSING | Índice por dispositivo já serve (`V5:26-27`) | T12 |
| E13/E14 proxy | MISSING | | T15, T16 |

**Serviços internos**
| ID | Status | Delta |
|---|---|---|
| S1 sessões | PARTIAL | JWT em vez de token opaco; sem revogação, sem `ultimo_acesso_em`, `expira_em` nulo (T3, T4) |
| S2 Google | MISSING | T13 |
| S3 recepção | PARTIAL | Campos e tamanhos DONE; faltam MIME por conteúdo, EXIF, limite da descrição, idempotência, rate limit, 100 m (T5, T6, T7) |
| S4 fotos | PARTIAL | Chave aleatória e sem URL pública DONE; órfãos em rollback (T5) |
| S5 código | PARTIAL | CSPRNG sim, 30 bits, sem retry (T5) |
| S6 matching | DONE com ressalvas | Teto de tentativas e trava de criação concorrente (T17) |
| S7 revisão, S8 ciclo, S14 painel | PARTIAL/MISSING | Fora das telas do cidadão; backlog do painel |
| S9 agregados | PARTIAL | `countByDemandaId`; posição = 1ª ocorrência (T9, T10) |
| S10 geocodificação reversa | MISSING | Depende de Q7 |
| S11 antiabuso | MISSING | Índice anti-spam existe; T6 |
| S12 vínculo | MISSING | T14 |
| S13 privacidade | MISSING | Agravante novo: fotos e descrição vão inteiras para a Voyage (`VoyageGeradorEmbedding.java:55-57`), com EXIF |

**Divergências G**
- G1 (Confirmada/Encaminhada/órgão/fila): o backend confirma que não existem; ajuste só no app (fase C).
- G2 (nomes): o backend chama o `codigoRastreio` de "protocolo" internamente (`OcorrenciaService#gerarProtocoloOcorrencia`); a decisão de rótulos do app vale.
- G3, G13: T7. G4: direção decidida no código (JWT `sub` = dispositivo), falta ligar (T4); o app precisa gerar e guardar o `installationId`.
- G5: Q3 (T12). G6: sem `demandaExistenteId` no backend (Q4). G7: confirmado assíncrono; polling via E11 (T11). G8: backend já aceita 1 a 5.
- G9: sem endereço (Q7). G10: scores só internos. G11: não expor raio. G12: T2. G14: conflito, QB4. G15: confirmado, T13. G16: confirmado (`V3:13-14`), T9.

**Perguntas do relatório que o código já responde**
- Q1: JWT HS256 Bearer, 30 dias, sem revogação efetiva. **Conflita** com a recomendação do relatório (token opaco, sem expiração, revogável). Ver QB2.
- Q2: sim, `POST /ocorrencia` exige sessão. Coerente com a recomendação.
- Q4: o backend só faz matching no servidor. Coerente com a recomendação "remover a etapa de Semelhantes" (o produto ainda confirma).
- Q6: 6 caracteres (30 bits). **Conflita** com ADR-004 e com a recomendação (16 caracteres, 80 bits). Ver QB4.
- Q3, Q5, Q7-Q12: o código não decide.

## Acceptance criteria
- **AC-1**: `./mvnw -B test` compila e passa sem banco; o teste de contexto roda só no perfil de integração.
- **AC-2**: Todo 4xx/5xx da API sai como `StandardError` JSON com `statusCode`, `message` e `internalCode` de um catálogo documentado; sem stack trace nem eco da entrada; o handler de 403 não lança.
- **AC-3**: Sem token, `POST <rota de sessão>` com JSON `{installationId, plataforma, versaoSistema?, versaoAplicativo?}` válido devolve 201 `{token, expiraEm}`; a 2ª chamada do mesmo `installationId` reutiliza o dispositivo; `sessao_anonima` grava `token_hash` e `expira_em` igual ao `exp`; corpo inválido devolve 400.
- **AC-4**: Um JWT válido cuja sessão está revogada, expirada ou ausente recebe 401; `iss` é validado; `DELETE <sessão atual>` devolve 204 e o mesmo token passa a receber 401.
- **AC-5**: `POST /ocorrencia` com sessão válida devolve 201 e grava `dispositivo_id` da sessão; sem token, 401 `StandardError`.
- **AC-6**: O código tem 16 caracteres base32 (80 bits) de `SecureRandom`, com nova tentativa em colisão.
- **AC-7**: O tipo da foto é checado pelos bytes (jpeg/png); divergência dá 415; acima dos limites, 413; o objeto gravado não tem EXIF/GPS; descrição acima do teto, 400; objeto órfão é removido se a transação falhar.
- **AC-8**: Mais de N envios por dispositivo na janela, 429; emissão de sessão limitada por IP, 429.
- **AC-9**: A mesma `Idempotency-Key` do mesmo dispositivo devolve o mesmo `codigoRastreio` sem criar outra ocorrência; `precisaoGps` é gravado; deslocamento > 100 m da leitura GPS dá 422.
- **AC-10**: `GET categorias` devolve `[{id, codigo, nome}]`.
- **AC-11**: `GET demandas?bbox=` devolve só ABERTA/EM_ANDAMENTO por padrão, filtra por categoria, limita a 500 com `truncado`, traz `relatos` e posição arredondada (Q10); bbox grande demais, 400.
- **AC-12**: `GET demandas/{id}` devolve resumo + `historico` sem `gestor_id`; inexistente, 404.
- **AC-13**: A consulta por código (no corpo) devolve status da ocorrência e resumo da demanda; código inexistente ou malformado dá 404 idêntico; o código nunca vai a log; há rate limit.
- **AC-14**: `GET me/ocorrencias` só devolve as do dispositivo (ou usuário) da sessão, com cursor; nunca as de outro.
- **AC-15**: ID token Google válido (assinatura via JWKS, `iss`, `aud`, `exp`) cria ou acha o usuário e emite token `USUARIO`; inválido dá 401.
- **AC-16**: `GET /me` devolve tipo e contagem; vincular move só as ocorrências anônimas do dispositivo da sessão anônima apresentada, de forma idempotente.
- **AC-17**: O proxy de geocodificação guarda a chave no servidor, exige 3+ caracteres, arredonda a proximidade, tem rate limit e não registra a busca.
- **AC-18**: Falha permanente no matching para após K tentativas, com log; criação simultânea no mesmo ponto não gera duas demandas.

## Out of scope
Implementar qualquer coisa; editar o backend ou `docs/API_CONTRACT.md`; painel do gestor (S7, S8, S14) e geocodificação reversa (S10) além do backlog; mudanças no app (cliente HTTP: specs por fase B a E).

## Design (resumo)
- Camadas existentes: `resource` → `service` → `repository`/`entity`, DTOs em `record`, Lombok, construtor via `@RequiredArgsConstructor`, migrations `V{n}__{desc}.sql` comentadas. Seguir.
- Sessão (recomendado, sujeito a QB2): manter JWT HS256 e acrescentar a claim `sid` (id da `sessao_anonima`); um `Converter<Jwt, AbstractAuthenticationToken>` carrega a sessão por `sid`, confere `token_hash`, `revogado_em` e `expira_em`, e expõe um principal `SessaoPrincipal(dispositivoId, usuarioId?)`. Cache curto (até 60 s) opcional; `ultimo_acesso_em` atualizado no máximo 1x por hora. Validar `iss`. Segredo de 256 bits ou mais, checado na subida.
- Erros: `@RestControllerAdvice` único mapeando `MethodArgumentNotValidException`/`BindException` (400), `MaxUploadSizeExceededException` (413), tipo de mídia (415), `EntityNotFoundException`/não encontrado (404), integridade (409), 429 e genérico (500), com `internalCode` estável.
- Leituras: projeções nativas como em `DemandaRepository#buscarDemandasCandidatas`; bbox via `ST_MakeEnvelope(...)::geography` com `ST_Intersects`, usando o GiST existente.

## Tasks (repo do backend)
| ID | Título | Arquivos prováveis | ACs | Depende de | Nível | Modelo |
|---|---|---|---|---|---|---|
| H0 | Bootstrap do harness no backend (opcional, recomendado) | `.claude/`, `docs/`, `.harness/quality.conf`, `.gitignore` | — | QB8 | S | haiku |
| T1 | Testes compilando: reescrever os 3 testes obsoletos contra a API atual (sem apagar casos); `contextLoads` em perfil de integração | `src/test/**` | AC-1 | H0 | M | sonnet |
| T2 | Handler global de erros + catálogo `internalCode` + `messages.properties` | `exception/**`, `src/main/resources/messages.properties` | AC-2 | T1 | M | sonnet |
| T3 | Emissão de sessão: rota (QB1), DTO JSON validado, upsert por `installationId`, salvar antes de assinar, `sid`, `expira_em`, `@Transactional`, resposta `{token, expiraEm}`, validação do segredo | `resource/SessionResource`, `service/SessaoService`, `security/JwtService`, `config/JwtConfig`, `config/SecurityConfig`, `repository/DispositivoRepository`, `repository/SessaoAnonimaRepository` | AC-3 | T2, QB1-QB3 | L | sonnet |
| T4 | Sessão exigida por requisição + principal + revogação (E3) + `POST /ocorrencia` grava o dispositivo | `config/SecurityConfig`, `security/**` (conversor), `service/OcorrenciaService`, `mapper/OcorrenciaMapper`, novo `resource` de sessão | AC-4, AC-5 | T3 | L | sonnet |
| T5 | Recepção segura: código 80 bits com retry, MIME pelos bytes, EXIF removido (re-encode com ImageIO), teto da descrição, limpeza de órfãos após rollback | `service/OcorrenciaService`, `config/ArmazenamentoS3`, `dto/OcorrenciaRequest` | AC-6, AC-7 | T4, QB4, QB5 | L | sonnet |
| T6 | Rate limit por dispositivo (envio) e por IP (sessão, consulta) | `service/OcorrenciaService`, novo filtro em `security/` | AC-8 | T4 | M | sonnet |
| T7 | Extensões do envio: `precisaoGps`, `Idempotency-Key`, origem e leitura GPS com regra de 100 m (migration V8) | `dto/OcorrenciaRequest`, `entity/Ocorrencia`, `V8__*.sql`, `service/OcorrenciaService` | AC-9 | T5, QB6 | L | sonnet |
| T8 | `GET categorias` | novo `resource/CategoriaResource`, `service/CategoriaService`, DTO | AC-10 | T4 | M | sonnet |
| T9 | `GET demandas` por bbox com relatos e arredondamento | `repository/DemandaRepository`, `service/DemandaService`, novo `resource/DemandaResource`, DTOs | AC-11 | T8, Q10 | M | sonnet |
| T10 | `GET demandas/{id}` com histórico | `DemandaResource`, `repository/HistoricoStatusDemandaRepository` | AC-12 | T9 | M | sonnet |
| T11 | Consulta por código de rastreio | novo resource, `repository/OcorrenciaRepository` | AC-13 | T5, T6 | L | sonnet |
| T12 | `GET me/ocorrencias` por sessão | novo resource, `OcorrenciaRepository` | AC-14 | T4, QB9 | L | sonnet |
| T13 | Login Google + migration de `usuario` (`provedor`, `sub_provedor`, `hash_senha`/`nome_usuario` anuláveis) | `security/**`, `entity/Usuario`, `V9__*.sql`, novo resource | AC-15 | T4, Q5 | L | sonnet |
| T14 | `GET /me` + vincular ocorrências | novo resource, `service/**` | AC-16 | T13 | L | sonnet |
| T15 | Proxy de geocodificação | novo `config`/`resource`, propriedades | AC-17 | T6, Q8 | M | sonnet |
| T16 | Proxy de tiles (opcional) | idem | — | T15, Q8 | M | sonnet |
| T17 | Robustez do matching: teto de tentativas, trava de criação (advisory lock por categoria) | `service/VarredorEmbedding`, `matching/MatchingService`, talvez V10 | AC-18 | T1 | L | sonnet |

**Ordem:** H0 → T1 → T2 → T3 → T4 (sessão terminada; o app já pode enviar) → T5 → T6 → T8 → T11 → T12 → T9 → T10 → T7 → T13 → T14 → T15 → T16. T17 pode correr em paralelo depois de T1. Cada tarefa L passa por `security-reviewer` (opus) antes da próxima.

## Test plan
- Unidade (sem banco): código de rastreio, conversor de sessão, mapeamento de erros, MIME/EXIF, rate limit, decisão do matching (T1, T2, T3-T6).
- Web (`@WebMvcTest` + `spring-security-test` `jwt()`): status, corpo `StandardError`, 401/403/429 (AC-2 a AC-8, AC-10 a AC-14).
- Integração com Postgres+PostGIS+pgvector real (Testcontainers se QB7 aprovado; senão `docker compose` local, manual): migrations, upsert, bbox, consulta por código, escopo por dispositivo.
- Contrato: testes que fixam nomes JSON e códigos; depois o `contract-auditor` atualiza `docs/API_CONTRACT.md`.
- Manual: app Flutter contra o backend local (fase E), incluindo renovação de sessão.

## Risks and mitigations
- **Sessão (alto):** sem checagem de revogação, um JWT vazado vale 30 dias; o `installationId` vira credencial (quem o tem emite um token do aparelho e lê "Meus registros"). Mitigar com `sid` + checagem (T4), revogar sessões anteriores na reemissão e nunca registrar o `installationId` (QB3).
- **Segredo JWT:** HS256 com segredo curto é forjável; exigir 32+ bytes aleatórios, fora do repo, com rotação planejada (`kid` já existe: `JwtConfig.java:39`).
- **Código de rastreio (alto):** 30 bits é enumerável quando existir E11; T5 antes de T11.
- **Upload:** MIME confiado no header, EXIF com GPS e modelo do aparelho guardado e enviado à Voyage; objetos órfãos. T5.
- **Privacidade/LGPD:** fotos e descrições vão a um terceiro (Voyage) sem aviso no app; demanda com 1 relato expõe o ponto exato (G16); `show-sql` e logs. Aviso de privacidade, arredondamento (T9), perfis de log.
- **Matching:** reprocessamento infinito de falhas permanentes consome cota da Voyage; demandas duplicadas em corrida (T17).
- **Migrations em banco persistente** (V8, V9, V10) precisam de aprovação humana; `baseline-on-migrate: true` pode mascarar um banco fora de ordem.
- **Testes quebrados:** sem uma base verde, nenhuma tarefa prova nada (T1 primeiro).

## Rollout
Nenhum cliente real ainda (o app roda em mock, ADR-001): mudar rotas agora não quebra ninguém. O app só troca o mock depois de T4 (envio) e de cada leitura, atrás de `ReparaRepository`.

## Harness no backend
- Fatos para `/harness-init`: área única `.` (Java 21, Spring Boot 4.1.1, Maven Wrapper). Pacotes `com.repara.{resource,service,repository,entity,dto,mapper,matching,event,config,security,exception,enums,utils}`. Identificadores em português; controllers `*Resource`; DTOs `record`; migrations Flyway versionadas; `ddl-auto: validate`.
- Comandos (pom e wrapper): compilar `./mvnw -B -q -DskipTests compile` (typecheck); testes `./mvnw -B test`; build `./mvnw -B -DskipTests package`; rodar `docker compose up -d` e `./mvnw spring-boot:run` com `SECURITY_JWT_SECRET`, `VOYAGE_API_KEY` e `ARMAZENAMENTO_*`. Sem formatter nem linter configurado (sem Spotless/Checkstyle): format e lint ficam vazios ou viram proposta (dependência nova).
- Ajustes: o `.gitignore` ignora `CLAUDE.md` (linha 34); decidir se o harness é versionado. Não há stack pack Java/Spring neste harness: verificar se existe um `stack-spring`.
- Recomendação: **sim, agora, antes de T3.** O trabalho é L e sensível; sem gates (`test-compile` hoje falha) nenhuma tarefa tem evidência. Custo baixo (H0 + T1). Exige aprovação do usuário para criar arquivos no backend.

## Assumptions
- O estado lido é o da árvore de trabalho; o histórico de commits não foi lido (pack do git, sem shell).
- Uma instância única do backend (rate limit em memória serve no MVP).

## Open questions
| # | Pergunta | Bloqueia? | Dono | Padrão recomendado |
|---|---|---|---|---|
| QB1 | Convenção de rotas: `/api/v1/` + plural em português (como o `SecurityConfig` sugere) ou o atual (`/ocorrencia`, `/session/anonymous`)? Mudar `/ocorrencia` altera o contrato declarado. | Sim (T3) | backend | `/api/v1/sessoes/anonimas`, `/api/v1/ocorrencias`, `/api/v1/categorias`, `/api/v1/demandas`... |
| QB2 | Manter JWT de 30 dias (código) com checagem da sessão por `sid`, ou token opaco sem expiração (relatório)? | Sim (T3, T4) | backend | JWT + `sid` + checagem; renovação chamando E1 de novo |
| QB3 | Reemitir token só com o `installationId`? Revogar as sessões anteriores do aparelho? | Sim (T3) | backend/segurança | Sim, revogar as anteriores; `installationId` UUIDv4 tratado como segredo |
| QB4 | Formato do código de rastreio | Sim (T5) | backend/produto | 16 caracteres base32 Crockford (80 bits); grupos só na exibição |
| QB5 | Aceitar webp? (remover EXIF de webp exige dependência nova) | Sim (T5) | produto | Só jpeg e png |
| QB6 | Aprovar a migration V8 (idempotência, origem e leitura GPS)? | Sim (T7) | dono | Sim |
| QB7 | Aprovar Testcontainers (dependência de teste) para a integração? | Não (T1 segue sem) | dono | Sim |
| QB8 | Inicializar o harness no backend agora (criar arquivos lá)? | Sim (H0) | usuário | Sim |
| QB9 | (= Q3) Meus registros no servidor por dispositivo? | Sim (T12) | produto | Sim |
| Q5, Q7, Q8, Q10, Q11, Q12 | Mantidas do relatório do app | Não | ver relatório | ver relatório |
| QN1 | Teto da descrição e limites de rate limit | Não | produto | 2000 caracteres; 10 envios/hora por dispositivo |
| QN2 | Aviso de privacidade sobre o envio de fotos à Voyage | Não | produto/jurídico | Aviso na captura e retenção definida |

## Progress
