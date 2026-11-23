---
title: Integração do app Flutter com o backend real (sessão, envio, leituras, conta)
status: approved
approved-by: owner (2026-11-22: QB1, QB2 e QB3 aprovadas; trabalho anterior commitado)
level: L
created: 2026-11-22
areas: [app]
---
# Integração do app Flutter com o backend real

## Summary
Troca o `MockReparaRepository` por uma implementação HTTP do backend Spring quando o app é compilado sem `MOCK_MODE` e com `API_BASE_URL`. Entram o cliente HTTP, a sessão de dispositivo (anônima, com refresh rotativo e single-flight), o envio multipart com 1 a 5 fotos e `Idempotency-Key`, as leituras (mapa, ficha, acompanhamento, meus registros paginado) e a conta (`GET /me`, sair, login Google atrás de configuração). O modo mock continua igual, para testes e demonstração. Fonte de verdade: `C:\repara\backend\repara-backend\docs\API_CONTRACT.md` (citado abaixo como **BC**, com a seção).

## Complexity
| Logic | Blast radius | Novelty | Sensitivity | Ambiguity | Verification | Total | Level |
|---|---|---|---|---|---|---|---|
| 2 | 2 | 2 | 2 | 2 | 2 | 12 | L |

- Logic 2: refresh com single-flight e rotação, uma única nova tentativa depois de 401, ciclo de vida da chave de idempotência, paginação por cursor.
- Blast 2: conecta front e back, muda o startup (`AppConfig`, bootstrap) e os modelos de domínio usados por várias telas.
- Novelty 2: é o primeiro cliente de API, a primeira sessão persistida e, se aprovados, pacotes novos.
- Sensitivity 2: tokens, `installationId` (equivale a uma credencial), código de rastreio (é a capacidade de leitura), fotos e coordenadas (PII), e-mail e nome da conta.
- Ambiguity 2: aprovação de dependências (QB1, QB2), reescrita de testes (QB3) e decisões de produto que têm padrão definido (Q1 a Q8).
- Verification 2: backend local, emulador, aparelho e Google real; a suíte usa só `MockClient`.

## Context
- Interface: `lib/features/demands/domain/repositories/repara_repository.dart` (`ReparaRepository`). Mock: `lib/features/demands/data/mock/mock_repara_repository.dart`. Provider: `demands_providers.dart#reparaRepositoryProvider` (ADR-001: só mock).
- Config: `lib/core/config/app_config.dart#AppConfig` (`MOCK_MODE` tem padrão `!kReleaseMode`), `lib/app/bootstrap.dart#buildRootAppFor`.
- Envio: `report/application/report_submission_controller.dart` (token de geração, guarda de reentrada), `report_draft_state.dart` (`foto` única, `coordenadaGps`, `origemLocalizacao`), `report/domain/resultado_envio.dart` (`demandaId`/`relatosTotais`/`somadoAExistente` são só do mock).
- Acompanhamento: `tracking/domain/acompanhamento_demanda.dart` (fila, órgão e etapas de demonstração), `tracking_providers.dart`, `meus_protocolos_controller.dart` (lista em memória).
- Conta: `account/application/acesso_controller.dart` (flag em memória), `account_page.dart`, `entrar_page.dart`, `widgets/google_button.dart`.
- Falhas: `demands/domain/failures/repara_failure.dart` (5 tipos, nenhum para não encontrado, limite ou validação).
- Specs anteriores: `docs/specs/2026-11-19-requisitos-backend-por-tela.md` (G1 a G16) e `2026-11-19-backend-gap-e-tarefas.md` (T1 a T17 do backend).
- Fatos do contrato (BC) usados: as rotas e a autorização ("Routes at a glance"); sessão (TTL de acesso de 15 min, refresh opaco que rotaciona, 90 dias deslizantes e 180 no máximo, sem `Authorization` nas duas rotas públicas: "Authentication"); envelope `StandardError` e o catálogo `internalCode` ("Error envelope"); `POST /ocorrencia` (campos, 100 m, idempotência por 72 h, resposta `{status, codigoRastreio}`); código de 8 caracteres Crockford, com `RPR-XXXX-XXXX` só na exibição ("Tracking code"); consulta, `GET /me`, `GET /me/ocorrencias`, `GET /categorias`, `GET /demandas`, `GET /demandas/{id}`; Google (`/session/google/nonce`, `/session/google`, obrigações do cliente depois do vínculo); "Client implementation notes (Flutter)". O backend **não tem** endpoint de semelhantes, de fotos nem de vínculo de registros anteriores (T14b).
- Restrições: o working tree já tem cerca de 113 arquivos modificados e sem commit. **Nenhuma tarefa faz commit, stash, reset ou checkout**: tudo fica no working tree até o dono pedir. O implementer não toca em arquivos fora da sua tarefa e não reverte mudanças alheias.

