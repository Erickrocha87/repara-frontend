# API contract — verified facts only

Source of truth for integration between this repository (the consumer) and the Repara backend (the provider).
Every entry needs a source. Unknown values stay `UNKNOWN`. Never fill a value from naming conventions or guesses.

**Primary source (cited as BC):** `C:\repara\backend\repara-backend\docs\API_CONTRACT.md`, section named after each entry. BC was verified against the backend source of branch `refactor/entities-migrations-repositories` (commit `c77810c`, 2026-11-20, plus the Google login commits of 2026-11-21). BC itself cites `J:` = `src/main/java/com/repara/` and `R:` = `src/main/resources/` of the backend repository; those citations are repeated here as `backend J:` / `backend R:`. There is no OpenAPI spec: BC is the only contract document. Synced on 2026-11-22 (task T0 of `docs/specs/2026-11-22-integracao-frontend-backend.md`).

## Evidence labels (kept from BC)
| Label | Meaning |
|---|---|
| `CODE` | Confirmed from backend source code (BC cites the file and symbol). |
| `OWNER` | Declared by the project owner (owner, 2026-11-18). |
| `UNKNOWN` | Not defined by the code or the owner. Do not assume. |
| `RT` | Unverified at runtime, appended to a `CODE` fact. BC states that nothing has ever been run against PostgreSQL or the live application: Flyway migrations, native and JPQL queries, the real security chain, concurrency and the JSON date format are covered only by backend unit and slice tests. Every fact below marked `RT` stays unverified until someone runs it. |

Tunable values (rate limits, TTLs, the 100 m rule, the map grid, the area cap) are server-side configuration. They are listed so the client knows the defaults; they are not a client contract and may change without notice (BC, "How to read this file").

## Role of this repository
- [ ] Provider (serves the API)
- [x] Consumer (calls the API). The HTTP client exists (`lib/core/api`, `lib/core/session`, `lib/features/demands/data/http`; ADR-007, spec `docs/specs/2026-11-22-integracao-frontend-backend.md`) and is used when the app is built without `MOCK_MODE` and with `API_BASE_URL`; mock mode remains for tests and demos. The client has been tested only with mocked HTTP: no run against the real backend is recorded (NOT RUN).
- Spec location (OpenAPI / GraphQL schema / proto): `UNKNOWN` (none exists; BC, "Role of this repository").
- Provider stack: Java 21, Spring Boot 4.1.1, Flyway, PostgreSQL + PostGIS + pgvector (BC, "Role of this repository"). Not needed by the client.

## Environments
| Environment | Base URL | Notes |
|---|---|---|
| Local | `UNKNOWN` as a public URL. The server listens on port 8090 with no context path (`CODE`, backend `R:application.yaml`) | The app takes the base URL at build time from `--dart-define=API_BASE_URL=...` (app decision, spec `2026-11-22-integracao-frontend-backend.md`, "Config"; not a backend fact). Local backend needs PostgreSQL, S3-compatible storage, `SECURITY_JWT_SECRET`, `VOYAGE_API_KEY`; `GOOGLE_CLIENT_ID` is optional (BC, "Environments") |
| Staging | `UNKNOWN` | |
| Production | `UNKNOWN` | TLS and whether a proxy sets `X-Forwarded-For` are also `UNKNOWN` (BC, "Open questions") |

No versioning scheme (no `/v1`, no version header), no correlation or request-id header, no OpenAPI (`CODE`, BC "Environments"). All paths are relative to the base URL and have no prefix.

## Authentication
Source for this whole section: BC, "Authentication" (`CODE`, `RT` where marked), unless stated otherwise.

### Scheme
- Device sessions. A session may additionally be linked to an account (`usuario`) through `POST /session/google`; it stays a session of the same device.
- Access token: JWT HS256, sent as `Authorization: Bearer <accessToken>`. The client must treat it as opaque. Claims set by the server: `iss`, `sub` (device UUID), `sid` (session UUID), `tipo=ANONIMO`, `iat`, `exp`, `authorities`, and `uid` only when linked (backend `J:security/JwtService#gerarAccessToken`).
  - Not linked: `authorities` = `["ANONIMO"]`, no `uid`.
  - Linked: `authorities` = `["ANONIMO","USUARIO"]`, `uid` = account id as a decimal string. The client must not show or depend on `uid` (BC, "Client implementation notes").
- Per request the server requires the `authorities` list to match the presence of `uid` and the session row to carry the same `usuario_id`; otherwise `401 NAO_AUTENTICADO`. An access token issued before the link stops working after the link (backend `J:service/SessaoAutenticacaoService#autenticar`). `RT`.
- Access TTL `PT15M`. The server accepts a token up to about 60 s past `exp` (clock skew). On every request the session must exist, not be revoked or expired, and belong to the `sub` device; the reason is never revealed. `RT`.
- Refresh token: opaque, rotating. Only its hash is stored server-side. TTL `P90D` sliding, capped at 180 days after the session was created. After the cap the session cannot be refreshed and a new `POST /session/anonymous` is needed. A refresh invalidates the presented refresh token; concurrent refreshes with the same token cannot both succeed (`RT`).
- Maximum 5 live sessions per device; creating a new one revokes the oldest beyond the cap. A client that loses its refresh token and keeps creating sessions pushes older sessions out.
- Dead sessions are purged daily (expired for more than 7 days or revoked for more than 30 days). `RT`.
- Logout: `POST /session/logout` revokes the session in the token and answers `204`. A second logout with the same access token answers `401`.
- `usuario` accounts exist only through the Google login. There is no password login and no gestor login (`CODE`). `POST /ocorrencia` made with a linked session stores the account on the occurrence; reports made while anonymous, and every report made before a link, stay anonymous and are not moved to the account (T14b, not implemented; no route).
- A refresh of a linked session keeps the link (new token carries the same `uid`).
- `POST /ocorrencia` requires a bearer with authority `ANONIMO` (`CODE`, backend `J:config/SecurityConfig.java`).

