# API contract — verified facts only

Source of truth for integration between this repository and other services.
Every entry needs a source: spec file, `path:line` in source code, backend documentation, or "confirmed by <person> on <date>".
Unknown values stay `UNKNOWN`. Never fill a value from naming conventions or guesses.

**Source of everything below unless stated otherwise:** backend entity/table description pasted by the project owner on 2026-11-18 (the backend repository itself is not available here). Not yet cross-checked against backend code or an OpenAPI spec.

## Role of this repository
- [ ] Provider (serves the API)
- [x] Consumer (calls the API) — no client exists yet; the app runs on mock data (ADR-001)
- Spec location (OpenAPI / GraphQL schema / proto): UNKNOWN

## Environments
| Environment | Base URL | Notes |
|---|---|---|
| Local | UNKNOWN | |
| Staging | UNKNOWN | |
| Production | UNKNOWN | |

## Authentication
- Scheme: UNKNOWN. Backend has anonymous sessions (`sessao_anonima`, only the token hash is stored) and user/gestor accounts with password hashes; how the client obtains and sends a token is UNKNOWN.
- Token location and format: UNKNOWN
- Refresh flow: UNKNOWN
- Logout / revocation: `sessao_anonima.revogado_em` null = active session; endpoint UNKNOWN
- Expiry semantics: `sessao_anonima.expira_em` null = never expires
- Whether `POST /ocorrencia` requires auth: UNKNOWN

## Conventions
- Versioning: UNKNOWN
- Content type: `multipart/form-data` for `POST /ocorrencia`; others UNKNOWN
- Date/time format and timezone: columns are `timestamptz`; JSON serialization format UNKNOWN
- Pagination: UNKNOWN
- Correlation / request ID header: UNKNOWN
- Error envelope (`StandardError`; empty fields are omitted):
  ```json
  { "statusCode": 400, "message": "", "response": {}, "internalCode": "", "description": "" }
  ```
  Field types beyond the example, and the set of `internalCode` values: UNKNOWN.

## Endpoints
| Feature | Method | Path | Request | Response | Auth | Errors | Source |
|---|---|---|---|---|---|---|---|
| Register occurrence | POST | `/ocorrencia` | multipart, see below | `{ "status": "RECEBIDA", "codigoRastreio": "string (max 20 chars)" }` | UNKNOWN | `StandardError` (400 shown in example; other codes UNKNOWN) | owner, 2026-11-18 |

Not yet known to exist or not: list categories, nearby demands, similar demands, tracking by `codigoRastreio`, device/session registration. Do not assume them.

### POST /ocorrencia (multipart)
| Field | Type | Rules |
|---|---|---|
| `categoriaId` | number | required |
| `fotos` | file[] | required, 1 to 5 files, up to 10MB each and 50MB total |
| `latitude` | number | required, -90..90 |
| `longitude` | number | required, -180..180 |
| `descricao` | string | required, not empty |

## Enums
| Enum | Values |
|---|---|
| `StatusOcorrencia` | `RECEBIDA` → `PROCESSANDO` → `ASSOCIADA` / `EM_REVISAO` / `NOVA_DEMANDA` |
| `StatusDemanda` | `ABERTA`, `EM_ANDAMENTO`, `RESOLVIDA` (terminal), `REJEITADA` (terminal) |
| `DecisaoMatching` | `ASSOCIAR`, `REVISAR`, `CRIAR_DEMANDA` |
| `DecisaoRevisao` | `ASSOCIAR`, `NAO_ASSOCIAR` |
| `Papel` (gestor) | `USUARIO`, `SERVIDOR_PUBLICO` |
| `TipoSinal` | `GEO`, `TEXTO`, `IMAGEM` |

## Data model (backend database)
Legend: PK primary key · FK foreign key · UQ unique · `?` nullable. Columns marked *internal* or *never expose* must not appear in any client DTO.

### Relations
```
categoria 1──* demanda 1──* ocorrencia *──1 usuario (optional)
    │                           │  └──* imagem
    └─────────────────────1──*──┘  *──1 dispositivo 1──* sessao_anonima
demanda 1──* historico_status_demanda *──0..1 gestor
ocorrencia + demanda ──► score (unique pair)
ocorrencia + demanda ──► matching_ocorrencia 1──0..1 revisao_matching *──1 gestor
```

### categoria
| Column | Type | Notes |
|---|---|---|
| id (PK) | integer | |
| codigo (UQ) | varchar(50) | BURACO, ESGOTO, POSTE_CAIDO, DEJETO |
| nome | varchar(120) | Buraco, Esgoto, Poste caído, Dejeto |
| raio_matching_metros | integer | > 0 (50, 100, 30 and 80; provisional values) |

### demanda
The consolidated urban problem, grouping several occurrences.

| Column | Type | Notes |
|---|---|---|
| id (PK) | bigint | |
| categoria_id (FK) | integer | |
| localizacao | geography(Point,4326) | x = longitude, y = latitude |
| status | StatusDemanda | |
| numero_protocolo | varchar(50) ? | public agency's protocol, filled by the gestor |
| criado_em, atualizado_em | timestamptz | |
| encerrado_em | timestamptz ? | only set when status is RESOLVIDA or REJEITADA |

### ocorrencia
An individual citizen report.