## Acceptance criteria
**Configuração e plataforma**
- **AC-1**: `MOCK_MODE` definido explicitamente prevalece. Sem a definição, o modo mock vale quando `API_BASE_URL` está vazio e o build não é release. Em modo mock nenhum `http.Client` de API é criado e nenhuma requisição ao backend acontece; `API_BASE_URL` é ignorado.
- **AC-2**: um build sem mock e sem `API_BASE_URL` (por exemplo, release sem defines) mostra `ConfigurationErrorApp` com mensagem pt-BR que cita `API_BASE_URL` e o comando de exemplo. Também caem nessa tela: URL sem esquema ou host, com query, fragment ou userinfo, esquema diferente de http/https, e `http://` em release. Debug e profile aceitam `http://10.0.2.2:8090` e `http://localhost:8090`. Barras finais são normalizadas e paths são unidos sem `//`.
- **AC-3**: o manifest `main` do Android não permite cleartext. Só os source sets `debug` e `profile` permitem cleartext, e apenas para `10.0.2.2`, `localhost` e `127.0.0.1` (network security config). Verificado por inspeção e pelo checklist de aparelho.

**Cliente HTTP, erros e sessão**
- **AC-4**: cada `internalCode` do catálogo BC vira o `ReparaFailure` da tabela "Mapeamento de erros" (teste dirigido por tabela). Um código desconhecido ou um envelope ausente ou malformado é mapeado pelo status. Um JSON de sucesso malformado ou sem campo obrigatório vira `respostaInvalida` sem crash. Nenhuma mensagem exibida vem do texto do servidor, da URL ou do corpo.
- **AC-5**: `ClientException` ou `SocketException` vira `semConexao`, e o timeout vira `tempoEsgotado` (a requisição é abortada quando o `http` 1.6 permitir). O `toString` dessas falhas nunca contém URI, query (o bbox tem coordenadas), token ou código.
- **AC-6**: com o store vazio, a primeira chamada autenticada faz exatamente um `POST /session/anonymous` com JSON `{installationId, plataforma}` e sem `Authorization`. O `installationId` é um UUID v4 gerado uma única vez e reutilizado. O refresh token é guardado no store; o access token fica só em memória.
- **AC-7**: todas as rotas, menos `/session/anonymous` e `/session/refresh`, levam `Authorization: Bearer <access>`. Essas duas nunca levam.
- **AC-8**: quando falta 60 s ou menos para o access expirar (relógio injetado), a próxima chamada renova antes de enviar.
- **AC-9**: com N chamadas concorrentes que recebem 401 `NAO_AUTENTICADO`, sai exatamente um `POST /session/refresh`. Cada chamada é repetida uma vez com o token novo, o refresh token novo é persistido antes de liberar as chamadas, e o antigo nunca é reutilizado.
- **AC-10**: um 401 numa chamada feita com um access que já não é o atual é repetido com o token atual, sem novo refresh. Um segundo 401 na mesma chamada vira `sessaoInvalida`. O teste conta as chamadas para provar que não há laço.
- **AC-11**: refresh com resposta 401 apaga o refresh guardado e cria uma única sessão anônima nova (single-flight); a chamada original é repetida uma vez. Refresh com 429, 503, 5xx ou timeout mantém os tokens, devolve a falha e não cria sessão nova.
- **AC-12**: 503 `SERVICO_INDISPONIVEL` numa rota autenticada não dispara refresh nem sessão nova. 401 `TOKEN_GOOGLE_INVALIDO` não dispara refresh.
- **AC-13**: os `toString` de sessão, DTOs, falhas, store e `ResultadoEnvio` não expõem token, refresh, `installationId`, `idToken`, coordenadas, e-mail nem código inteiro (o código aparece mascarado como `RPR-…XT`). Nada disso vai a `FlutterError.reportError`.
- **AC-14** (só se QB1 for aprovada): o refresh token, o `installationId` e o flag "sessão vinculada" sobrevivem a um reinício (teste com storage fake). O access token nunca é persistido. O Android exclui esses dados do backup (`allowBackup="false"` ou regras de backup).

**Mapa e categorias**
- **AC-15**: `categorias()` faz `GET /categorias` e mapeia `{id, codigo, nome}`; `raioMatchingMetros` fica nulo. As falhas aparecem com "Tentar novamente".
- **AC-16**: `demandasProximas(centro, 2000)` faz `GET /demandas` com `minLat/minLng/maxLat/maxLng` cobrindo cerca de ±2 km do centro, lado de no máximo 0,5° e o status padrão do servidor. Cada item é mapeado: `id` numérico vira string, `relatos`, posição arredondada (snapped), distância calculada no cliente a partir do centro, `criadoEm`. Itens com status desconhecido são ignorados. 400 e 429 levam ao estado de erro do mapa.
- **AC-17**: abrir a ficha de uma demanda faz um `GET /demandas/{id}` e mostra histórico e `numeroProtocolo`, com loading, erro e nova tentativa. Um 404 mostra "Esta demanda não está mais disponível". A ficha não mostra endereço inventado (Q2).

