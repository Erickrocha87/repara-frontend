---
title: Plano de pendências do app (mobile)
status: draft
approved-by:
created: 2026-11-26
area: app Flutter do cidadão (este repositório)
plano-geral: docs/specs/2026-11-26-plano-do-que-falta.md
---
# Plano de pendências do app (mobile)

Este é o recorte do app no plano geral (`docs/specs/2026-11-26-plano-do-que-falta.md`, neste repositório). O plano geral também cobre o backend (`C:\repara\backend\repara-backend`) e o painel web (`C:\repara\frontend\repara-web`).

Fontes:
- `git log` e `git status` (2026-11-26);
- `docs/PROJECT_CONTEXT.md`, `docs/API_CONTRACT.md`, `docs/DECISIONS.md` (M4), `docs/DEVICE_CHECKLIST.md` e `docs/DEPENDENCIES.md`;
- spec `2026-11-22-integracao-frontend-backend.md` (T18, Progress);
- redesign `2026-11-18-redesign-cidadao-mapa.md`.

O que não consegui confirmar está marcado **UNKNOWN**.

## Onde estamos
- **Git:** ramo `main`, 17 commits à frente do remoto e sem push.
- **Não commitados:** `docs/DEPENDENCIES.md`, as specs `2026-11-23-...` e `2026-11-24-...` e os planos de 2026-11-26.
- **Integração T0 a T18 commitada (`3d8cd4c`):**
  - cliente HTTP, sessão anônima com refresh, envio multipart com `Idempotency-Key`;
  - mapa com `GET /demandas`, consulta por código, Meus registros paginado;
  - conta e logout;
  - vínculo Google com o adaptador `google_sign_in` 7.2.0 (`lib/features/account/data/google_sign_in_*_gateway.dart`).
- **Config nativa do Google ausente:**
  - iOS: sem `GIDClientID` e sem URL scheme;
  - Android: o `applicationId` ainda é `com.example.repara`, o que trava o cliente OAuth Android.
- **Sem validação real:** nada rodou em emulador, em aparelho nem contra o backend real. Nenhum item do `DEVICE_CHECKLIST.md` foi executado.
- **Redesign (fases B a E):** superado pela integração na parte de API (1 a 5 fotos, Meus registros, consulta, Google e API real já existem). Sobram peças de UX: tela de resultado por status, minimapa, compartilhar e aviso "Salvos só neste aparelho". Se ainda são desejadas é **UNKNOWN**.
- **Contrato desatualizado:** `docs/API_CONTRACT.md` foi sincronizado em 2026-11-22. Ainda diz que não existe gestor nem painel e que só `ABERTA` é produzido. Desde então o painel passou a mudar status, protocolo e vínculo das ocorrências.
- **`docs/PROJECT_CONTEXT.md` defasado:** diz que a T18 está "em andamento".

## Tarefas
Modelo: S → haiku, M → sonnet, L → sonnet com `security-reviewer` em opus.

| ID | Tarefa | Tam. | Modelo | Depende de | Bloqueado por |
|---|---|---|---|---|---|
| MB-0 | O `contract-auditor` ressincroniza `docs/API_CONTRACT.md` com o BC (`C:\repara\backend\repara-backend\docs\API_CONTRACT.md`) e confere se `etapas_acompanhamento.dart` aguenta os efeitos do painel (lista abaixo da tabela) | S–M | sonnet | — | — |
| MB-1 | Ajustes no acompanhamento que a MB-0 apontar (com testes) | S–M | haiku/sonnet | MB-0 | — |
| MB-2 | Emulador contra o backend local (seção do DEVICE_CHECKLIST): sessão, envio de 5 fotos, consulta, paginação, logout | M | sonnet | BE-0 do backend | emulador Android |
| MB-3 | Aparelho físico (detalhe abaixo da tabela) | M | humano + qa | MB-2 | aparelho; iOS exige Mac com Xcode |
| MB-4 | `applicationId` e bundle id definitivos | S | haiku | — | decisão 8 |
| MB-5 | Config nativa do Google (T18): cliente Android (pacote + SHA-1), `GIDClientID` e URL scheme no iOS; vínculo real em aparelho | M | sonnet + opus sec | MB-4 | clientes OAuth do app; aparelho |
| MB-6 | Q5: pular a tela Entrar quando já há sessão guardada (padrão da spec: sim) | M | sonnet | — | — |
| MB-7 | Tela "Excluir conta" | M | sonnet | BE-6 do backend | decisão 6 |
| MB-8 | Habilitar "Levar os registros anteriores" | M | sonnet | BE-7 do backend | decisão 7 |
| MB-9 | MapTiler: logo e links de atribuição clicáveis, conferir `streets-v2` com pedido real, cota e alertas da chave | S–M | sonnet | — | aprovar `url_launcher`; chave de produção |
| MB-10 | Sobras do redesign: resultado por status, minimapa, compartilhar (`share_plus`) e aviso de envio de fotos à Voyage (QN2) | M cada | sonnet | — | decisão 13; aprovar `share_plus` |
| MB-11 | R-12: quem nega a localização não consegue registrar ("escolher no mapa") | M | sonnet | — | decisão de produto |
| MB-12 | Atualizar `docs/PROJECT_CONTEXT.md` (estado da T18, config nativa pendente) | S | haiku | — | — |