| Column | Type | Notes |
|---|---|---|
| id (PK) | bigint | |
| codigo_rastreio (UQ) | varchar(20) | lets the citizen follow the report |
| demanda_id (FK) | bigint ? | only set for ASSOCIADA and NOVA_DEMANDA |
| categoria_id (FK) | integer | |
| usuario_id (FK) | bigint ? | null = anonymous report |
| dispositivo_id (FK) | uuid | |
| descricao | text | |
| localizacao | geography(Point,4326) | |
| precisao_gps | double ? | >= 0, meters |
| status | StatusOcorrencia | |
| embedding_texto | vector(1024) ? | internal, do not expose |
| modelo_embedding_texto | varchar(60) ? | internal |
| criado_em, atualizado_em | timestamptz | |

### imagem
Binary lives in object storage (S3); the table keeps only the reference.

| Column | Type | Notes |
|---|---|---|
| id (PK) | bigint | |
| ocorrencia_id (FK) | bigint | |
| chave_armazenamento (UQ) | varchar(255) | S3 object key |
| tipo_conteudo | varchar(100) | MIME type |
| tamanho_bytes | bigint | > 0 |
| embedding | vector(1024) ? | internal |
| modelo_embedding | varchar(60) ? | internal |
| criado_em | timestamptz | |

### usuario (citizen with an account)
| Column | Type | Notes |
|---|---|---|
| id (PK) | bigint | |
| nome_usuario (UQ) | varchar(50) | |
| nome | varchar(120) | |
| email (UQ) | varchar(160) | |
| hash_senha | varchar(255) | never expose |
| criado_em | timestamptz | |

### gestor (panel operator)
| Column | Type | Notes |
|---|---|---|
| id (PK) | bigint | |
| nome_usuario (UQ) | varchar(50) | |
| nome | varchar(120) | |
| email (UQ) | varchar(160) | |
| hash_senha | varchar(255) | never expose |
| papel | Papel | |
| criado_em | timestamptz | |

### dispositivo
| Column | Type | Notes |
|---|---|---|
| id (PK) | uuid | |
| installation_id (UQ) | uuid | generated by the app at install time |
| plataforma | varchar(20) | |
| versao_sistema | varchar(30) ? | |
| versao_aplicativo | varchar(30) ? | |
| criado_em | timestamptz | |
| ultimo_acesso_em | timestamptz ? | |

### sessao_anonima
| Column | Type | Notes |
|---|---|---|
| id (PK) | uuid | |
| dispositivo_id (FK) | uuid | |
| token_hash (UQ) | varchar(128) | only the hash is stored |
| criado_em | timestamptz | |
| expira_em | timestamptz ? | null = does not expire |
| revogado_em | timestamptz ? | null = active session |

### score
Per-signal scores for an (ocorrencia, demanda) pair. The pair is unique.

| Column | Type | Notes |
|---|---|---|
| id (PK) | bigint | |
| ocorrencia_id, demanda_id (FK) | bigint | |
| score_localizacao | double | 0..1 |
| score_imagem | double ? | 0..1 |
| score_descricao | double ? | 0..1 |
| criado_em | timestamptz | |

### matching_ocorrencia
Insert-only, never updated. The (ocorrencia, candidate demanda) pair is unique.

| Column | Type | Notes |
|---|---|---|
| id (PK) | bigint | |
| ocorrencia_id (FK) | bigint | |
| demanda_candidata_id (FK) | bigint | |
| score_final | double | 0..1 |
| decisao | DecisaoMatching | |
| versao_modelo | varchar(120) ? | |
| criado_em | timestamptz | |

### revisao_matching
The gestor's decision on a matching under review.

| Column | Type | Notes |
|---|---|---|
| id (PK) | bigint | |
| matching_ocorrencia_id (FK, UQ) | bigint | one review per matching |
| gestor_id (FK) | bigint | |
| decisao | DecisaoRevisao | |
| criado_em | timestamptz | |

### historico_status_demanda
| Column | Type | Notes |
|---|---|---|
| id (PK) | bigint | |
| demanda_id (FK) | bigint | |
| gestor_id (FK) | bigint ? | null = transition made by the system |
| status_anterior | StatusDemanda ? | null at demanda creation |
| status_novo | StatusDemanda | |
| alterado_em | timestamptz | |

## Open questions
| Question | Owner | Raised on |
|---|---|---|
| Base URLs, auth flow (anonymous session vs account) and how the app obtains a token | backend | 2026-11-18 |
| Read endpoints for the app: categories, nearby demands, similar demands, tracking by `codigoRastreio`, my protocols | backend | 2026-11-18 |
| `numero_protocolo` (agency protocol, set by gestor) vs `codigoRastreio` (report tracking code): which one is the "protocolo" shown in screens 05/06? | product/backend | 2026-11-18 |
| Frontend mock shows "Encaminhada" (A6 in `IMPLEMENTATION_SPEC.md`); backend `StatusDemanda` has no such value | product/backend | 2026-11-18 |
| `POST /ocorrencia` has no `precisao_gps`, `dispositivo` or `installation_id` field: how are they sent (headers, session)? | backend | 2026-11-18 |
| Does the contract use JSON field names exactly as the table columns (snake_case) or camelCase? Only `codigoRastreio`, `categoriaId` and `statusCode` are confirmed | backend | 2026-11-18 |

## Change process
1. The provider updates the spec (or this file) first.
2. Consumers update DTOs, mappers, and client tests.
3. Breaking changes need a versioning or migration plan and explicit approval.