**Registro**
- **AC-18**: o rascunho guarda de 1 a 5 fotos. A 6ª fica bloqueada com aviso, dá para remover uma foto, e `completo` exige ao menos 1. Cada foto passa pela validação local: JPEG ou PNG pelos magic bytes, até 10 MiB cada e até 45 MiB no total; uma foto fora disso é recusada com mensagem pt-BR. A galeria usa `maxWidth/maxHeight` 2560 e `imageQuality` 85.
- **AC-19**: o envio faz `POST /ocorrencia` multipart com bearer e header `Idempotency-Key` (UUID). Vai uma parte `fotos` por foto, com o content type tirado dos bytes, mais `categoriaId`, `latitude`, `longitude` e `descricao` (sem trim). `precisaoGps` só vai quando está entre 0 e 10000. Com o pino ajustado vão `origemLocalizacao=PIN_AJUSTADO` e `latitudeGps/longitudeGps` (a leitura original); sem ajuste vai `GPS`, sem o par. Nunca vão `demandaExistenteId` nem `usuarioId`.
- **AC-20**: a mesma chave é reutilizada em "Tentar novamente" e na nova tentativa depois de 401. Uma chave nova é gerada quando a impressão digital do rascunho muda (categoria, lat, lng, número de fotos, descrição), depois de um sucesso e quando a identidade muda (vínculo, logout ou sessão nova). Um replay (`201` com `Idempotency-Replayed: true`) conta como sucesso, com o status devolvido.
- **AC-21**: as falhas de envio (422 `LOCALIZACAO_DESLOCADA`, 400/413 de foto, 409, 404 de categoria, 429 com `Retry-After`, 503, timeout) mostram as mensagens da tabela, preservam o rascunho e permitem nova tentativa com a mesma chave.
- **AC-22**: no modo real, `demandasSemelhantes` devolve `[]` sem requisição, e o fluxo existente ("0 semelhantes registra como novo") envia direto (Q1). O modo mock mantém a etapa.
- **AC-23**: em Detalhes, a descrição tem no máximo 2000 caracteres, com contador. O ajuste do pino fica limitado a 90 m da leitura do GPS, na tela e em `ReportDraftController` (Q4).
- **AC-24**: a tela de sucesso mostra o código como `RPR-XXXX-XXXX` e uma frase escolhida pelo `status` devolvido (tabela "Status e etapas"). No modo real não aparecem "somado" nem número de relatos.

**Código, acompanhamento e meus registros**
- **AC-25**: `normalizarCodigo` aplica trim e maiúsculas, tira um prefixo `RPR-`/`RPR `, remove traços e espaços e exige 8 caracteres de `0-9A-HJKMNP-TV-Z`. `O`, `I`, `L` e `U` são inválidos. `formatarCodigo` gera `RPR-XXXX-XXXX` e `mascararCodigo` gera `RPR-…XT`. A rota `/protocolos/:codigo` aceita as formas canônica e de exibição; uma entrada inválida gera a falha curada de "não encontrado" sem requisição. O mock passa a gerar códigos nesse formato.
- **AC-26**: `acompanhamento(codigo)` faz `POST /ocorrencia/consulta` com `{codigo}` canônico, bearer e `Content-Length`. Mapeia `statusOcorrencia`, `statusDemanda` (que pode ser `null`), `numeroProtocolo` (que pode faltar), `categoria`, datas, `linhaDoTempo` e `minha`. Um 404 vira `naoEncontrado` uniforme, e o 429 mostra a espera. Status desconhecido é tolerado.
- **AC-27**: o Acompanhamento mostra as etapas derivadas pela tabela "Status e etapas", sem fila, sem órgão e com `RESOLVIDA`/`REJEITADA`. "Ver no mapa" some quando não há `demandaId`. Meus registros tem um campo "Consultar código" que valida localmente antes de navegar.
- **AC-28**: Meus registros carrega `GET /me/ocorrencias?limite=20` e pede mais páginas com `cursor` até `proximoCursor` vir `null`. Tem os estados loading, vazio, erro, sucesso, carregando-mais e erro-ao-carregar-mais, e atualiza ao puxar para baixo e depois de um envio bem-sucedido. Um 400 de `cursor` recomeça da primeira página. O mock implementa o mesmo contrato.

**Conta e Google**
- **AC-29**: sem `GOOGLE_CLIENT_ID` (ou em modo mock), o botão Google aparece desabilitado com texto explicativo, nenhuma chamada Google acontece e o resto do app funciona. Uma sessão vinculada mostra `nome` e `email` vindos de `GET /me`; 403 significa "anônimo". "Sair" faz `POST /session/logout`, limpa o store, volta ao estado anônimo e reinicia a chave de envio; a próxima chamada cria uma sessão nova.
- **AC-30**: o vínculo Google pede o nonce (`POST /session/google/nonce` com bearer e `Content-Length: 0`), obtém o `idToken` pela interface `GoogleIdTokenProvider` e envia `POST /session/google` com `{idToken, refreshToken atual}`. Tudo roda sob o lock da sessão, para que nenhum refresh concorrente rotacione o token no meio. No sucesso, os dois tokens são trocados de forma atômica e a sessão fica marcada como vinculada. 401 `NAO_AUTENTICADO` faz refresh e uma nova tentativa (mesmo nonce, que sobrevive ao refresh). `TOKEN_GOOGLE_INVALIDO` mostra erro sem refresh. 409 mostra mensagem de conflito. 503 `LOGIN_GOOGLE_INDISPONIVEL` desabilita o botão até o fim da execução. O `idToken` nunca é guardado nem logado.

**Geral**
- **AC-31**: depois de cada tarefa, `bash .claude/harness/quality.sh --skip build` passa, a suíte não faz nenhuma requisição de rede real e nenhum commit é criado.

