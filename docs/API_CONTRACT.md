# API contract — verified facts only

Source of truth for integration between this repository and other services.
Every entry needs a source: spec file, `path:line` in source code, backend documentation, or "confirmed by <person> on <date>".
Unknown values stay `UNKNOWN`. Never fill a value from naming conventions or guesses.

## Role of this repository
- [ ] Provider (serves the API)
- [ ] Consumer (calls the API)
- Spec location (OpenAPI / GraphQL schema / proto): UNKNOWN

## Environments
| Environment | Base URL | Notes |
|---|---|---|
| Local | UNKNOWN | |
| Staging | UNKNOWN | |
| Production | UNKNOWN | |

## Authentication
- Scheme: UNKNOWN
- Token location and format: UNKNOWN
- Refresh flow: UNKNOWN
- Logout / revocation: UNKNOWN
- Expiry semantics: UNKNOWN

## Conventions
- Versioning: UNKNOWN
- Content type: UNKNOWN
- Date/time format and timezone: UNKNOWN
- Pagination: UNKNOWN
- Correlation / request ID header: UNKNOWN
- Error envelope (shape + example): UNKNOWN

## Endpoints
| Feature | Method | Path | Request | Response | Auth | Errors | Source |
|---|---|---|---|---|---|---|---|

## Open questions
| Question | Owner | Raised on |
|---|---|---|

## Change process
1. The provider updates the spec (or this file) first.
2. Consumers update DTOs, mappers, and client tests.
3. Breaking changes need a versioning or migration plan and explicit approval.