Efeitos do painel que a MB-0 precisa conferir:
- `statusOcorrencia` pode voltar a `PROCESSANDO` ou `RECEBIDA`;
- a ocorrência pode trocar de demanda (separar, categoria, unir);
- a linha do tempo pode repetir um status depois de uma reabertura;
- `REJEITADA` pode voltar a aparecer se a demanda for reaberta.

O que a MB-3 verifica no aparelho físico:
- câmera, GPS, galeria e permissões;
- tiles no APK de release;
- secure storage;
- release recusando `http`;
- `integration_test/report_flow_test.dart`.

## Dependências entre repositórios
Backend (`C:\repara\backend\repara-backend\docs\specs\2026-11-26-plano-pendencias-backend.md`):
- **MB-2 depende da BE-0** (validação em PostgreSQL real). Defeitos achados lá (BE-1) podem mudar respostas.
- MB-7 depende da **BE-6** (exclusão de conta).
- MB-8 depende da **BE-7** (T14b).
- A chave do mapa no APK só sai com a **BE-9** (proxy).
- O login Google real precisa do `GOOGLE_CLIENT_ID` também no backend (BK10).

Painel (`C:\repara\frontend\repara-web\docs\specs\2026-11-26-plano-pendencias-painel.md`): não há dependência direta. Quando o painel ligar o modo `api` (WD7), os servidores passam a mudar status e protocolo de verdade, e o app precisa já ter passado pela MB-0 e pela MB-1.

## Decisões do dono que tocam este repositório
| # | Decisão | Recomendação | Bloqueia |
|---|---|---|---|
| 6 | Exclusão de conta (LGPD; a Google Play exige isso em apps que criam conta) | Fazer antes de publicar com login Google | MB-7, publicação |
| 7 | T14b (levar relatos anteriores à conta) | Adiar para depois do lançamento; o botão segue desabilitado | MB-8 |
| 8 | `applicationId` definitivo | Decidir já (domínio do projeto invertido) | MB-4, MB-5, release |
| 12 | Provedor de mapa e geocodificação de produção (Q2) | MapTiler com chave dedicada e cota; proxy só se a cota vazar | MB-9 |
| 13 | Sobras do redesign e aviso de privacidade da Voyage (QN2) | Aviso: sim, antes do lançamento. O resto: só o que for usado | MB-10 |
| 15 | `lib/main.dart` foi resetado para o HEAD durante o redesign | Conferir se alguma mudança sua se perdeu | — |
| — | R-12 (registrar sem localização) | Permitir escolher o ponto no mapa, com `origemLocalizacao` sem GPS | MB-11 |

## Ações que só o dono pode fazer
- **Git:**
  - push dos 17 commits;
  - autorizar o commit dos docs pendentes (`DEPENDENCIES.md`, specs 11-23 e 11-24, planos de 11-26).
- **Clientes OAuth do app:**
  - cliente Web, cujo id é o `GOOGLE_CLIENT_ID`, o mesmo no backend;
  - cliente Android, com o pacote final e o SHA-1 da chave de assinatura;
  - cliente iOS.
- **Aparelhos:** Android físico (MB-3, MB-5); Mac com Xcode para o iOS.
- **Release:** assinatura do APK e do IPA, `API_BASE_URL` https de produção, `MAP_TILE_KEY` de produção e publicação nas lojas.
- **Aprovar dependências**, se quiser as tarefas: `url_launcher` (MB-9) e `share_plus` (MB-10).

## Ordem recomendada
1. **Já:**
   - push e commit dos docs;
   - decisão 8, seguida da MB-4;
   - MB-0, MB-1 e MB-12, que não dependem do banco real.
2. **Depois da BE-0 no backend:** MB-2 no emulador.
3. **Pré-lançamento:**
   - MB-5 e MB-3 no aparelho;
   - MB-6;
   - MB-9;
   - aviso de privacidade (parte da MB-10);
   - MB-7, junto com a BE-6.
4. **Depois do lançamento:** MB-8 (com a BE-7), MB-11 e o resto da MB-10.

## Riscos
- **Nada verificado em aparelho:** câmera, GPS, permissões, secure storage e tiles no release (`DEVICE_CHECKLIST.md`).
- **Nada contra o backend real:** os testes usam `MockClient`. O backend também nunca rodou em banco (BE-0).
- **Contrato defasado:** com o painel ativo, status que regridem ou mudam de demanda podem quebrar o acompanhamento (MB-0).
- **Google:** o sign-in real nunca rodou. `initialize` é chamado a cada tentativa, porque o nonce é novo em cada uma. `com.example.repara` inviabiliza o cliente OAuth Android.
- **MapTiler:** a chave é extraível do APK. Um release sem `MAP_TILE_KEY` usa tiles OSM de demonstração, o que a política da OSMF não permite em produção.
- **Sessão:** a limitação M4 foi aceita (ADR-007). Se o processo morrer entre o refresh e a gravação, o vínculo Google se perde nesse aparelho.
- **Trabalho só local:** 17 commits sem push.