### Bearer header on the two public session routes
`Authorization` is ignored on exactly `POST /session/anonymous` and `POST /session/refresh` (exact method and path). The client must still not send it there (BC, "Client implementation notes"). On every other route an invalid or expired bearer is `401`. `CODE` (backend `J:security/RotasPublicasBearerTokenResolver.java`).

### Database outage during authentication
A database failure while validating the session behind an access token is `503 SERVICO_INDISPONIVEL` with no `Retry-After`, not `401`: the client must not refresh or re-login in a loop. A database failure inside the session routes or a controller falls to `500 ERRO_INTERNO`. `CODE`, `RT` (BC, "Database outage during authentication").

### Client obligations after a Google link (BC, `POST /session/google`)
- Replace both tokens atomically with the ones in the response, before any other call.
- A `401` on a call already in flight with the old access token is answered by `POST /session/refresh` with the new refresh token. It must not be answered by `POST /session/anonymous`, which would start a new unlinked session.
- `401 TOKEN_GOOGLE_INVALIDO` means the device session is fine: do not refresh or recreate it; get a new nonce and a new ID token.

## Conventions
- Versioning: `UNKNOWN` (none in code).
- Content types in: `application/json` for the session routes and `/ocorrencia/consulta`; `multipart/form-data` for `POST /ocorrencia` (other types: `415 TIPO_MIDIA_NAO_SUPORTADO`). Out: JSON. The error envelope is always `application/json`. Source: BC, "Conventions".
- JSON field names are camelCase, exactly as in the backend DTO records. Database column names never appear in JSON (BC, "Conventions"; was an open question).
- Date/time: `Instant`, ISO-8601 UTC with `Z`. `RT`: no global Jackson date configuration exists; the format is asserted only in backend unit tests. Parse with `DateTime.parse`, treat as UTC (BC, "Conventions", "Client implementation notes").
- Optional-null policy: `numeroProtocolo` and `encerradoEm` are omitted when null. `statusDemanda` and `proximoCursor` are present with `null` (BC, "Conventions").
- Identifiers: `demanda.id` is a JSON number; category `id` is a number; `categoria.codigo` and `codigoRastreio` are strings; session and device ids never appear in JSON bodies (BC, "Conventions").
- Pagination: only `GET /me/ocorrencias` (opaque keyset cursor). `GET /demandas` is a bounded box query with `truncado` and no cursor (BC, "Conventions").
- Correlation / request id header: `UNKNOWN` (none in code).
- Cache headers: token, lookup, `/me` and `/me/ocorrencias` responses are `no-store`; `GET /categorias` is `max-age=300, private`; `GET /demandas` and `GET /demandas/{id}` are `max-age=30, private`.
- Clients should tolerate unknown enum values; the server may add values (BC, "Enums").

### Error envelope (`StandardError`, `CODE`; BC "Error envelope", backend `J:exception/error/StandardError.java`)
```json
{ "statusCode": 400, "message": "Requisição inválida", "response": [ { "campo": "latitude", "mensagem": "…" } ],
  "internalCode": "VALIDACAO_FALHOU", "description": "Um ou mais campos não passaram na validação" }
```
- `statusCode` int (status actually sent). `message` and `description` are generic pt-BR text from the server. `internalCode` is the stable machine code. Empty fields are omitted.
- Clients must switch on `internalCode`, not on the text. The constant names are wire values and are never renamed or reused (backend `J:exception/error/ErrorCode.java`).
- `response` is populated only for `VALIDACAO_FALHOU`, as a list of `{campo, mensagem}`. The `mensagem` of Bean Validation failures is the validator's default text (wording `UNKNOWN`): do not parse it. Binding failures use the fixed text `valor com formato inválido`. Rejected values are never echoed.
- `Retry-After` (integer seconds) is sent on every `429` and on one `503` case.
- Filter-written errors (`429`, upload-slot `503`, `413` on lookup) also set `Cache-Control: no-store`; handler-written ones do not.

