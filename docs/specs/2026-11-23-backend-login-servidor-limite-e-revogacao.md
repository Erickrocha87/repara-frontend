---
title: Backend para o login do servidor (B1): contrato, limite de tentativas, revogação e auditoria
status: draft
approved-by:
level: L (escrita no formato compacto pedido; ver Complexity)
created: 2026-11-23
areas: [backend (proposta; repo C:\repara\backend\repara-backend), web-painel (adaptador; repo C:\repara\frontend\repara-web)]
---
# Login do servidor público no backend (lacuna B1)

## Summary
O painel do gestor (spec `2026-11-22-painel-gestor-web.md`) já tem sessão BFF, tela Entrar e logout contra um repositório demo, mas o backend **não tem** login de gestor (BC "Routes at a glance": "`gestor` login" não existe; "Open questions": `UNKNOWN`). Esta spec detalha B1 como **PROPOSTA** de contrato e os requisitos que o painel empurrou para o backend: a decisão 7 (`repara-web/docs/RELATORIO_DECISOES.md`: o BFF **não** limita tentativas, porque atrás de proxy o IP é UNKNOWN e um contador em memória enganaria) e a decisão 10 (revogação no logout é best effort; o selo é stateless; mitigação = TTL curto exigido do backend). Também define como o BFF repassa o IP do cliente e o que ele chama. Nada aqui é fato do backend, exceto o que cita código.

**Fontes.** **BC** = `C:\repara\backend\repara-backend\docs\API_CONTRACT.md` (seção). **J:** = `src/main/java/com/repara/`, **R:** = `src/main/resources/` do backend (lidos em 2026-11-23). **W:** = `C:\repara\frontend\repara-web\` (`src/server/session/README.md`, `src/server/painel/README.md`, `docs/DECISIONS.md` ADR-002/005, `docs/RELATORIO_DECISOES.md`).

## Complexity
| Logic | Blast radius | Novelty | Sensitivity | Ambiguity | Verification | Total | Level |
|---|---|---|---|---|---|---|---|
| 2 | 2 | 1 | 2 | 1 | 2 | 10 | L |

- Logic 2: lockout em três chaves, sessão com expiração ociosa e absoluta, equalização de tempo, dois tipos de token na mesma cadeia de segurança.
- Blast 2: contrato público novo, migration em banco persistente, front (BFF) e back.
- Novelty 1: adapta padrões existentes (`PoliticasLimite`, `IpClienteResolver`, `SessaoAutenticacaoService`, `RefreshTokenCodec`); o segundo tipo de principal é novo.
- Sensitivity 2: autenticação de servidores, senhas, sessões, auditoria com dado pessoal.
- Ambiguity 1: Q1 (papel `USUARIO` na tabela `gestor`) e Q9 (cadastro/senha) seguem abertas, cobertas por suposições.
- Verification 2: só verificável de ponta a ponta com PostgreSQL e o painel real (todo fato do backend é `RT`, BC "How to read this file").

## Fatos do backend usados (A)
- Cadeia: `J:config/SecurityConfig#securityFilterChain` (CSRF desligado, `STATELESS`, `denyAll` por padrão; rotas de cidadão exigem `ANONIMO`, `GET /me` exige `USUARIO`). Bearer ignorado só em `POST /session/anonymous|refresh` por casamento exato (`J:security/RotasPublicasBearerTokenResolver`).
- Token de dispositivo: JWT HS256 com `tipo`, `sid`, `authorities`; autoridades re-derivadas da linha da sessão a cada requisição, nunca confiadas do token; falha = 401 constante; banco fora = 503 (`J:security/JwtService#gerarAccessToken`, `J:security/SessaoJwtAuthenticationConverter`, `J:service/SessaoAutenticacaoService#autenticar`). `SessaoAutenticacaoService` recusa `tipo` diferente de `ANONIMO`.
- Segredo opaco: 32 bytes aleatórios, só o SHA-256 guardado (`J:security/RefreshTokenCodec`). TTLs em `J:config/JwtProperties` (`PT15M`, `P90D`, `P180D`).
- Limites: janela fixa em memória, **uma instância**, zera no restart, teto de chaves fecha para chaves novas (`J:limite/LimitadorEmMemoria`). Padrão de lockout = `exigirSemContar` nas chaves de falha antes de qualquer trabalho, depois `exigir` nas taxas; falhas com `registrar` (`J:limite/PoliticasLimite#exigirLoginGoogle`, `#registrarFalhaLoginGoogle`; IP com lockout de 40/h por causa de NAT). Chaves com credencial passam por SHA-256 e nunca vão para log (`PoliticasLimite#hash`). 429 com `Retry-After` ≥ 1 e `no-store` (`J:limite/LimiteRespostaWriter#limiteExcedido`). Corpo sem `Content-Length` ou acima do teto = 413 e conta como falha (`J:limite/LimiteCorpoLoginGoogleFilter`).
- IP do cliente: par do socket, a menos que o par esteja em `repara.limites.proxies-confiaveis` (vazio por padrão, `R:application.yaml`); então `X-Forwarded-For` é lido da direita, pulando proxies confiáveis; entrada malformada invalida o cabeçalho; IPv6 por /64; nunca logar (`J:limite/IpClienteResolver#resolver`). Aviso único na subida se a lista estiver vazia fora de `local|dev|test` (`J:limite/AvisoProxiesConfiaveis`).
- Gestor: tabela `gestor (nome_usuario UQ, nome, email UQ exato, hash_senha NOT NULL, papel CHECK USUARIO|SERVIDOR_PUBLICO)` (`R:db/migration/V2__identidade_e_categoria.sql`, `J:entity/Gestor`, `J:enums/Papel`); `GestorRepository` só tem `findByNomeUsuario`. Não há índice em `lower(email)` para `gestor`. Nenhum `PasswordEncoder` no código; `spring-boot-starter-security` está no `pom.xml` (traz `spring-security-crypto`, com BCrypt; Argon2 exigiria BouncyCastle = dependência nova).
- Erros: envelope `StandardError` e catálogo `ErrorCode` (constantes nunca renomeadas ou reaproveitadas; BC "Error envelope"). Purga diária de sessões às 03:30 (`J:service/SessaoPurga`). Última migration: V9; V10 está reservada em texto para T14b, que não existe (BC "Open questions").