## Out of scope
- Painel do gestor; proxies de tiles e geocodificação (T15/T16 do backend); vínculo dos registros anteriores ao login (T14b, sem rota: "Levar os N registros" continua desabilitado).
- Polling e push do desfecho do matching (a tela de acompanhamento mostra o status atual quando é aberta); recarregar o mapa ao arrastar (o mapa continua recarregando por origem, como hoje); exibir `truncado`; endereço da demanda; ver as fotos enviadas.
- `integration_test` contra o backend real em CI. Web e desktop.

## Design
**Camadas.** `lib/core/api/`: `ApiConfig` (base `Uri`), `ApiClient` (sobre `http.Client`; monta URI com parâmetros repetidos, JSON, timeouts, parse do envelope para `ApiErro`), `api_erro.dart` e `falha_de_api.dart` (tabela `internalCode` → `ReparaFailure`, com contexto `leitura|envio|consulta|conta`). `lib/core/session/`: `SessionStore` (interface com `InMemorySessionStore` e, com QB1, `SecureSessionStore`), `SessionManager` (estado em memória com access e expiração; `Completer` único para criar e renovar; `exclusivo(fn)` como mutex do vínculo Google; contador `identidade` que incrementa em sessão nova, vínculo e logout), `AuthenticatedClient` (recebe uma fábrica de requisição, para recriar o multipart na nova tentativa, e aplica as regras de 401 de AC-9 a AC-12). Os DTOs com `fromJson` validado ficam em `lib/features/<feature>/data/api/` e são mapeados para o domínio. `HttpReparaRepository` em `lib/features/demands/data/http/`. Providers novos: `appConfigProvider` (override no bootstrap e nos testes), `httpClientProvider`, `apiClientProvider`, `sessionStoreProvider`, `sessionManagerProvider`. `reparaRepositoryProvider` escolhe mock ou HTTP por `AppConfig.mockMode`; o ADR-001 vira superseded pelo ADR-007.

**Config.** Defines novos: `API_BASE_URL` e `GOOGLE_CLIENT_ID` (público, o client id Web do servidor, usado como `serverClientId`). Quando `MOCK_MODE` não é definido (`bool.hasEnvironment`), o padrão é `!kReleaseMode && API_BASE_URL vazio`. O `releaseMockDisabledMessage` passa a pedir `API_BASE_URL`. Emulador Android: `--dart-define=MOCK_MODE=false --dart-define=API_BASE_URL=http://10.0.2.2:8090`. Aparelho físico: `adb reverse tcp:8090 tcp:8090` e `http://localhost:8090`. O app não reescreve `localhost` sozinho, porque com `adb reverse` o localhost é o certo. iOS simulador: `NSAllowsLocalNetworking` fica opcional e NOT RUN, já que não há Xcode; o release já recusa `http` pelo lado Dart.

**Timeouts e novas tentativas.** Leitura e sessão: 15 s. Upload: 90 s. Não há nova tentativa automática além da única depois de 401. O `POST /ocorrencia` só é repetido com a mesma chave. 429 e 503 não são repetidos sozinhos: a falha leva `retryAfter`, e a UI mostra a espera.

**Mapeamento de erros** (BC, catálogo `internalCode`):
| internalCode / causa | ReparaFailure | Mensagem (resumo) |
|---|---|---|
| `VALIDACAO_FALHOU` (com `campos`), `CORPO_ILEGIVEL`, `PARAMETRO_*`, `PARTE_AUSENTE`, `MULTIPART_INVALIDO`, `REQUISICAO_INVALIDA`, `TIPO_MIDIA_*`, `METODO_NAO_PERMITIDO`, `CORPO_MUITO_GRANDE` | `requisicaoInvalida` | "Algum dado não foi aceito. Revise e tente novamente." |
| `TIPO_IMAGEM_NAO_SUPORTADO`, `IMAGEM_INVALIDA`, `ARQUIVO_MUITO_GRANDE` | `fotoInvalida` | "Uma das fotos não pôde ser usada. Use JPEG ou PNG menor." |
| `NAO_AUTENTICADO` (depois das regras de sessão) | `sessaoInvalida` | "Sua sessão expirou. Tente novamente." |
| `ACESSO_NEGADO` | `acessoNegado` (em `GET /me` significa anônimo) | — |
| `RECURSO_NAO_ENCONTRADO` | `naoEncontrado` (consulta: texto uniforme; envio: "Categoria indisponível") | por contexto |
| `CONFLITO` | `conflito` (envio: chave já usada com outros dados ou outra identidade; Google: conta não vinculável) | por contexto |
| `LOCALIZACAO_DESLOCADA` | `localizacaoDeslocada` | "O local marcado está longe demais da sua posição." |
| `LIMITE_EXCEDIDO` | `limiteExcedido(retryAfter)` | "Muitas tentativas. Aguarde N s." |
| `SERVICO_INDISPONIVEL` | `servicoIndisponivel(retryAfter?)` | "Serviço indisponível. Tente em instantes." |
| `TOKEN_GOOGLE_INVALIDO` / `LOGIN_GOOGLE_INDISPONIVEL` | `loginGoogleFalhou` / `loginGoogleIndisponivel` | — |
| `ERRO_INTERNO`, 5xx sem código | `servidor` | "Erro no servidor. Tente novamente." |
| sem envelope ou código desconhecido | pelo status: 400 requisição, 401 sessão, 403 acesso, 404 não encontrado, 409 conflito, 413 foto, 429 limite, 5xx servidor, outro desconhecida | — |
| rede / timeout / parse | `semConexao` / `tempoEsgotado` / `respostaInvalida` | — |
`kProtocoloNaoEncontrado` passa a ser `naoEncontrado`. Os tipos atuais continuam (o mock os usa).