### `internalCode` catalogue (`CODE`; BC "internalCode catalogue", backend `J:exception/error/ErrorCode.java`)
| `internalCode` | Status | When |
|---|---|---|
| `VALIDACAO_FALHOU` | 400 | Bean Validation failed on a body, form or `@RequestParam`; also fixed-field rules: bad `Idempotency-Key`, GPS pair, `PIN_AJUSTADO` without GPS, box/`limite`/`status`/`categoriaId`/`id` rules, bad `cursor`. A missing `minLat`/`minLng`/`maxLat`/`maxLng` is this code (`campo` set, `mensagem` `obrigatório`) |
| `CORPO_ILEGIVEL` | 400 | body missing, malformed JSON or wrong types |
| `PARAMETRO_AUSENTE` | 400 | a required request parameter is missing (not produced for the `GET /demandas` box) |
| `PARAMETRO_INVALIDO` | 400 | request parameter or path variable of the wrong type (for example `minLat=abc`, `limite=abc`) |
| `PARTE_AUSENTE` | 400 | a required multipart part is missing |
| `MULTIPART_INVALIDO` | 400 | the multipart request cannot be read |
| `REQUISICAO_INVALIDA` | 400 | any other 4xx raised by Spring MVC without a specific code |
| `TIPO_IMAGEM_NAO_SUPORTADO` | 400 | a photo is not JPEG/PNG by magic bytes |
| `IMAGEM_INVALIDA` | 400 | photo empty, corrupt, unsupported variant (for example CMYK JPEG), too many pixels, or photo count not 1..5 |
| `NAO_AUTENTICADO` | 401 | missing, invalid, expired or revoked credentials; unknown route without a token; `GET /me` of a linked session whose account no longer exists; `POST /session/google` with a `refreshToken` that is not the session's current one; `POST /ocorrencia` when the linked account no longer exists |
| `TOKEN_GOOGLE_INVALIDO` | 401 | `POST /session/google`: the Google ID token was rejected (any reason, never told). The device session is still valid |
| `ACESSO_NEGADO` | 403 | authenticated but the route is not listed (`denyAll`); `GET /me` with a session not linked to an account |
| `RECURSO_NAO_ENCONTRADO` | 404 | unknown tracking code (uniform with a malformed code), unknown or `REJEITADA` demanda, unknown `categoriaId` on `POST /ocorrencia` |
| `METODO_NAO_PERMITIDO` | 405 | defined, but wrong methods are normally stopped by security first (401/403) (`RT`) |
| `TIPO_MIDIA_NAO_ACEITO` | 406 | the server cannot produce an acceptable representation |
| `CONFLITO` | 409 | `Idempotency-Key` reused with a different payload or a different owner; data-integrity conflict; `POST /session/google` when the e-mail already belongs to another account or the session is linked to another account (retrying does not help in these two) |
| `ARQUIVO_MUITO_GRANDE` | 413 | a photo above 10 MiB, total above 50 MiB, or the multipart limits (`RT`) |
| `CORPO_MUITO_GRANDE` | 413 | `POST /ocorrencia/consulta`, `POST /session/google` or `POST /session/google/nonce` body above the route's cap or without `Content-Length` |
| `TIPO_MIDIA_NAO_SUPORTADO` | 415 | content type not supported by the route |
| `LOCALIZACAO_DESLOCADA` | 422 | reported point farther than the limit from the original GPS reading |
| `LIMITE_EXCEDIDO` | 429 | a rate limit; header `Retry-After` in seconds (at least 1) |
| `ERRO_INTERNO` | 500 | unexpected failure (catch-all), including database failures outside bearer validation |
| `SERVICO_INDISPONIVEL` | 503 | database down during bearer validation (no `Retry-After`); image-processing capacity exhausted (no `Retry-After`); tracking-code generation exhausted (no `Retry-After`); Google signing keys unreachable during `POST /session/google` (no `Retry-After`); no free upload slot (`Retry-After: 5`) |
| `LOGIN_GOOGLE_INDISPONIVEL` | 503 | `POST /session/google` or `/session/google/nonce` while the server has no `GOOGLE_CLIENT_ID`. No `Retry-After` |

## Routes at a glance (`CODE`; BC "Routes at a glance", backend `J:config/SecurityConfig.java`)
| Method + path | Authorization | Purpose |
|---|---|---|
| `POST /session/anonymous` | public | create a session, get tokens |
| `POST /session/refresh` | public | rotate the refresh token, get new tokens |
| `POST /session/logout` | `ANONIMO` | revoke the caller's session |
| `POST /session/google/nonce` | `ANONIMO` (not public) | nonce bound to the caller's session |
| `POST /session/google` | `ANONIMO` (not public) | link the session to a Google account |
| `POST /ocorrencia` | `ANONIMO` | register an occurrence (multipart) |
| `POST /ocorrencia/consulta` | `ANONIMO` | look up an occurrence by tracking code |
| `GET /categorias` | `ANONIMO` | list categories |
| `GET /me` | `USUARIO` (linked session; an anonymous session gets 403) | name, e-mail, creation date of the account |
| `GET /me/ocorrencias` | `ANONIMO` | the caller's occurrences (paginated) |
| `GET /demandas` | `ANONIMO` | demandas inside a map box |
| `GET /demandas/{id}` | `ANONIMO` | one demanda with status history |
| any other path or method (including `HEAD`, `OPTIONS`, actuator) | `denyAll` | 401 without a valid token, 403 with one |

Do not exist (so do not call them): similar demands before submit, endpoints to read photos, moving earlier occurrences into the account (T14b), password login, gestor login or panel endpoints, geocoding or tile proxies, health/actuator access. An unknown path without a token answers `401`, not `404`.

## Endpoints

### Session
All session routes: `CODE`, `RT` for the real security chain. Sources: BC, "`POST /session/anonymous`", "`POST /session/refresh`", "`POST /session/google/nonce`", "`POST /session/google`"; backend `J:resource/SessionResource.java`, `J:resource/LoginGoogleResource.java`.