## Acceptance criteria
**Login (`POST /gestor/sessao`, PROPOSTA)**
- **AC-1**: rota pública (`permitAll`), `application/json` (outro tipo: 415), `Content-Length` obrigatório e corpo ≤ 1024 bytes (senão `413 CORPO_MUITO_GRANDE`). O `Authorization` é ignorado nela, por casamento exato de método e caminho, como nas rotas de sessão. Corpo: `{ "email", "senha" }`. `email` obrigatório, normalizado (trim e minúsculas `Locale.ROOT`), até 160 caracteres. `senha` obrigatória, 1 a 128 caracteres e até 72 bytes UTF-8 (limite do BCrypt). Violação: `400 VALIDACAO_FALHOU` com `campo`, sem ecoar o valor.
- **AC-2**: sucesso `200`, `Cache-Control: no-store`: `{ "accessToken", "accessTokenExpiraEm", "gestor": { "nome", "papel" } }`. `accessTokenExpiraEm` é a expiração **absoluta** da sessão. Não há refresh token nem rota de refresh. Nunca voltam: id do gestor, `nome_usuario`, e-mail, hash.
- **AC-3**: e-mail desconhecido, senha errada e papel diferente de `SERVIDOR_PUBLICO` (A2, Q1) dão a **mesma** resposta `401` com o `internalCode` novo `CREDENCIAIS_INVALIDAS` e o mesmo corpo e cabeçalhos. Teste: os três casos são iguais byte a byte.
- **AC-4** (tempo): todo caminho que chega à verificação faz exatamente **uma** chamada a `PasswordEncoder#matches`. O e-mail desconhecido usa um hash fictício gerado na subida com o mesmo encoder e o mesmo custo. Teste: um encoder espião conta uma chamada por caso de AC-3. A medição de tempo real fica no teste manual.
- **AC-5**: o hash é do `DelegatingPasswordEncoder` do Spring Security, com BCrypt como padrão (prefixo `{bcrypt}`, cabe em `varchar(255)`), sem dependência nova. Um hash legado sem prefixo ou ilegível conta como credencial inválida, sem 500.

