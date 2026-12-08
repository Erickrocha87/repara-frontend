# Repara

Aplicativo do cidadão para registrar problemas urbanos (buraco, esgoto, poste caído, dejeto). Este repositório é só o frontend Flutter; o backend é um app Spring separado (outro repositório).

O cidadão vê um mapa com demandas próximas, registra uma ocorrência com 1 a 5 fotos, descrição e local, recebe um código de acompanhamento (`RPR-XXXX-XXXX`) e consulta o andamento. O acesso é anônimo (sessão de dispositivo); o vínculo com uma conta Google depende de configuração (ver abaixo). A interface é em pt-BR.

## Requisitos

- Flutter estável com Dart `^3.13.1` (ver `pubspec.yaml`). Alvos: Android e iOS (web e desktop não são alvos da captura).
- Para o modo real: o backend rodando localmente (porta 8090) ou uma URL https.

## Como rodar

Instale as dependências:

```
flutter pub get
```

Modo mock (padrão em debug sem `API_BASE_URL`; dados de demonstração, sem backend):

```
flutter run
flutter run --dart-define=MOCK_SCENARIO=empty
```

Cenários aceitos: `success` (padrão), `empty`, `error`, `slow`.

Modo real, emulador Android (o emulador enxerga a máquina em `10.0.2.2`):

```
flutter run --dart-define=MOCK_MODE=false --dart-define=API_BASE_URL=http://10.0.2.2:8090
```

Modo real, aparelho Android físico (o `adb reverse` faz o aparelho enxergar o backend local):

```
adb reverse tcp:8090 tcp:8090
flutter run --dart-define=MOCK_MODE=false --dart-define=API_BASE_URL=http://localhost:8090
```

Modo real, backend de produção (Render; também na configuração "Repara - backend producao" da IDE):

```
flutter run --dart-define=MOCK_MODE=false --dart-define=API_BASE_URL=https://repara-me21.onrender.com --dart-define-from-file=dart_defines.local.json
```

Build de release com o backend de produção (só `https`):

```
flutter build apk --release --dart-define=API_BASE_URL=https://repara-me21.onrender.com --dart-define-from-file=dart_defines.local.json
```

Build de demonstração em release (dados mock, não distribuir como produção):

```
flutter build apk --release --dart-define=MOCK_MODE=true
```

## Variáveis de compilação (`--dart-define`)

Só em tempo de compilação, sem `.env`. Tudo o que vai no binário é público: nunca commite chaves.

| Variável | Para que serve |
|---|---|
| `MOCK_MODE` | `true` usa dados mock; `false` usa o backend. Se definida, sempre prevalece. Sem ela: mock quando não é release e `API_BASE_URL` está vazio |
| `API_BASE_URL` | Base do backend. Ignorada em mock. `http` só fora de release e só para `10.0.2.2`, `localhost` e `127.0.0.1`. Sem mock e sem ela, o app mostra uma tela de configuração em vez de abrir |
| `GOOGLE_CLIENT_ID` | Client id Web do Google (opcional). Sem ele, o botão Google fica desabilitado |
| `MOCK_SCENARIO` | Cenário do mock |
| `MAP_TILE_KEY` | Chave do MapTiler para os tiles do mapa. Sem ela, usa tiles de demonstração do OpenStreetMap (não distribuir assim) |
| `GEOCODING_KEY` | Chave da busca de endereços; usa `MAP_TILE_KEY` se faltar. Sem nenhuma chave, a busca fica oculta |

## Qualidade

```
bash .claude/harness/quality.sh --skip build
```

Roda formatação (`dart format`), análise (`flutter analyze`) e testes (`flutter test`). Os comandos ficam em `.harness/quality.conf`. A suíte não faz requisição de rede: HTTP, câmera, GPS e mapa são simulados. O fluxo de ponta a ponta contra o backend real e a validação em aparelho ainda não foram executados (`docs/DEVICE_CHECKLIST.md`).

## Estrutura

- `lib/app/`: bootstrap, tema e rotas (go_router).
- `lib/core/`: configuração (`config/`), cliente HTTP (`api/`), sessão de dispositivo (`session/`), formatação e widgets comuns.
- `lib/features/<feature>/{domain,data,application,presentation}`: `demands`, `map`, `report`, `tracking`, `account`.
- `test/`: espelha `lib/`.

## Documentação

- `docs/PROJECT_CONTEXT.md`: arquitetura, comandos, riscos e pendências.
- `docs/DECISIONS.md`: decisões de arquitetura (ADR-007 cobre o cliente HTTP e a sessão).
- `docs/API_CONTRACT.md`: fatos verificados do contrato com o backend.
- `docs/specs/`: specs das mudanças (integração com o backend em `2026-11-22-integracao-frontend-backend.md`).
- `docs/DEVICE_CHECKLIST.md`: verificações manuais em aparelho.
- `docs/DEPENDENCIES.md`: dependências aprovadas e permissões.