| Feature | Method | Path | Request | Response | Auth | Errors |
|---|---|---|---|---|---|---|
| Create session | POST | `/session/anonymous` | JSON `{installationId, plataforma, versaoSistema?, versaoAplicativo?}` | `201` token body, `no-store` | none (header ignored) | `400 VALIDACAO_FALHOU`/`CORPO_ILEGIVEL`, `415`, `429` |
| Refresh | POST | `/session/refresh` | JSON `{refreshToken}` | `200` token body, `no-store`, new refresh token | none (header ignored) | `400`, `401 NAO_AUTENTICADO` (unknown, expired, revoked, past 180 days: identical), `415`, `429` (per-IP lockout after failed refreshes) |
| Logout | POST | `/session/logout` | none | `204` | `ANONIMO` | `401` (also on a second logout with the same token) |
| Google nonce | POST | `/session/google/nonce` | no body, `Content-Length: 0` required | `200` `{nonce, expiraEm}`, `no-store` | `ANONIMO` | `401 NAO_AUTENTICADO`, `413 CORPO_MUITO_GRANDE`, `429`, `503 LOGIN_GOOGLE_INDISPONIVEL` |
| Google link | POST | `/session/google` | JSON `{idToken, refreshToken}` | `200` token body plus `usuario {nome, email}`, `no-store` | `ANONIMO` | see below |

`POST /session/anonymous` request rules (backend `J:dto/SessaoAnonimaRequest.java`):
| Field | Type | Rules |
|---|---|---|
| `installationId` | string (UUID) | required; generated by the app at install time; unique per device; credential-equivalent, never log it and send it only here |
| `plataforma` | string | required, max 20, one of `android`, `ios`, `web`, `windows`, `macos`, `linux`, case-insensitive |
| `versaoSistema` | string | optional, max 30, `[0-9A-Za-z._+\- ]+` |
| `versaoAplicativo` | string | optional, max 30, same pattern |

Token body (`backend J:dto/SessaoResponse.java`):
```json
{ "accessToken": "…", "accessTokenExpiraEm": "2026-11-20T12:15:00Z",
  "refreshToken": "…", "refreshTokenExpiraEm": "2027-02-18T12:00:00Z" }
```
`POST /session/refresh`: `refreshToken` required, not blank, max 256 chars (backend `J:dto/RenovarSessaoRequest.java`).

`POST /session/google/nonce`: `nonce` is an opaque string of about 80 characters, valid for 10 minutes (default) and only for the session of the access token used. Ask for a new one for every sign-in attempt. A refresh keeps the session id, so a nonce survives a refresh; a new anonymous session needs a new nonce. A request without `Content-Length`, chunked, or above 1024 bytes (default) is `413 CORPO_MUITO_GRANDE`.

`POST /session/google`:
- Body at most 8192 bytes (default) with a declared `Content-Length`, else `413 CORPO_MUITO_GRANDE`. `idToken`: required, not blank, max 4096 chars; its `nonce` claim must be the nonce from the route above. `refreshToken`: required, not blank, max 128 chars; must be the CURRENT refresh token of the same session (proof of holding the long-lived credential). Neither is ever echoed or logged by the server.
- Response adds `"usuario": { "nome": "…", "email": "…" }` to the token body. Never returned: the Google `sub`, the account id, the ID token. The previous refresh token and every access token issued before the link stop working.
- Accounts are never merged by e-mail. First login creates the account (name and e-mail are not updated on later logins). The same account again is idempotent (`200` with new tokens; send the refresh token from the previous answer).
- Errors: `400 VALIDACAO_FALHOU`, `400 CORPO_ILEGIVEL`, `401 NAO_AUTENTICADO` (invalid or revoked device session, or a `refreshToken` that is not the session's current one), `401 TOKEN_GOOGLE_INVALIDO`, `403` (other methods), `409 CONFLITO` (e-mail already used by another account, or session linked to a different account; nothing is written), `413 CORPO_MUITO_GRANDE`, `415`, `429 LIMITE_EXCEDIDO` (with `Retry-After`), `503 LOGIN_GOOGLE_INDISPONIVEL`, `503 SERVICO_INDISPONIVEL` (Google's keys unreachable; not `401`).
- The ID token is verified locally by the server: RS256 only, issuer Google, `aud` exactly the configured client id, `exp`/`iat` checked, `email_verified` true, valid nonce for this session. Any failure is the same `401 TOKEN_GOOGLE_INVALIDO`, with no detail (BC, "`POST /session/google`").
- The app obtains the ID token with the `google_sign_in` package, passing the backend's OAuth Web application client id (the server's `GOOGLE_CLIENT_ID`) as `serverClientId`, and requests `email` and `profile` scopes (BC, "Client implementation notes"; guidance, not server contract). The real Web client id is not provisioned yet: until it is, the route answers `503 LOGIN_GOOGLE_INDISPONIVEL` (BC, "Open questions").
- Failed attempts that count toward the lockout: a rejected ID token except a merely expired one, a non-matching `refreshToken`, and `400`/`413`/`415` on the bodies of both Google routes. Not counted: `409`, `503`, `429`.

### POST /ocorrencia (multipart)
Register an occurrence. `CODE`, `OWNER` for the base fields; `RT` for storage and idempotency. Sources: BC, "`POST /ocorrencia`"; backend `J:resource/OcorrenciaResource.java`, `J:dto/OcorrenciaRequest.java`, `J:service/OcorrenciaService.java`. Auth: bearer `ANONIMO`.