**Limite de tentativas e lockout**
- **AC-6**: a ordem é a do login Google. (1) Lockouts sem contar: a chave `(hash(email), ip)` com 5 falhas em 15 min, a chave `hash(email)` com 10 falhas em 1 h vindas de qualquer IP e o `ip` com 40 falhas em 1 h. (2) Taxas: 10 por minuto por IP e 10 por minuto por `hash(email)`. Tudo isso roda antes de ler o banco ou calcular hash. Os valores são padrões ajustáveis em `repara.limites.login-gestor.*` e não fazem parte do contrato.
- **AC-7**: contam como falha o `401 CREDENCIAIS_INVALIDAS`, que alimenta as três chaves, e os 400/413/415 do corpo, que alimentam só a chave de IP. Não contam: 429, 5xx e o sucesso.
- **AC-8**: a chave usa o e-mail **normalizado**, exista a conta ou não. Por isso o lockout e o 429 se comportam igual para conta existente e inexistente. Num e-mail bloqueado, o 429 sai sem verificar a senha, mesmo que ela esteja certa. Teste: um e-mail inexistente e um existente chegam ao 429 na mesma tentativa.
- **AC-9**: o 429 é `LIMITE_EXCEDIDO` com `Retry-After` (≥ 1, segundos até o fim da janela) e `no-store`, escrito por `LimiteRespostaWriter`. O e-mail e o IP nunca vão para log nem para chave sem hash (o IP já é normalizado pelo resolver).

**IP do cliente via BFF**
- **AC-10** (backend, deploy): o endereço de saída do BFF entra em `repara.limites.proxies-confiaveis`, junto com o proxy de entrada do próprio backend, se houver. O código do resolver não muda. Teste: com o par confiável e `X-Forwarded-For: 203.0.113.9`, a chave de IP é `203.0.113.9`. Com o par não confiável, a chave é o par.
- **AC-11** (painel): o BFF calcula o IP do cliente só a partir do `X-Forwarded-For` que o proxy dele adiciona, pegando a N-ésima entrada da direita, com N = `PAINEL_PROXY_SALTOS_CONFIAVEIS` (inteiro 0 a 5, padrão 0). A entrada precisa ser um literal IPv4 ou IPv6; caso contrário, nenhum IP. Com N = 0 ou sem IP válido, o BFF **não envia** o cabeçalho. Assim o backend usa o IP do BFF (um balde compartilhado, que falha para o lado de limitar), e as chaves por e-mail continuam valendo. Quando há IP, o BFF envia `X-Forwarded-For: <ip>` montado por ele, sem repassar nada do navegador (requisito 4 de W:`src/server/painel/README.md`). O IP nunca vai para log.

**Sessão, logout e revogação**
- **AC-12**: o token é um JWT HS256, opaco para o BFF, com `tipo=GESTOR`, `sid` = id de `sessao_gestor`, `authorities=["SERVIDOR_PUBLICO"]` e `exp` = expiração absoluta. Ele **não** rota. Em cada requisição, a sessão é carregada por `sid` e precisa existir, não estar revogada, estar dentro de 30 min de ociosidade e de 8 h absolutas (relógio do servidor, sem tolerância) e pertencer a um gestor que ainda tenha papel `SERVIDOR_PUBLICO`. As autoridades vêm da linha do banco. Toda falha dá `401 NAO_AUTENTICADO` com o mesmo corpo, e banco fora dá `503 SERVICO_INDISPONIVEL`, como no `SessaoAutenticacaoService`. `ultimo_uso_em` só é regravado quando tem mais de 1 min.
- **AC-13**: separação de autoridades. Um token de gestor nunca tem `ANONIMO` nem `USUARIO`, e um token de dispositivo nunca tem `SERVIDOR_PUBLICO`. Testes de cadeia: o token de gestor em `POST /ocorrencia`, `GET /categorias` e `GET /me` dá 403; o token de dispositivo em `GET /gestor/me` e `POST /gestor/sessao/encerrar` dá 403; sem token dá 401.
- **AC-14**: `GET /gestor/me` devolve `200 { "nome", "papel" }` com `no-store`, limitado a 120 por minuto por sessão. `POST /gestor/sessao/encerrar` (sem corpo) revoga a sessão do token (`revogado_em`) e devolve `204`. Uma segunda chamada com o mesmo token dá 401. A revogação vale já na requisição seguinte, inclusive para cópias do cookie.
- **AC-15**: cada gestor tem no máximo 5 sessões vivas. Criar uma sexta revoga a mais antiga. Sessões mortas são purgadas pelo job diário no mesmo padrão de `SessaoPurga`.