**Mapeamento da interface para as rotas**
| Método | Rota (BC) | Lacuna e decisão |
|---|---|---|
| `categorias()` | `GET /categorias` | `raioMatchingMetros` não é exposto: vira `int?`, e o mock mantém o valor |
| `demandasProximas(centro, raio)` | `GET /demandas` (bbox) | `tituloExibicao` = nome da categoria; `enderecoFormatado` vira opcional (Q2); distância calculada no cliente; posição arredondada |
| novo `demandaDetalhe(id)` | `GET /demandas/{id}` | histórico e protocolo saem da lista e vão para a ficha |
| `demandasSemelhantes(draft)` | — (não existe) | modo real: `[]` sem requisição (Q1) |
| `registrarOcorrencia(draft, {required chaveIdempotencia, demandaExistenteId})` | `POST /ocorrencia` | `demandaExistenteId` nunca vai na requisição (não existe no contrato). `ResultadoEnvio`: `statusOcorrencia` novo; `demandaId`/`relatosTotais`/`somadoAExistente` viram opcionais, só do mock |
| `acompanhamento(codigo)` | `POST /ocorrencia/consulta` | modelo novo (abaixo); sem fila, órgão, relatos nem `demandaId` |
| novo `minhasOcorrencias({cursor})` | `GET /me/ocorrencias` | `PaginaOcorrencias(itens, proximoCursor)`; substitui a lista em memória |
| conta (fora do repositório, `ContaRepository`) | `GET /me`, `POST /session/logout`, `/session/google/nonce`, `/session/google` | — |

**Status e etapas** (o domínio ganha `StatusOcorrencia` com `desconhecido`; `StatusDemanda` não muda, e um valor desconhecido vira `null`). Etapas, com o texto padrão de Q3: 1 "Recebido" (data = evento `RECEBIDA`); 2 "Em análise" (`PROCESSANDO`/`EM_REVISAO`, sem data); 3 "Demanda aberta" ou "Somado a uma demanda" (`NOVA_DEMANDA`/`ASSOCIADA`, data = evento `ABERTA` posterior ou o `atualizadoEm`); 4 "Em andamento" (evento `EM_ANDAMENTO`); 5 "Resolvida" ou "Rejeitada" (eventos terminais). Eventos de demanda anteriores ao `RECEBIDA` não viram etapa. Frase do sucesso: `RECEBIDA`/`PROCESSANDO` → "Recebemos seu registro. Vamos verificar se já existe uma demanda igual."; `ASSOCIADA` → "Somado a uma demanda existente."; `NOVA_DEMANDA` → "Nova demanda aberta."; `EM_REVISAO` → "Em análise pela equipe."

**Sessão: fluxo.** `token()`: com um access válido por mais de 60 s, devolve-o. Senão, com refresh no store, faz `refresh` (single-flight). Senão faz `criarAnonima` (single-flight). Na rotação, o refresh novo é gravado no store antes de concluir o `Completer`. Se a gravação falhar, os tokens seguem em memória e a falha vai sanitizada para `FlutterError.reportError`. O logout revoga a sessão no servidor (best effort), limpa o store, incrementa `identidade` e faz `signOut` no Google quando houver. O vínculo roda em `exclusivo`.

**Alternativas.** Interceptar no nível do `http.Client` (subclasse de `BaseClient`) foi descartado porque o `StreamedRequest` multipart não pode ser reenviado; a fábrica de requisição resolve isso. `dio` foi descartado porque seria uma dependência nova e o `http` já está no projeto.

## Tasks
Sem commit em nenhuma tarefa. Antes de cada tarefa, o orquestrador registra em Progress a lista de arquivos que o implementer vai tocar, para o reviewer separar o diff novo das ~113 mudanças anteriores.