| Field | Type | Rules |
|---|---|---|
| `categoriaId` | number | required. Unknown id: `404 RECURSO_NAO_ENCONTRADO` (checked after photos are processed and the rate quota consumed) |
| `fotos` | file[] | required, 1 to 5 parts named `fotos`. JPEG or PNG decided by magic bytes, not by `Content-Type` or file name. 10 MiB (10 485 760 bytes) each, 50 MiB total request. Each side at most 8000 px and area at most 25 000 000 px. Empty part: `IMAGEM_INVALIDA`. The server re-encodes every photo and drops all metadata (EXIF, GPS), never resizes. CMYK JPEG fails |
| `latitude` | number | required, -90..90, finite |
| `longitude` | number | required, -180..180, finite |
| `descricao` | string | required, not blank, max 2000 chars, not trimmed |
| `precisaoGps` | number | optional, 0..10000 (meters) |
| `origemLocalizacao` | string | optional, `GPS` or `PIN_AJUSTADO`, case-sensitive; anything else is `400 VALIDACAO_FALHOU`. `PIN_AJUSTADO` requires the GPS pair (`400`, `campo` `latitudeGps`) |
| `latitudeGps`, `longitudeGps` | number | optional, sent together (only one: `400`), ranges as above. Used only for the displacement check; not stored |
| header `Idempotency-Key` | string | optional, `[A-Za-z0-9_-]{1,64}` (a UUID fits). Invalid: `400 VALIDACAO_FALHOU`, `campo` `Idempotency-Key` |

The device and the account are taken from the validated token, never from a form field (a `usuarioId` sent by the client is ignored).

Location rule (UX guard, not a trust signal): when the GPS pair is sent, the haversine distance (sphere radius 6 371 008.8 m) between it and `latitude`/`longitude` must be at most 100 m (server config, default); above it `422 LOCALIZACAO_DESLOCADA`. It applies whenever the pair is present and runs before the idempotency lookup (BC). BC recommends the client stop the user below the limit with a margin (for example 90 m); the limit may change.

Idempotency (backend `J:service/ChaveEnvio.java`; `RT`):
- Same device, key and payload fingerprint: `201` with the stored `{status, codigoRastreio}` and header `Idempotency-Replayed: true`. The body carries the current status, not necessarily `RECEBIDA`.
- Same key with a different fingerprint, or with a different owner (another account, or anonymous vs linked): `409 CONFLITO` (the owner check runs first, so both look identical). Another device may reuse the same key.
- Fingerprint = SHA-256 of `categoriaId|latitude|longitude|number of photos|descricao`. It does not cover photo bytes, `precisaoGps`, `origemLocalizacao` or the GPS pair.
- Honored for 72 h (server config) and purged by a daily job.
- Replays still consume the rate quota. When the identity changes (login or logout) use a new key (BC).

Response `201`:
```json
{ "status": "RECEBIDA", "codigoRastreio": "7K2MQ9XT" }
```
Errors: `400` (`VALIDACAO_FALHOU`, `CORPO_ILEGIVEL`, `PARTE_AUSENTE`, `MULTIPART_INVALIDO`, `TIPO_IMAGEM_NAO_SUPORTADO`, `IMAGEM_INVALIDA`), `401`, `403`, `404` (category), `409 CONFLITO`, `413 ARQUIVO_MUITO_GRANDE`, `415`, `422 LOCALIZACAO_DESLOCADA`, `429`, `503`.

After the `201` the occurrence is processed asynchronously (embeddings, then matching): `RECEBIDA` → `PROCESSANDO` → `ASSOCIADA` / `EM_REVISAO` / `NOVA_DEMANDA`. A sweeper can return a stuck `PROCESSANDO` to `RECEBIDA`, so the status is not strictly monotonic; processing depends on an external embedding service. `EM_REVISAO` has no exit in the backend code. `RT`.

Tracking code: 8 characters of the Crockford base32 alphabet `0123456789ABCDEFGHJKMNPQRSTVWXYZ` (no `I`, `L`, `O`, `U`), uppercase, no prefix or dash, 40 bits from `SecureRandom` (backend `J:service/GeradorCodigoRastreio.java`). The display form `RPR-XXXX-XXXX` is client-side only and is never stored or returned.

### POST /ocorrencia/consulta
Look up by tracking code. `CODE`, `RT` (JPQL). Sources: BC, "`POST /ocorrencia/consulta`"; backend `J:resource/ConsultaOcorrenciaResource.java`, `J:service/ConsultaOcorrenciaService.java`, `J:service/CodigoRastreioNormalizador.java`. Auth: bearer `ANONIMO`.

Request `application/json`: `{ "codigo": "…" }`; required, not blank, max 64 chars. Body cap 1024 bytes with `Content-Length` required (chunked or absent length: `413 CORPO_MUITO_GRANDE`).

Normalization on the server: trim, upper-case, drop an optional `RPR-` or `RPR ` prefix (only when followed by a separator), remove dashes and spaces, then 8 characters of the alphabet above. `O`, `I`, `L` look-alike substitutions are not accepted. The client sends the canonical form.