**Auditoria**
- **AC-16**: a tabela `registro_acesso_gestor` recebe uma linha por `LOGIN_SUCESSO`, `LOGIN_FALHA` (só os 401 de AC-3) e `LOGOUT`. Colunas: `evento`, `em`, `gestor_id` (nulo se o e-mail não existe), `sessao_gestor_id` (nulo na falha) e `ip_hmac` (HMAC-SHA256 do IP normalizado com uma chave própria; nulo se a chave não estiver configurada). Nunca entram: e-mail digitado, senha, hash, token, `User-Agent`. O sucesso grava na mesma transação da sessão. A falha grava em best effort: se o insert der erro, a resposta continua `401`, e o log registra só o nome do evento.
- **AC-17**: as rejeições 429 não viram linha. Um medidor global de falhas por minuto registra **um** aviso (nome da política e contagem) quando passa do limiar, como em `PoliticasLimite#registrarConsultaNaoEncontrada`.
- **AC-18**: nenhum log ou mensagem de erro contém e-mail, senha, token, hash, IP ou `sid`. Teste com valores sentinela nos logs capturados.

**Painel (BFF)**
- **AC-19**: o adaptador HTTP de `AutenticacaoGestor` (T15/B1) mapeia assim: `CREDENCIAIS_INVALIDAS` vira `credenciaisInvalidas`. Só esse código produz essa falha: um 401 sem código ou com `NAO_AUTENTICADO` no login vira `servidor`, para que uma rota ausente nunca apareça como "senha errada". `LIMITE_EXCEDIDO` vira `limiteExcedido(segundos do Retry-After)`. 503 vira `servicoIndisponivel`, e rede ou timeout viram `semConexao`/`tempoEsgotado`. `expiraEm` do domínio = `accessTokenExpiraEm`. O cookie recebe `Max-Age` ≤ esse valor (AC-7 da spec do painel). `gestorAtual` chama `GET /gestor/me`, e `encerrar` chama `POST /gestor/sessao/encerrar`, tratando o 401 como "já encerrada" (sucesso).
- **AC-20**: o logout continua sem bloquear (AC-9 da spec do painel, limite de 5 s), e o cookie é sempre apagado. Se a revogação falhar, há **uma** nova tentativa depois da resposta (`after()` do Next, conferir no ND antes de codar), sem atrasar o redirect. O token nunca vai para log.

## Design
- **Token (escolha aberta, recomendação A).** A: JWT com o mesmo `JwtEncoder`/segredo e `tipo=GESTOR`. O `SessaoJwtAuthenticationConverter` passa a despachar por `tipo` para `SessaoAutenticacaoService` (dispositivo) ou para um novo `SessaoGestorAutenticacaoService`. Reaproveita o resource server e o tratamento 401/503. B: token opaco aleatório (`RefreshTokenCodec`) com busca por hash e filtro próprio, que dá mais código e uma segunda cadeia. Nas duas, o token é validado contra o banco em toda requisição, e é isso que torna a revogação imediata. Refresh rotativo foi descartado: os RSC chegam em paralelo e um Server Component não escreve cookie (W:ADR-002, session README), então a rotação quebraria a sessão.
- **Por que 30 min ociosos e 8 h absolutos:** é o "TTL curto" que a decisão 10 exige, com uma jornada de trabalho como teto. Quando a revogação falha, a cópia do cookie dura no máximo 30 min sem uso, ou até 8 h se alguém a estiver usando. Os valores são configuráveis (`repara.gestor.sessao.ocioso|absoluto`); a política real é Q9.
- **Rotas:** `POST /gestor/sessao` (pública, com o bearer ignorado), `POST /gestor/sessao/encerrar` e `GET /gestor/me` (`hasAuthority("SERVIDOR_PUBLICO")`), em `SecurityConfig`, antes do `denyAll`. Um filtro de corpo no molde de `LimiteCorpoLoginGoogleFilter` aplica o teto e a contagem de falha de corpo. As taxas e lockouts ficam em `PoliticasLimite#exigirLoginGestor` e `#registrarFalhaLoginGestor`.
- **Credenciais:** busca por `lower(email)` (precisa do índice único `uq_gestor_email_lower`) e então uma única chamada a `matches`, com hash real ou fictício. O papel é conferido **depois** de `matches` e dá a mesma resposta.
- **Migration** (próxima versão livre do Flyway, V10 se T14b não a usar): `sessao_gestor (id uuid PK, gestor_id FK NOT NULL, criado_em, ultimo_uso_em, expira_em NOT NULL, revogado_em)`, com índice por `gestor_id`; `registro_acesso_gestor (id bigint PK, evento varchar(20) CHECK, em, gestor_id FK ?, sessao_gestor_id ?, ip_hmac varchar(64) ?)`; `CREATE UNIQUE INDEX uq_gestor_email_lower ON gestor (lower(email))`. Esta migration pode convergir com B12 (auditoria geral de ações) mais tarde.
- **`internalCode` novo:** `CREDENCIAIS_INVALIDAS` (401), com textos em `R:messages.properties`. É uma mudança de contrato e só adiciona valor (BC "Change process").