| ID | Title | Files | ACs | Depends on | Level | Model | Done when |
|---|---|---|---|---|---|---|---|
| T0 | Sincronizar `docs/API_CONTRACT.md` do front com o BC (só fatos, com fonte) | `docs/API_CONTRACT.md` | — | aprovação | S | `contract-auditor` | arquivo reflete o BC; sem UNKNOWN resolvido por palpite |
| T1 | Config: `API_BASE_URL`, `GOOGLE_CLIENT_ID`, padrão de `MOCK_MODE`, validações, `appConfigProvider`, mensagem de release | `core/config/app_config.dart`, `app/bootstrap.dart`, `demands_providers.dart`, testes | AC-1, AC-2 | — | M | sonnet | testes de config e bootstrap verdes |
| T2 | Cleartext só em dev (Android, network security config em debug/profile) | `android/app/src/{debug,profile}/AndroidManifest.xml`, `.../res/xml/network_security_config.xml` | AC-3 | — | M | sonnet | main sem cleartext; o emulador alcança `10.0.2.2:8090` (checklist) |
| T3 | `ReparaFailure` novos tipos + `ApiErro` + tabela de mapeamento | `repara_failure.dart`, `core/api/api_erro.dart`, `core/api/falha_de_api.dart`, testes | AC-4, AC-13 | — | M | sonnet | teste por tabela cobre todo o catálogo |
| T4 | Código de rastreio: normalizar/formatar/mascarar/validar; mock gera 8 caracteres Crockford; rota | `core/formatting/codigo_protocolo.dart`, `mock_repara_repository.dart`, `tracking_providers.dart`, testes afetados | AC-25 | QB3 | M | sonnet | testes de código e rota verdes |
| T5 | `ApiClient` base (URI, JSON, timeouts e abort, envelope, saneamento de exceções) | `core/api/api_client.dart`, `api_config.dart`, testes com `MockClient` | AC-5, AC-13 | T1, T3 | M | sonnet | asserts de método, path, headers e mapeamento |
| T6 | Sessão: `SessionStore` em memória, UUID v4 local, `SessionManager` (single-flight, rotação, renovação proativa, `exclusivo`, `identidade`), `AuthenticatedClient` (401 → uma nova tentativa) | `core/session/**`, providers, testes | AC-6 a AC-13 | T5 | L | sonnet | testes de concorrência com contagem de chamadas; `security-reviewer` (opus) sem High |
| T7 | `SecureSessionStore` + regra de backup do Android | `core/session/secure_session_store.dart`, `pubspec.yaml`, `AndroidManifest.xml` (main) | AC-14 | T6, **QB1** | L | sonnet | teste com storage fake; `security-reviewer` (opus) |
| T8 | Mapa (domínio, mock, UI): `Categoria.raio?`, `enderecoFormatado?`, `demandaDetalhe`, ficha carrega o detalhe | `categoria.dart`, `demanda_proxima.dart`, interface, mock, `demand_sheet.dart`, provider de detalhe, testes | AC-15, AC-17 | T3 | M | sonnet | widget tests da ficha com os 3 estados |
| T9 | `HttpReparaRepository` de leitura (categorias, demandas por bbox, detalhe) + troca mock/HTTP no provider | `demands/data/http/**`, `demands/data/api/*_dto.dart`, `demands_providers.dart`, testes | AC-1, AC-15, AC-16, AC-17 | T6, T8 | M | sonnet | testes com `MockClient` dos parâmetros e do mapeamento |
| T10 | Rascunho com 1 a 5 fotos, validação local, parâmetros da galeria, UI de miniaturas e adicionar/remover | `report_draft_state.dart`, `report_draft_controller.dart`, `nova_ocorrencia_draft.dart`, `image_picker_gateway.dart`, `capture_page.dart`, `details_photo_card.dart`, testes | AC-18 | — | M | sonnet | widget tests do limite e da remoção |
| T11 | Envio (app): chave de idempotência e seu ciclo de vida, `ResultadoEnvio` remodelado, frase do sucesso por status, limite de 2000 caracteres, pino a 90 m, semelhantes `[]` no modo real | `report_submission_controller.dart`, `resultado_envio.dart`, `success_page.dart`, `details_page.dart`, `ajuste_pino.dart`, interface, mock, testes | AC-20, AC-22, AC-23, AC-24 | T4, T10 | M | sonnet | testes do controller (chave reutilizada ou nova) |
| T12 | HTTP do envio: multipart, campos, headers, replay, erros | `demands/data/http/**`, DTO, testes | AC-19, AC-20, AC-21 | T9, T11 | L | sonnet | asserts por parte multipart e por header; `security-reviewer` (opus) |
| T13 | Acompanhamento (domínio, UI, mock): modelo novo, etapas derivadas, sem fila/órgão, "Ver no mapa" condicional, campo "Consultar código" | `acompanhamento_demanda.dart`, `status_ocorrencia.dart`, `protocol_detail_page.dart`, `protocol_timeline.dart`, `protocol_summary_card.dart`, `my_protocols_page.dart`, mock, testes | AC-27 | T4 | M | sonnet | widget tests de cada combinação de status |
| T14 | HTTP da consulta por código | `demands/data/http/**`, DTO, testes | AC-26 | T9, T13 | M | sonnet | testes 200, 404, 429 e status desconhecido |
| T15 | Meus registros paginado (controller, página, mock, HTTP) | `meus_protocolos_controller.dart`, `tracking_providers.dart`, `my_protocols_page.dart`, interface, mock, HTTP, testes | AC-28 | T9, T13 | M | sonnet | testes de paginação e dos estados |
| T16 | Conta: `ContaController` (anônimo ou vinculado), `GET /me`, sair, gating do Google, `AcessoController` integrado | `account/**`, `report_submission_controller.dart` (ouvir `identidade`), testes | AC-29, AC-20 | T6, T9 | L | sonnet | widget tests da Conta; `security-reviewer` (opus) |
| T17 | Vínculo Google sem plugin: `GoogleIdTokenProvider` (interface), chamadas de nonce e vínculo sob `exclusivo`, erros | `account/data/**`, `core/session/session_manager.dart`, testes com fakes | AC-30 | T16 | L | sonnet | testes de corrida refresh × vínculo; `security-reviewer` (opus) |
| T18 | Adapter `google_sign_in` + config nativa (Android OAuth/SHA-1, iOS URL scheme) | `account/data/google_sign_in_provider.dart`, `pubspec.yaml`, `android/`, `ios/Runner/Info.plist` | AC-29, AC-30 | T17, **QB2**, client id real | L | sonnet | build debug OK; vínculo real no checklist de aparelho |
| T19 | Docs: ADR-007 (cliente HTTP e sessão), notas nos ADR-001/003/004, PROJECT_CONTEXT, DEVICE_CHECKLIST (backend local, emulador, adb reverse), comandos de execução | `docs/DECISIONS.md`, `docs/PROJECT_CONTEXT.md`, `docs/DEVICE_CHECKLIST.md`, `README.md` | AC-31 | T1 a T17 | S | haiku | docs batem com o código |