Response `200`, `Cache-Control: no-store`:
```json
{ "codigo": "7K2MQ9XT", "statusOcorrencia": "NOVA_DEMANDA", "statusDemanda": "ABERTA",
  "numeroProtocolo": "2026/12345",
  "categoria": { "id": 1, "codigo": "BURACO", "nome": "Buraco" },
  "criadoEm": "…Z", "atualizadoEm": "…Z",
  "linhaDoTempo": [ { "status": "RECEBIDA", "em": "…Z" }, { "status": "ABERTA", "em": "…Z" } ],
  "minha": true }
```
- `statusDemanda`: `null` until the occurrence has a demanda. `numeroProtocolo`: omitted while null; its format is `UNKNOWN` (the example is illustrative).
- `linhaDoTempo`: first an event `RECEBIDA` at the occurrence's `criadoEm`, then one event per demanda history row (`status_novo`), sorted by time (nulls last). No events for `PROCESSANDO`, `ASSOCIADA`, `EM_REVISAO` or `NOVA_DEMANDA`; read `statusOcorrencia` for those. Demanda history older than the occurrence can sort before `RECEBIDA`. There is no "Encaminhada" status or event anywhere in the backend.
- `minha`: true when the occurrence belongs to the caller's account (from any device), or is still anonymous and was made on the caller's device. An account-owned occurrence is not `minha` for another account or for an anonymous session, even on the same device. The code is a read capability: any authenticated device that presents a valid code gets the response.
- Never returned: description, photos, coordinates, device/user/demanda ids, scores.
- Unknown and malformed code give the same `404 RECURSO_NAO_ENCONTRADO`, and each counts toward the lockout. Locked out: `429` with `Retry-After`. Other errors: `400`, `401`, `413`, `415`.
- `statusDemanda` can be `RESOLVIDA` or `REJEITADA` here (not hidden on the caller's own report) even though the map never shows `REJEITADA` (BC, "Answers to the open items").

### GET /me
The linked account. `CODE`, `RT`. Sources: BC, "`GET /me`"; backend `J:resource/MeResource.java`, `J:dto/MeResponse.java`. Auth: bearer with authority `USUARIO` (a session linked by `POST /session/google`). No body or parameters; anything sent is ignored. `Cache-Control: no-store`.

Response `200`:
```json
{ "nome": "Maria Silva", "email": "maria@example.com", "criadoEm": "2026-11-01T10:00:00Z" }
```
Errors: `401 NAO_AUTENTICADO` (also a linked session whose account no longer exists), `403 ACESSO_NEGADO` (a valid session not linked to an account), `429`, `503 SERVICO_INDISPONIVEL`. Personal data: never log it.

### GET /me/ocorrencias
The caller's occurrences. `CODE`, `RT` (JPQL keyset). Sources: BC, "`GET /me/ocorrencias`"; backend `J:resource/MinhasOcorrenciasResource.java`, `J:service/MinhasOcorrenciasService.java`, `J:service/CursorMinhasOcorrencias.java`. Auth: bearer `ANONIMO`. `Cache-Control: no-store`.

- Query: `limite` integer 1..50, default 20 (out of range: `400 VALIDACAO_FALHOU`, `campo` `limite`; not a number: `400 PARAMETRO_INVALIDO`); `cursor` optional opaque string. The owner always comes from the session. Order: `criado_em DESC, id DESC`.
- Anonymous session: only occurrences of the token's device that belong to no account.
- Linked session: the account's occurrences from any device, plus the device's still-anonymous ones. Occurrences made while a different account was logged in on the same device are never included.
- Consequence: after logout (a new anonymous session on the same device) the list no longer shows occurrences made while logged in; they appear again after logging in. The response never says which device or account owns an item.

Response `200`:
```json
{ "itens": [ { "codigo": "7K2MQ9XT", "statusOcorrencia": "RECEBIDA", "statusDemanda": null,
               "categoria": { "id": 1, "codigo": "BURACO", "nome": "Buraco" },
               "criadoEm": "…Z", "atualizadoEm": "…Z" } ],
  "proximoCursor": null }
```
`numeroProtocolo` is omitted while null; `statusDemanda` is `null` until associated; there is no per-item timeline (use the lookup). `proximoCursor` is `null` on the last page, otherwise pass it back unchanged as `cursor`. A malformed, forged or out-of-range cursor is `400 VALIDACAO_FALHOU`, `campo` `cursor`. Treat the cursor as opaque.

### GET /categorias
`CODE`, `RT`. Sources: BC, "`GET /categorias`"; backend `J:resource/CategoriaResource.java`, `J:dto/CategoriaResponse.java`. Auth: bearer `ANONIMO`. Response `200`: `[ { "id": 1, "codigo": "BURACO", "nome": "Buraco" }, … ]`, ordered by `nome` then `id`; no matching radius (internal). `Cache-Control: max-age=300, private`. Seed rows (`codigo`/`nome`): `BURACO`/Buraco, `ESGOTO`/Esgoto, `POSTE_CAIDO`/Poste caído, `DEJETO`/Dejeto. Ids are database-generated: use the `id` received, never hard-code one; `codigo` is the stable identifier.

### GET /demandas
Demandas inside a map box. `CODE`, `RT` (native PostGIS query never run). Sources: BC, "`GET /demandas`"; backend `J:resource/DemandaResource.java`, `J:service/DemandasMapaService.java`, `J:repository/DemandaRepository.java`. Auth: bearer `ANONIMO`.

| Param | Rules |
|---|---|
| `minLat`, `minLng`, `maxLat`, `maxLng` | all four required; finite; lat within ±90, lng within ±180; `minLat < maxLat`, `minLng < maxLng`; each side's span at most 0.5 degree (server config, default). Missing: `400 VALIDACAO_FALHOU` (`campo` set, `mensagem` `obrigatório`), not `PARAMETRO_AUSENTE`. Non-numeric: `400 PARAMETRO_INVALIDO`. Too large: `400`, `campo` `minLat`/`minLng` |
| `categoriaId` | optional, repeatable; at most 20 distinct values, each at least 1 (else `400`, `campo` `categoriaId`) |
| `status` | optional, repeatable; each one of `ABERTA`, `EM_ANDAMENTO`, `RESOLVIDA` (anything else, `REJEITADA` included: `400`, `campo` `status`). Default: `ABERTA` and `EM_ANDAMENTO` |
| `limite` | 1..500, default 200 |

Response `200`, `Cache-Control: max-age=30, private`:
```json
{ "itens": [ { "id": 42, "categoria": { "id": 1, "codigo": "BURACO", "nome": "Buraco" },
               "status": "ABERTA", "relatos": 3, "latitude": -23.5495, "longitude": -46.6335,
               "criadoEm": "…Z", "atualizadoEm": "…Z" } ],
  "truncado": false }
```
- `id` is a number. `relatos` is the number of occurrences of the demanda. `truncado` is true when more rows matched than `limite`.
- Order: `criado_em DESC, id DESC`, after the box filter and before the limit; when `truncado` is true the oldest demandas in the box are cut.
- Privacy: `latitude`/`longitude` are snapped to a grid of 0.0005 degree (about 55 m; server config) and box membership uses the snapped position. Several demandas can share a coordinate; the position is not where the problem is.
- `REJEITADA` is excluded unconditionally. No description, photos, occurrence ids, scores or protocol number.
- Errors: `400`, `401`, `403`, `429`.

### GET /demandas/{id}
One demanda. `CODE`, `RT`. Sources: BC, "`GET /demandas/{id}`"; backend `J:resource/DemandaResource.java`, `J:service/DemandaDetalheService.java`, `J:dto/DemandaDetalheResponse.java`. Auth: bearer `ANONIMO`.
- `id` must match `[1-9][0-9]{0,18}` (else `400 VALIDACAO_FALHOU`, `campo` `id`). A value above the largest `long` gives the same `404` as an unknown id.
- Response `200`, `Cache-Control: max-age=30, private`: the list item fields plus `encerradoEm` (omitted while null), `numeroProtocolo` (omitted while null; the public agency's protocol, filled by a gestor) and `historico`: `[ { "status": "ABERTA", "em": "…Z" }, … ]`, oldest first. The previous status and the gestor are never exposed. Same snapped position as the list.
- Unknown id and `REJEITADA` demanda: the same `404 RECURSO_NAO_ENCONTRADO`. Errors: `400`, `401`, `403`, `404`, `429`.
- Only `ABERTA` is produced by backend code today. `EM_ANDAMENTO`, `RESOLVIDA`, `REJEITADA` and `numeroProtocolo` can only appear through something outside this code (database edits or a future gestor panel) (BC, "Answers to the open items").

## Rate limits (`CODE`, `RT`; server-side tunable, not a client contract; BC "Rate limits")
Fixed-window counters in the memory of one instance, reset on restart; a client can burst to about twice a limit around a window boundary. Do not hard-code these values.

| Route | Limits (defaults) |
|---|---|
| `POST /session/anonymous` | per IP 30/min and 300/h; per installation id 10/min |
| `POST /session/refresh` | per IP 60/min; lockout when the IP had 10 failed refreshes in 1 min |
| `POST /ocorrencia` | per device 20/h and 100/day; per IP 60/h; global 8 uploads in flight, wait 0.1 s for a slot, else `503` with `Retry-After: 5` |
| `POST /ocorrencia/consulta` | per device 15/min; per IP 20/min; lockout of a device after 5 failures in 15 min and of an IP after 20 in 1 h (failures: not found, malformed code, 400/413/415 on the body) |
| `GET /me` | per device 30/min |
| `GET /me/ocorrencias` | per device 30/min |
| `GET /demandas` | per device 60/min and per IP 120/min |
| `GET /demandas/{id}` | per device 60/min and per IP 120/min, counters separate from the list |
| `POST /session/google` | per device 10/min and per IP 30/min; lockout of a device after 5 failed attempts in 15 min and of an IP after 40 in 1 h |
| `POST /session/google/nonce` | per device 10/min |
| `GET /categorias`, `POST /session/logout` | none |

## Client behaviour required by BC (guidance, not server contract; BC "Client implementation notes (Flutter)")
- Switch on `internalCode`. On `429` honor `Retry-After` and do not retry before. On `503` with `Retry-After` wait that long; without it back off with jitter. `503` is an outage, not a bad token: do not re-login.
- On `401` retry once after a refresh; if the refresh itself answers `401`, create a new session with `POST /session/anonymous` and do not loop. Serialize refreshes and always replace the stored refresh token with the returned one.
- Always send an `Idempotency-Key` with `POST /ocorrencia`, generated once per user submission and reused on every retry; a new key means a new report. Do not auto-retry the submission without the key.
- Photos: at most 5, JPEG or PNG only, each at most 10 MiB, request under 50 MiB, at most 25 000 000 pixels; downscale before upload.
- Map: send all four box params within 0.5 degree, debounce re-queries (60 requests/min/device); if `truncado` is true, zoom in or filter.
- Tracking: derive the occurrence-side steps from `statusOcorrencia`; handle `statusDemanda` `REJEITADA` and `RESOLVIDA` on the user's own report. Do not let the user hammer the code field: 5 failed lookups lock the device out for up to 15 min.
- Store the `installationId` and the refresh token in secure storage only; never log them, the ID token, tokens, coordinates or e-mail.

## Enums (`CODE`; BC "Enums")
Only `StatusOcorrencia`, `StatusDemanda`, `OrigemLocalizacao` (input) and the category fields appear in public JSON. Clients must tolerate unknown values.

| Enum | Values | Source |
|---|---|---|
| `StatusOcorrencia` | `RECEBIDA`, `PROCESSANDO`, `ASSOCIADA`, `EM_REVISAO`, `NOVA_DEMANDA`. Normal flow `RECEBIDA` → `PROCESSANDO` → one of the last three; a stuck `PROCESSANDO` can return to `RECEBIDA` | backend `J:enums/StatusOcorrencia.java` |
| `StatusDemanda` | `ABERTA`, `EM_ANDAMENTO`, `RESOLVIDA` (terminal), `REJEITADA` (terminal). Only `ABERTA` is produced by backend code | backend `J:enums/StatusDemanda.java` |
| `OrigemLocalizacao` | `GPS`, `PIN_AJUSTADO` (a gallery origin does not exist; not accepted) | backend `J:enums/OrigemLocalizacao.java` |

Internal enums (`DecisaoMatching`, `DecisaoRevisao`, `Papel`, `TipoSinal`) never appear in JSON and are not part of the client contract. The backend database model is intentionally not reproduced here (BC, "Data model", internal).

## Mismatches between the app and the contract
State on 2026-11-22: the earlier mismatches were handled in the app; this table records how.

| Earlier app (mock) | Contract | What the app does now |
|---|---|---|
| "Encaminhada" status and timeline step | No such status or event in the backend (BC) | Removed: steps are derived from `statusOcorrencia`/`statusDemanda` (`etapas_acompanhamento.dart`) |
| "Similar demands" step before submit | No such endpoint; matching is asynchronous after `POST /ocorrencia` | Real mode skips it (`demandasSemelhantes` returns `[]` without a request); the mock keeps the step |
| Codes `REP-DEMO-NNNNNN`, single photo, queue, organ, "somado"/relatos | Code is 8 Crockford characters; 1 to 5 photos; no queue/organ fields; result is `{status, codigoRastreio}` | 1 to 5 photos; canonical code with `RPR-XXXX-XXXX` only for display; the mock also generates the 8-character code; queue, organ and relatos are not shown in real mode |
| Demand carries an address and a matching radius | `GET /demandas` has no address; category has no matching radius | Address and radius are optional in the domain; the real mode leaves them empty |
| Anonymous "Entrar" flag only | Device sessions with rotating refresh | `SessionManager` creates and renews the session on demand; Entrar is still shown on every cold start (see `docs/PROJECT_CONTEXT.md`) |

## Open questions
| Question | Owner | Raised on |
|---|---|---|
| Base URLs of local/staging/production, TLS, and whether a proxy sets `X-Forwarded-For` (empty trusted-proxy list by default: behind a proxy every client looks like the proxy IP) | backend/infra | 2026-11-18 |
| Who writes `demanda.status` beyond `ABERTA`, `numero_protocolo`, `encerrado_em` and later history rows (gestor panel, database)? Until then `EM_ANDAMENTO`/`RESOLVIDA`/`REJEITADA` never occur | backend/product | 2026-11-20 |
| `numeroProtocolo` (agency protocol, set by a gestor) vs `codigoRastreio` (tracking code): which one is the "protocolo" on screens 05/06? The backend exposes both; format of `numeroProtocolo` `UNKNOWN` | product | 2026-11-18 |
| Real Google Web client id (`GOOGLE_CLIENT_ID`) not provisioned: `POST /session/google` answers `503 LOGIN_GOOGLE_INDISPONIVEL` until it is | owner | 2026-11-21 |
| Moving reports made before the link into the account (T14b): not implemented, no route (needs backend migration V10) | backend/security | 2026-11-21 |
| Should name/e-mail of a Google account refresh on later logins? Dedicated `internalCode` for the two Google-login 409 cases? | product/backend | 2026-11-21 |
| Does the app need to read its own photos, or a "similar demands before submit" endpoint? | product | 2026-11-20 |
| Everything marked `RT` (PostgreSQL/PostGIS queries, security chain, concurrency, JSON date format) was never run; first manual runs may diverge from this file. Divergences go to BC first, never as an app guess | backend | 2026-11-20 |
| The coordinator reports the backend was run against PostgreSQL in Docker, but BC and the backend `docs/PROJECT_CONTEXT.md` (read on 2026-11-22) still say nothing was run and no run log exists in either repository. The `RT` labels are therefore kept. Once the backend owner records what was run (which routes, which build), update BC first and then drop `RT` only for those facts | backend | 2026-11-22 |
| Wording of Bean Validation `mensagem` in `VALIDACAO_FALHOU.response`: `UNKNOWN` (server locale); the client must not parse it | backend | 2026-11-22 |

## Change process
1. The provider updates its contract (BC) in the same change as the code.
2. This file is then synced by the contract-auditor, citing BC sections; the consumer updates DTOs, mappers and client tests against it.
3. Breaking changes (removed or renamed fields, new required inputs, changed statuses or `internalCode` meaning) need versioning or a migration plan and explicit approval. `internalCode` constants are never renamed or reused.