## Tasks
Aprovações humanas: **H1** migration em banco persistente (BK1); **H2** novo `internalCode` e rotas públicas (contrato, BK4); **H3** se Argon2 ou outro algoritmo for preferido (dependência nova).

| ID | Repo | Título | ACs | Depende de | Nível | Modelo |
|---|---|---|---|---|---|---|
| BK1 | backend | Migration: `sessao_gestor`, `registro_acesso_gestor`, `uq_gestor_email_lower` + entidades/repos | AC-12, AC-15, AC-16 | H1 | M | sonnet |
| BK2 | backend | `PasswordEncoder` (delegating, bcrypt) + `CredenciaisGestorService` (normalização, hash fictício, um `matches`, papel) | AC-1, AC-3 a AC-5 | BK1 | M | sonnet |
| BK3 | backend | `PoliticasLimite` login-gestor, filtro de corpo, `LimitesProperties.loginGestor`, medidor global | AC-6 a AC-9, AC-17 | — | M | sonnet |
| BK4 | backend | Token `tipo=GESTOR`, despacho no converter, `SessaoGestorAutenticacaoService`, `SecurityConfig`, `RotasPublicasBearerTokenResolver`, rotas login/encerrar/me, `CREDENCIAIS_INVALIDAS`, teto de sessões | AC-1 a AC-3, AC-12 a AC-15 | BK1 a BK3, H2 | L | sonnet + security-reviewer opus |
| BK5 | backend | Auditoria (eventos, `ip_hmac`), purga de sessões e auditoria, testes de log sentinela | AC-16 a AC-18 | BK4 | M | sonnet |
| BK6 | backend | BC: rotas, erros, limites, enum de eventos (com `RT`) | todos (doc) | BK4, BK5 | S | haiku |
| BK7 | backend (deploy) | `proxies-confiaveis` com o BFF e o proxy de entrada | AC-10 | infra (Q12) | S | haiku |
| PW1 | painel | Derivar o IP do cliente (`PAINEL_PROXY_SALTOS_CONFIAVEIS` em `config.ts`) e o `X-Forwarded-For` montado no cliente da API | AC-11 | — (já pode) | M | sonnet |
| PW2 | painel | Adaptador HTTP de `AutenticacaoGestor` (subtarefa B1 de T15), após `contract-auditor` copiar BC | AC-19 | BK6, PW1 | M | sonnet + security-reviewer opus |
| PW3 | painel | Nova tentativa de revogação com `after()` no `sair` | AC-20 | PW2 | M | sonnet |

Pronto quando: cada task tem os testes do AC citado verdes (backend: `./mvnw test`, slice de cadeia no molde de `SecurityChainSliceTest`; painel: `npm test`, `lint`, typecheck, build) e passou pela revisão de segurança (Sensitivity 2). Ordem: BK3 ∥ (H1 → BK1 → BK2) → BK4 → BK5 → BK6 → PW2 → PW3; PW1 e BK7 independentes.