Ordem: T0 → T1, T2, T3, T4, T10 (independentes) → T5 → T6 → T7 (se QB1) → T8 → T9 → T11 → T12 → T13 → T14 → T15 → T16 → T17 → T18 (se QB2) → T19. Revisão: `reviewer` depois de {T1 a T5}, {T8 a T12}, {T13 a T15}, {T16 a T18}; `security-reviewer` (opus) depois de T6, T7, T12, T16, T17 e T18.

## Test plan
- Unidade (`MockClient` de `package:http/testing.dart` e relógio fake): config (AC-1, AC-2); mapeamento de erros por tabela (AC-4); saneamento (AC-5, AC-13); sessão com concorrência (`Future.wait` de N chamadas e contagem de `/session/refresh`) (AC-6 a AC-12); DTOs com JSON válido, sem campo, com tipo errado e com enum desconhecido (AC-15, AC-16, AC-26, AC-28); multipart (AC-19); chave (AC-20); código (AC-25); vínculo (AC-30).
- Widget: ficha (AC-17), fotos (AC-18), Detalhes (AC-23), sucesso (AC-24), acompanhamento (AC-27), meus registros (AC-28), conta (AC-29). O `pumpApp` continua em modo mock por padrão.
- Fluxo: `test/integration_like/report_flow_test.dart` continua verde no mock. Um cenário novo roda o fluxo com `HttpReparaRepository` + `MockClient` (envio com refresh no meio).
- Manual (DEVICE_CHECKLIST, NOT RUN até alguém executar): emulador contra o backend local (sessão, envio de 5 fotos, consulta, paginação), aparelho com `adb reverse`, Google real (T18) e release recusando `http`.

## Risks and mitigations
- **Perda do refresh na rotação** (processo morto entre a resposta e a gravação): na próxima abertura cai em sessão nova e, se a conta estava vinculada, o vínculo se perde neste aparelho. Mitigação: gravar antes de qualquer outro uso e documentar como risco residual.
- **Sem QB1** (store em memória): cada execução cria um dispositivo novo, "Meus registros" só mostra a execução atual e o limite de 5 sessões por aparelho não chega a atuar. Serve só para desenvolvimento; o release exige QB1.
- **`installationId` equivale a uma credencial**: nunca é logado nem vai a `toString`, e só é enviado a `/session/anonymous`.
- **Código com 40 bits** (BC "Tracking code") contra os 80 ou mais pedidos pelo ADR-004: o servidor compensa com lockout. O cliente valida o formato localmente para não gastar as 5 tentativas. Registrar a divergência no ADR-004 (Q6).
- **Vazamento de coordenadas em exceções**: a `ClientException` traz a URI com o bbox. Por isso ela nunca é repassada (AC-5).
- **`Content-Length` em `/consulta` e `/nonce`**: o `IOClient` deve enviar o header para corpos de tamanho conhecido, mas isso não foi verificado em runtime (RT). O checklist do emulador confirma.
- **Tudo no backend é RT** (BC: nunca rodou em PostgreSQL). Os primeiros testes manuais podem achar divergências; elas vão para o BC via contract-auditor, nunca como palpite no app.
- **Reescrita de testes** dos campos de demonstração (fila, órgão, `REP-DEMO-`, somado/relatos, foto única): sem aprovação, isso pareceria enfraquecimento (QB3).
- **Working tree sujo**: o reviewer pode confundir as mudanças antigas com as novas. Mitigação: lista de arquivos por tarefa em Progress e recomendação de o dono commitar o trabalho anterior antes de T1 (Q7).
- **`applicationId` `com.example.repara`**: o OAuth Android do Google exige pacote e SHA-1, e um placeholder pode inviabilizar T18 (Q8 do ADR-005).
- **HEIC da galeria no iOS**: nem sempre vira JPEG sem redimensionamento. A validação local recusa com mensagem; conferir em aparelho.

## Rollout
- Modo mock continua sendo o padrão de debug sem `API_BASE_URL`, então nada muda para quem não define a URL. O release exige `API_BASE_URL` https ou `MOCK_MODE=true`.
- O backend precisa estar rodando localmente (porta 8090, PostgreSQL, S3, `SECURITY_JWT_SECRET`, `VOYAGE_API_KEY`). `GOOGLE_CLIENT_ID` é opcional nos dois lados.

## Assumptions
- A1 (Q1): sem endpoint de semelhantes, o modo real pula a etapa usando a regra existente de "0 semelhantes". O matching é do servidor, e o resultado aparece no status.
- A2: `versaoSistema` e `versaoAplicativo` não são enviados (opcionais no BC; evita `package_info_plus`/`device_info_plus` e reduz fingerprinting). `plataforma` vem de `defaultTargetPlatform`.
- A3: UUID v4 gerado localmente com `Random.secure()` (sem o pacote `uuid`). A compressão de fotos usa os parâmetros do `image_picker` e o `ResolutionPreset.high` atual (sem pacote de compressão).
- A4: o cliente não usa o texto `message`/`description` do servidor; as mensagens são do app, por `internalCode`.

## Open questions
| # | Question | Blocking? | Owner | Answer |
|---|---|---|---|---|
| QB1 | Aprovar `flutter_secure_storage` (refresh token, `installationId`, flag de vínculo) + `allowBackup=false`/regras de backup? Alternativa sem dependência: store em memória (sessão por execução, só para dev). Escrever um canal nativo próprio para Keystore/Keychain é desaconselhado (código nativo sensível novo) | Sim (T7, release) | dono | |
| QB2 | Aprovar `google_sign_in` (major atual, API do nonce a conferir no código do pacote) e a config nativa? Não há alternativa razoável sem dependência. Sem aprovação, T18 fica fora, o botão segue desabilitado e T17 é entregue testado com fakes | Sim (T18) | dono | |
| QB3 | Aprovar a reescrita e remoção dos testes dos campos e fluxos de demonstração que mudam (fila, órgão, etapas, `REP-DEMO-NNNNNN`, somado/relatos, foto única, lista em memória)? | Sim (T4, T10, T11, T13, T15) | dono | |
| Q1 | Pular Semelhantes no modo real (A1)? | Não | produto | padrão: sim |
| Q2 | Ficha sem endereço: mostrar "Local aproximado · N m" no lugar? | Não | produto | padrão: sim |
| Q3 | Textos das etapas e das frases (tabela "Status e etapas") | Não | produto | padrão: os da tabela |
| Q4 | Limite do pino em 90 m (margem pedida pelo BC) | Não | produto | padrão: sim |
| Q5 | Pular a tela Entrar quando já há sessão guardada (depende de QB1)? | Não | produto | padrão: sim, só com QB1 |
| Q6 | Aceitar o código de 40 bits e atualizar o ADR-004? | Não | produto/backend | padrão: registrar a divergência |
| Q7 | O dono commita o trabalho anterior antes de T1, para que os diffs fiquem limpos? | Não | dono | recomendado |

## Progress
- Estado em 2026-11-22 (fim de T19, escrito a partir do código do working tree; nenhum teste contra o backend real foi executado): T0 (contrato sincronizado) a T17 implementadas: config e `AppConfigError` (T1), cleartext só em debug/profile (T2), falhas e `ApiErro` (T3), código `RPR-XXXX-XXXX` (T4), `ApiClient` (T5), sessão com single-flight (T6), `SecureSessionStore` com `allowBackup="false"` (T7), mapa e ficha (T8, T9), rascunho com 1 a 5 fotos (T10), chave de idempotência (T11), multipart (T12), consulta (T14), Meus registros paginado com `MeusRegistrosController` no lugar de `MeusProtocolosController` (T13, T15), conta e logout (T16) e vínculo Google com fake (T17). T18 (adapter `google_sign_in`) em andamento por outro agente. T19 (docs): ADR-007, PROJECT_CONTEXT, ARCHITECTURE, README, API_CONTRACT; `DEPENDENCIES.md` e `DEVICE_CHECKLIST.md` ficam com T18. Docs históricos (`IMPLEMENTATION_SPEC.md`, `IMPLEMENTATION_PROGRESS.md`) marcados como superseded, sem reescrita.
- Falta: validação em emulador e aparelho (checklist, NOT RUN), `GOOGLE_CLIENT_ID` real, `applicationId` definitivo, itens de backend (M4, V10/T14b, exclusão de conta), painel do gestor (adiado), Q5 (pular Entrar com sessão guardada) e o conflito de evidência sobre a execução do backend em PostgreSQL (ver `docs/API_CONTRACT.md`, Open questions).
- 2026-11-22: dono aprovou QB1 (`flutter_secure_storage`), QB2 (`google_sign_in`), QB3 (reescrita dos testes de demonstração) e commitou o trabalho anterior (Q7 atendida). Tarefas não commitam (o dono não pediu commit no app para esta spec).
- Revisão de T1–T5 e T10 (2026-11-22): 1 High, 3 Medium, 4 Low, sem vazamento de dado sensível. Pendências: **H1** (obrigatório em T9): `reparaRepositoryProvider` deve escolher HTTP quando `!mockMode`; até lá, `API_BASE_URL` sem `MOCK_MODE` abriria o app com dados mock sem selo, e nada pode ser liberado antes de T9. **M2/M3** (depois de T6, em `api_client.dart`): construir a requisição dentro do `try`, capturar `on Object` mapeando para falha sanitizada, e testes com `Error` lançado, exceção na construção e `Retry-After` em HTTP-date. M1, L1, L2 em correção.
- Lote 1 (arquivos disjuntos): T0 `docs/API_CONTRACT.md`; T1 `lib/core/config/app_config.dart`, `lib/app/bootstrap.dart`, `lib/features/demands/application/demands_providers.dart` + testes; T2 `android/app/src/{debug,profile}/**`; T3 `repara_failure.dart`, `lib/core/api/api_erro.dart`, `lib/core/api/falha_de_api.dart` + testes.