## Test plan
- Backend, unidade: normalização e validação (AC-1); contagem de `matches` com encoder espião (AC-4); respostas idênticas (AC-3); políticas de limite com `Clock` fixo (AC-6 a AC-8); resolver com BFF confiável (AC-10); despacho do converter e validação da sessão: ociosa, absoluta, revogada, papel trocado, banco fora (AC-12).
- Backend, slice de cadeia: matriz de autoridades (AC-13), bearer ignorado no login, 413/415/429 com `Retry-After` (AC-9), `no-store`, sentinelas no log (AC-18).
- Painel: IP derivado com N = 0, 1 e 2, entrada malformada e IPv6, sem repassar cabeçalhos (AC-11); mapeamento do adaptador com `fetch` falso, conferindo método, URL, cabeçalhos, corpo e `redirect: "error"` (AC-19); `sair` com a revogação falhando (AC-20).
- Manual (NOT RUN): PostgreSQL real com a migration; medir tempo de e-mail desconhecido vs senha errada; painel atrás do proxy, conferindo a chave de IP; cópia do cookie depois do logout dando 401.

## Risks
- **Lockout como DoS:** quem conhece o e-mail de um servidor pode bloqueá-lo por até 1 h (chave por e-mail). Foi aceito em troca de barrar credential stuffing distribuído; as alternativas estão em Q14.
- **Limitador em memória** (`LimitadorEmMemoria`): numa instância só, um restart zera os lockouts, e N instâncias permitem N vezes o limite. Antes de escalar, o backend precisa de armazenamento compartilhado.
- **Confiar no BFF** (`proxies-confiaveis`): a lista vale para todas as rotas, e qualquer cliente que alcance o BFF sem passar pelo proxy dele forja o IP. Pré-condição: o painel só é acessível pelo proxy, e o BFF tem endereço de saída próprio.
- **NAT da prefeitura:** os servidores compartilham IP. O limite de 40 falhas por hora por IP segue o raciocínio de `REGRA_LOGIN_GOOGLE_FALHAS_IP`.
- **Hashes existentes:** nada cria `hash_senha` hoje (Q9). Linhas legadas fora do formato falham fechadas (AC-5).
- **Verificação:** tudo é `RT` até rodar em PostgreSQL.

## Assumptions
- **A1**: só `SERVIDOR_PUBLICO` entra. Um gestor com `papel=USUARIO` recebe o mesmo 401, até Q1 ser decidida.
- **A2**: o login é por e-mail (o painel usa `{email, senha}`, W:`src/server/painel/dominio.ts` `CredenciaisGestor`), não por `nome_usuario`.
- **A3**: os valores de tempo e de limite (30 min, 8 h, 5 sessões, limiares do AC-6) são padrões propostos e configuráveis.
- **A4**: o sucesso não zera os contadores de falha (`LimitadorEmMemoria` não tem remoção de chave). Isso fica igual ao login Google.
- **A5**: as rotas seguem os nomes de B1 na spec do painel e o JSON segue a convenção camelCase de BC (`accessToken`, `accessTokenExpiraEm`). O adaptador mapeia para o domínio do painel.
- **A6**: a denylist no BFF fica **fora**. Ela só funcionaria com uma instância, pelo mesmo motivo da decisão 7, e a revogação no backend com checagem por requisição já cobre o caso.

## Open questions
| # | Question | Blocking? | Owner |
|---|---|---|---|
| Q1 | O que `papel=USUARIO` na tabela `gestor` pode fazer? | Não (A1) | produto/backend |
| Q9 | Como servidores são cadastrados, como se redefine senha, e qual tempo ocioso ou absoluto é exigido? | Sim para uso real (nada cria `hash_senha`) | produto/infra |
| Q12 | Hospedagem do painel e do backend: há proxy na frente do backend? Qual o endereço de saída do BFF? | Sim para BK7 | infra |
| Q13 | Retenção de `registro_acesso_gestor` (proposta: 180 dias) e se o IP pode ser guardado como HMAC (LGPD) | Não | jurídico/produto |
| Q14 | Mitigar o DoS do lockout por e-mail (CAPTCHA, aviso ao servidor, desbloqueio por administrador)? | Não | produto/segurança |
| Q15 | Desativar um servidor (coluna `desativado_em`)? Apagar a linha esbarra nas FKs de `historico_status_demanda.gestor_id` e `revisao_matching.gestor_id` | Não | produto/backend |
| Q16 | Comportamento do BCrypt acima de 72 bytes na versão do Spring Security instalada: UNKNOWN (AC-1 recusa antes) | Não | backend |
| Q17 | Chave de assinatura separada para tokens de gestor? | Não | segurança |
