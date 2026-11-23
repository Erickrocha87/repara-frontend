---
title: Painel do gestor (servidor da prefeitura) em Next.js
status: approved
approved-by: owner (2026-11-22; also approved P0 and D1)
level: L
created: 2026-11-22
areas: [web-painel (repo C:\repara\frontend\repara-web), backend (só propostas; repo C:\repara\backend\repara-backend)]
---
# Painel do gestor (web)

## Summary
Painel desktop, só com login, para servidores da prefeitura trabalharem a fila de demandas: ver ocorrências com fotos, mudar a situação com o protocolo oficial, unir e separar demandas, corrigir categoria e decidir as ocorrências `EM_REVISAO`. É um app novo em `C:\repara\frontend\repara-web` (Next 16.4.6, React 19.3, Tailwind 4.3.3, npm; só o template). O backend **não tem** login de gestor nem nenhuma rota de painel (BC "Routes at a glance", "Open questions": "`gestor` login `UNKNOWN`"). Por isso esta spec entrega: (1) a fundação e todas as telas no front contra um repositório de demonstração isolado; (2) a lista de lacunas do backend com contratos **PROPOSTA**; (3) os adaptadores HTTP só depois que o backend publicar o contrato.

**Fontes.** Telas: `Servidor.dc.html` (6 quadros, dado de terceiros; textos de exemplo como "Ana Souza", "SMMU 2026/018734" são ilustrativos). **BC** = `C:\repara\backend\repara-backend\docs\API_CONTRACT.md` (seção citada). **J:** = `src/main/java/com/repara/` e **R:** = `src/main/resources/` do backend (lidos em 2026-11-22). **ND** = docs de Next em `repara-web/node_modules/next/dist/docs/` (o `AGENTS.md` do repo manda lê-los antes de codar).

## Complexity
| Logic | Blast radius | Novelty | Sensitivity | Ambiguity | Verification | Total | Level |
|---|---|---|---|---|---|---|---|
| 2 | 2 | 2 | 2 | 2 | 2 | 12 | L |

- Logic 2: sessão BFF (cookie selado, expiração, 401), mutações concorrentes entre gestores (409), regras de transição e revisão com 0..N candidatas.
- Blast 2: app novo que depende de um contrato que ainda não existe no backend (front e back).
- Novelty 2: novo projeto, nova stack (Next/TS), primeiro login de servidor.
- Sensitivity 2: autenticação e RBAC de servidores, fotos e descrições de cidadãos (PII), auditoria.
- Ambiguity 2: quase todo dado do design depende de regra de produto ou backend inexistente (endereço, "relatos independentes", unir, revisão).
- Verification 2: só dá para verificar de ponta a ponta com o backend novo; até lá, testes com repositório demo e `fetch` injetado.

## Context
- Repo `repara-web` (lido): `package.json` (scripts `dev|build|start|lint`; sem teste), `next.config.ts` (`cacheComponents: true`, `partialPrefetching: true`, loader `@tailwindcss/turbopack`), `tsconfig.json` (`strict`, alias `@/*` → `src/*`), `eslint.config.mjs` (`core-web-vitals` + `typescript`), `src/app/{layout,page}.tsx`, `globals.css` (`@import "tailwindcss"`), `package-lock.json`, `AGENTS.md` (regra do Next), `.git`. Sem harness (`.claude/`, `.harness/`, `docs/`).
- Next 16 (ND, stack pack `stack-nextjs`): `middleware` virou `proxy.ts` (ND `03-file-conventions/proxy.md`); `cookies()`/`params`/`searchParams` são async; com `cacheComponents` a leitura de sessão fica atrás de `<Suspense>` (ND `02-guides/authentication-with-cache-components.md`); Server Actions só aceitam POST e comparam `Origin` com `Host` (ND `02-guides/data-security.md`, "Allowed origins"); `import 'server-only'` é tratado pelo Next sem pacote (ND `data-security.md`; `node_modules/next/dist/compiled/server-only`).
- Backend, fatos (A) usados: enums `StatusDemanda` `ABERTA|EM_ANDAMENTO|RESOLVIDA|REJEITADA` e `StatusOcorrencia` (BC "Enums"); categorias semeadas `BURACO|ESGOTO|POSTE_CAIDO|DEJETO`, ids gerados (BC "`GET /categorias`"); envelope `StandardError` e catálogo `internalCode` (BC "Error envelope", "internalCode catalogue"); `Instant` ISO-8601 UTC `Z`, `RT` (BC "Conventions"); código de rastreio 8 Crockford, `RPR-XXXX-XXXX` só na exibição (BC "Tracking code"); `relatos` = `COUNT(*)` das ocorrências da demanda (`J:repository/DemandaRepository` consultas nativas); `RESOLVIDA` sai do mapa público por padrão e `REJEITADA` sempre (BC "`GET /demandas`").
- Backend, modelo existente sem rota (código lido): `gestor` (`nome_usuario`, `nome`, `email`, `hash_senha`, `papel`; `R:db/migration/V2`, `J:entity/Gestor`); `Papel` = `USUARIO|SERVIDOR_PUBLICO` (`J:enums/Papel`); `demanda.numero_protocolo varchar(50)` nulo "até o gestor transcrever" e `encerrado_em` sse terminal (V3 `ck_demanda_encerrado_em`); `historico_status_demanda.gestor_id` nulo = sistema (V4); `revisao_matching (matching_ocorrencia_id UQ, gestor_id NOT NULL, decisao ASSOCIAR|NAO_ASSOCIAR)` sem serviço (V4, `J:matching/RevisaoMatchingRepository`); `score` por sinal e `matching_ocorrencia.score_final` (V4); `categoria.raio_matching_metros` nunca exposto (BC "Data model").
- `EM_REVISAO` nasce de 3 jeitos: uma candidata com decisão `REVISAR`, empate ambíguo entre várias `ASSOCIAR`, ou o varredor desistindo após falhas, **sem candidata** (`J:matching/MotorDecisao#decidir`, `J:matching/MatchingService#aplicar`, `J:repository/OcorrenciaRepository#encaminharParaRevisaoPorFalhas`). Não tem saída no código (BC "Discrepancies").
- **Não existe no backend:** endereço ou bairro (nenhuma coluna; grep `endereco|bairro|logradouro` só acha "endereço IP"); leitura de fotos (BC "imagem": "no endpoint that returns the photos"); conceito de "acompanhar" demanda; rotas `/gestor/*`. As rotas atuais exigem autoridade `ANONIMO` (sessão de dispositivo) ou `USUARIO` (`J:config/SecurityConfig`), então o painel **não** pode usá-las com um token de gestor.
- Idioma: UI pt-BR; código e docs em inglês; termos de domínio em português como no backend (`demanda`, `ocorrencia`, `categoria`). Esta spec segue o padrão das specs existentes (pt-BR com títulos em inglês).

## Acceptance criteria
**Fundação e configuração**
- **AC-1**: `src/server/config.ts` (`server-only`) valida o ambiente na subida: `PAINEL_MODO` ∈ `api|demo` (padrão `api`); em `api`, `REPARA_API_BASE_URL` é obrigatório, `https` em produção, `http` só para `localhost`/`127.0.0.1` fora de produção, sem userinfo, query ou fragment; `PAINEL_SESSION_SECRET` tem ≥ 32 bytes depois de decodificar (base64). Valor inválido mostra uma página pt-BR de erro de configuração que cita o nome da variável e nunca o valor. Nenhuma dessas variáveis usa `NEXT_PUBLIC_`.
- **AC-2**: `PAINEL_MODO=demo` com `NODE_ENV=production` é erro de configuração. Em demo, toda página do painel mostra a faixa fixa "Ambiente de demonstração: dados fictícios" e o adaptador HTTP não é criado. Fixtures e o repositório demo ficam só em `src/server/demo/`; uma regra `no-restricted-imports` do ESLint proíbe importar `@/server/demo` fora do ponto de seleção (`src/server/painel/repositorio.ts`).
- **AC-3**: o tema Tailwind (`@theme` em `globals.css`) define os tokens da seção "Design tokens"; Figtree vem de `next/font/google` (400 a 800); `<html lang="pt-BR">`; metadata com `robots: { index: false }`.
- **AC-4**: toda resposta tem `X-Frame-Options: DENY` (ou CSP `frame-ancestors 'none'`), `Referrer-Policy: no-referrer` e `X-Content-Type-Options: nosniff` (`headers()` em `next.config.ts`). Nenhum dado de gestor passa por `use cache` compartilhado entre usuários.

**Cliente do backend e erros**
- **AC-5**: `src/server/api/client.ts` recebe `fetch` injetado, monta a URL a partir da base, envia JSON e o bearer da sessão (só no servidor), com timeout de 15 s para leitura e 30 s para mutação (`AbortSignal.timeout`), e não repete mutações sozinho. O `StandardError` é lido e o `internalCode` vira `PainelFailure` pela tabela "Mapeamento de erros". Código desconhecido ou envelope ausente é mapeado pelo status; JSON de sucesso malformado vira `respostaInvalida`, sem crash. A UI só mostra texto pt-BR do app, nunca `message`/`description` do servidor.
- **AC-6**: nenhum log, `toString`, `JSON.stringify` de falha ou página de erro contém token, cookie, e-mail, senha, descrição, coordenada, código de rastreio ou URL com query (teste com valores sentinela).

**Sessão e acesso**
- **AC-7**: o login bem-sucedido grava o cookie `__Host-repara_painel` com `HttpOnly`, `Secure`, `SameSite=Lax`, `Path=/`, sem `Domain` e com `Max-Age` ≤ expiração da sessão do backend. O conteúdo é selado com AES-256-GCM (`node:crypto`) usando `PAINEL_SESSION_SECRET`. Cookie adulterado, com chave antiga ou vencido conta como sem sessão e é apagado. O token do backend nunca chega a um Client Component: o shell recebe só `{ nome, papel }`.
- **AC-8**: sem sessão válida, toda rota do painel redireciona para `/entrar`. `src/proxy.ts` faz o redirecionamento otimista, e a DAL `getGestorAtual()` confere de novo em cada página, Server Action e Route Handler. Uma Server Action sem sessão devolve `naoAutenticado` sem chamar o backend. Um 401 do backend apaga o cookie e leva a `/entrar?expirou=1` ("Sua sessão expirou. Entre novamente."). Um 403 mostra "Você não tem permissão para esta ação." sem deslogar.
- **AC-9**: "Sair" é um `<form>` com Server Action (POST, nunca GET). Chama o logout do backend (B1) sem bloquear em caso de falha, sempre apaga o cookie e vai para `/entrar`.
- **AC-10**: mutações só por Server Actions (checagem de Origin do Next; `serverActions.allowedOrigins` fica sem valor). Route Handlers são só GET e não alteram estado.

**Entrar (RF20)**
- **AC-11**: o formulário tem e-mail (`type=email`, `autocomplete=username`), senha (`autocomplete=current-password`) e um botão mostrar/ocultar com `aria-pressed` e rótulo. Os dois campos são obrigatórios. Durante o envio o botão fica desabilitado, o que evita envio duplo. Falhas: credencial inválida vira "E-mail ou senha incorretos." (a mesma mensagem para e-mail desconhecido e senha errada); 429 vira "Muitas tentativas. Tente de novo em N min." (`Retry-After`); 503 ou rede vira "Não foi possível entrar agora. Tente em instantes.". Depois da falha a senha é limpa e o e-mail fica. Há o aviso "Acesso restrito. As ações ficam registradas com seu nome." e "Esqueci minha senha" mostra "Fale com o administrador do painel para redefinir sua senha." (A5).
- **AC-12**: quem já tem sessão e abre `/entrar` vai para `/demandas`.

**Fila de demandas (RF21)**
- **AC-13**: `/demandas` abre na aba "Não encerradas" (`ABERTA`+`EM_ANDAMENTO`); a aba "Encerradas" mostra `RESOLVIDA`+`REJEITADA`. Cada aba mostra seu total. Filtros: situação (dentro da aba), categoria (lista do repositório) e bairro, que fica oculto enquanto o repositório disser `suportaBairro=false` (B9). O estado fica em `searchParams` (`aba`, `situacao`, `categoria`, `bairro`, `q`, `pagina`); um valor inválido cai no padrão.
- **AC-14**: a ordem vem do repositório: mais relatos primeiro e, no empate, `criadoEm` mais antigo (nas encerradas, A7). Colunas: `#` (posição global = deslocamento + índice + 1), Problema (ícone e nome da categoria), Local (endereço e bairro, ou "Endereço indisponível"), Relatos, Em aberto, Situação (pill com texto), Protocolo oficial (o valor ou "Não informado"). "Em aberto" conta dias inteiros desde `criadoEm` em `America/Sao_Paulo` ("Hoje", "1 dia", "N dias"). Com ≥ 30 dias (A6) leva ícone de relógio, cor `warn` e peso 700, para que a cor não seja o único sinal. Cada linha tem um link para `/demandas/{id}` na célula Problema e no chevron (`aria-label="Abrir demanda {id}"`). Há 50 itens por página com "Anterior" e "Próxima" (A8).
- **AC-15**: a busca aceita código de rastreio, protocolo oficial ou endereço. Um texto que normaliza para um código válido (trim, maiúsculas, prefixo `RPR-` opcional, sem traços nem espaços, 8 caracteres de `0-9A-HJKMNP-TV-Z`) vai para uma Server Action que acha a demanda e redireciona para `/demandas/{id}`, sem o código passar pela URL. Se não houver demanda: "Nenhuma demanda para este código.". Qualquer outro texto vai como `q`.
- **AC-16**: os estados são skeleton no carregamento; vazio ("Nenhuma demanda não encerrada." ou, com filtros, "Nenhuma demanda com estes filtros." e "Limpar filtros"); e erro com "Tentar novamente".

**Demanda (RF22, RF25, RF27)**
- **AC-17**: o cabeçalho mostra ícone e nome da categoria, pill de situação, endereço (ou "Endereço indisponível") e a trilha "Fila de demandas / Demanda {id}". Indicadores: relatos; "N dias em aberto, desde D mmm" (encerrada: "Encerrada em D mmm"); protocolo oficial ou "Não informado". Id inexistente abre `not-found` ("Demanda não encontrada", com link para a fila).
- **AC-18**: as ocorrências vêm das mais recentes para as mais antigas, 10 por página, com "Mostrar mais N ocorrências" (A9). Cada cartão tem:
  - autor: "Relato anônimo" ou "Relato com conta", sem nome nem e-mail (A3);
  - data e hora em pt-BR;
  - de 1 a 5 miniaturas `<img src="/api/fotos/{id}">` com `alt="Foto N do relato de {data}"`, que abrem ampliadas num diálogo acessível;
  - a descrição como texto puro;
  - "GPS ±N m" quando há precisão e "A N m do centro da demanda";
  - a etiqueta de origem: "Agrupada automaticamente", "Confirmada na revisão por {nome}" ou nenhuma.
- **AC-19**: a coluna lateral tem "Ciclo de vida" (estático, pela situação atual), "Histórico de situação" (situação, data e hora, "pelo sistema" ou "por {nome}") e "Raio de agrupamento N m". O mini-mapa fica fora (A10).
- **AC-20**: numa demanda encerrada, "Alterar situação", "Unir", "Separar" e "Corrigir categoria" ficam desabilitados com o texto "Demanda encerrada." (A11).

**Alterar situação (RF23, RF24)**
- **AC-21**: é um diálogo com `role=dialog`, `aria-labelledby`, foco preso, Esc para fechar e foco de volta no gatilho. Mostra a situação atual e oferece só as `transicoesPermitidas` do repositório, sem nenhuma pré-selecionada.
  - "Em andamento" abre o campo obrigatório "Protocolo oficial": trim, 1 a 50 caracteres (o tamanho da coluna, V3), já preenchido com o `numeroProtocolo` existente.
  - "Salvar situação" fica desabilitado enquanto o formulário é inválido ou está enviando.
  - Sucesso: o diálogo fecha, detalhe e fila são revalidados, e "Situação alterada para X." é anunciado em `aria-live`.
  - 409: "Esta demanda mudou enquanto você editava." e os dados são recarregados.
  - Erro de campo: aparece no campo.
  - O rodapé diz "Quem acompanha esta demanda passa a ver a nova situação." (sem número de pessoas, B13).

**Unir demandas (RF26)**
- **AC-22**: o diálogo lista as candidatas do repositório: mesma categoria, não encerradas e diferentes da atual, das mais próximas para as mais distantes. Cada uma mostra endereço (ou "Demanda {id}"), "Demanda {id}, a N m daqui", relatos e situação. A busca por endereço ou número é feita no servidor. Ao escolher uma, aparece "Resultado: demanda {atual} com {soma} relatos" (soma só para exibir), mais o texto explicativo do design. "Unir demandas" chama a Server Action; no sucesso, revalida e a absorvida sai da fila. Sem candidatas: "Nenhuma demanda da mesma categoria por perto.".

**Separar e corrigir categoria**
- **AC-23**: "Separar em nova demanda" pede confirmação num diálogo. No sucesso, o cartão sai da lista e um aviso traz o link "Ver nova demanda {id}". Fica desabilitado quando a demanda tem uma só ocorrência (A12).
- **AC-24**: "Corrigir categoria" abre o painel embutido com as categorias como botões `aria-pressed`, a atual marcada "atual". "Salvar categoria" fica desabilitado enquanto a escolha é a atual. O texto diz "Com a categoria X, esta ocorrência sai desta demanda e é agrupada de novo com demandas de X próximas.". No sucesso, o cartão sai da lista e aparece um aviso.

**Revisão de agrupamento**
- **AC-25**: `/revisao` abre o primeiro item da fila de revisão (mais antigos primeiro, A13), com "i de N", Anterior e Próxima (`/revisao/{ocorrenciaId}`) e o total N no badge do menu. Coluna "Nova ocorrência": código `RPR-XXXX-XXXX`, categoria, endereço ou "Endereço indisponível", fotos, descrição, autor anônimo ou com conta, data e "GPS ±N m".
- **AC-26**: pode haver de 0 a N candidatas.
  - Com N ≥ 2: aparece o seletor "Candidata i de N", ordenado por `scoreFinal` decrescente.
  - Cada candidata mostra id (link), categoria, endereço, situação, até 2 fotos com "Mais N fotos", relatos, dias em aberto e protocolo.
  - Sinais Localização, Imagem, Descrição e Combinado: `round(score*100)%`, com barra e texto; um sinal ausente mostra "Sem dado". Localização traz "A N m, dentro do raio de R m".
  - Nenhum texto explicativo é inventado (o backend não gera "Ângulos e iluminação diferentes").
  - Com 0 candidatas: "O sistema não conseguiu comparar esta ocorrência." e só a ação "Criar nova demanda".
- **AC-27**: "É o mesmo problema" associa à candidata selecionada e "São problemas diferentes" cria uma demanda nova. As duas ações têm estado de envio e guarda contra envio duplo. No sucesso, vai para o próximo item ou para o vazio ("Nenhuma ocorrência em revisão.", com link para a fila). 409 (outro gestor já decidiu) mostra um aviso e avança.

**Geral**
- **AC-28**: toda região assíncrona tem os estados loading, vazio, erro e sucesso (`loading.tsx`, `error.tsx` e `not-found.tsx` por segmento). Erros nunca mostram texto do servidor nem stack.
- **AC-29**: tudo funciona pelo teclado, com foco visível (anel de 2px `brand`). As tabelas usam `<th scope>`. A cor nunca é o único sinal.
- **AC-30**: depois de cada tarefa passam `npm run lint`, `npx next typegen && npx tsc --noEmit`, `npm test` (depois de D1) e `npm run build`. Nenhum teste faz rede real.

## Out of scope
- Implementar o backend (B1 a B14 são propostas para o repo do backend; migrations e dependências lá exigem aprovação humana). Editar `docs/API_CONTRACT.md` deste repo (é o contrato do app Flutter).
- Tela "Mapa" do menu (sem quadro; o item fica oculto, A14). Mini-mapa da demanda. Gestão de usuários gestores, recuperação de senha e 2FA. Notificação a cidadãos. Mobile ou responsivo abaixo de 1280 px. Internacionalização.

## Design
**Arquitetura (ADR candidatos, para `repara-web/docs/DECISIONS.md` depois do `/harness-init` lá)**
- **ADR-W1, BFF obrigatório:** o navegador nunca fala com o backend. Server Components, Server Actions e Route Handlers chamam o backend no servidor com `REPARA_API_BASE_URL` (só servidor). Assim, não precisa de CORS nem de CSRF no Spring, e token e URL não chegam ao bundle. Alternativa descartada: o navegador chamar o backend com o cookie do backend (exigiria CORS, CSRF e cookie cross-site no Spring).
- **ADR-W2, sessão em cookie selado:** o cookie httpOnly `__Host-repara_painel` guarda o token do backend, a expiração e `{nome, papel}`, selados com AES-256-GCM via `node:crypto` (sem dependência nova). Alternativas: `iron-session` (dependência; o ND usa nos exemplos), sessão no servidor (exige Redis ou banco) e `localStorage` (proibido pelo stack pack). **Requisito para B1:** a renovação não pode ter corrida entre requisições paralelas do mesmo navegador (os RSC chegam em paralelo). Por isso recomenda-se token de sessão opaco, **não rotativo**, com expiração ociosa e absoluta e revogação no logout. Um refresh rotativo, como o do dispositivo, só serve com janela de reuso.
- **ADR-W3, fonte de dados por porta:** `PainelRepositorio` e `AutenticacaoGestor` são interfaces em `src/server/painel/`. O adaptador `http/` entra depois do backend; o `demo/` fica isolado (AC-2). Os tipos de domínio seguem as propostas B* e serão ajustados ao contrato real (o `contract-auditor` cria `repara-web/docs/API_CONTRACT.md`).
- **ADR-W4, validação na borda:** parsers escritos à mão, com type guards e sem `as` sobre dado externo, como os DTOs do app Flutter (ADR-007). `zod` fica como dependência proposta (D2), sem bloquear.
- **Cache:** com `cacheComponents`, as páginas do painel leem a sessão atrás de `<Suspense>` (`loading.tsx`) e não usam `use cache` em dados do gestor. As mutações revalidam pela API de cache documentada no ND da versão instalada (`revalidatePath`/`updateTag`; confirmar no ND antes de codar).

**Estrutura** (`repara-web/src/`): `app/` (rotas finas), `features/{entrar,fila,demanda,revisao}/` (componentes e Server Actions por tela), `ui/` (design system), `server/{config.ts, api/, session/, painel/, demo/}` (tudo `server-only`), `lib/format/` (datas, dias em aberto, distância, código `RPR-`), `proxy.ts`.

**Mapa tela → rotas e componentes**
| Tela | Rota (App Router) | Componentes principais | Estados |
|---|---|---|---|
| Entrar | `app/(publico)/entrar/page.tsx` + action `entrar` | `LoginHero`, `LoginForm` (client), `PasswordField` | pendente, erro por tipo |
| Shell | `app/(painel)/layout.tsx` | `Sidebar` (marca, nav com contadores, `GestorBadge`, `SairButton`), `DemoBanner` | contadores com skeleton |
| Fila | `app/(painel)/demandas/page.tsx` | `FilaHeader` + `BuscaDemanda`, `AbasSituacao`, `FiltroSelect` x3, `TabelaFila`, `Paginacao` | loading, vazio, vazio filtrado, erro |
| Demanda | `app/(painel)/demandas/[id]/page.tsx` | `DemandaHeader`, `Indicadores`, `ListaOcorrencias` > `OcorrenciaCard` (`FotoGrade`, `CorrigirCategoriaPainel`, `SepararDialog`), `CicloDeVida`, `HistoricoSituacao`, `RaioAgrupamento` | loading, not-found, erro, encerrada |
| Alterar situação | diálogo client na página da demanda + action `alterarSituacao` | `Dialog`, `RadioCard`, `ProtocoloField` | pendente, 409, erro de campo |
| Unir | diálogo client + action `unirDemandas` | `Dialog`, `BuscaCandidatas`, `RadioCard` (candidata), `ResultadoUniao` | loading, vazio, pendente |
| Revisão | `app/(painel)/revisao/page.tsx` e `revisao/[ocorrenciaId]/page.tsx` + action `decidirRevisao` | `ComparacaoLado` x2, `SeletorCandidata`, `SinaisSemelhanca`, `BarraDecisao` | loading, vazio, 0 candidatas, 409 |
| Fotos | `app/api/fotos/[id]/route.ts` (GET) | proxy de bytes (ver Segurança) | 401, 404, erro |

**Design tokens** (do `Servidor.dc.html`, `:root`): ink `#16201D`, ink-2 `#4E5A56`, ink-3 `#66716D`, line `#E3E8E6`, line-2 `#D2D9D6`, canvas `#F4F6F5`, white `#FFFFFF`, brand `#0B7A58`, brand-ink `#075C42`, brand-tint `#E2F1EA`, warn `#A3470A`. Situação (fg/bg): `ABERTA` "Aberta" `#8A4B00`/`#FCEFD6`; `EM_ANDAMENTO` "Em andamento" `#1C4FA6`/`#E3ECFB`; `RESOLVIDA` "Resolvida" `#075C42`/`#DFF1E8`; `REJEITADA` "Rejeitada" `#4E5A56`/`#ECEFEE`. Categoria por `codigo` (cor/fundo, ícone do `<symbol>` do HTML): `BURACO` `#C9500C`/`#FCEBDF`; `ESGOTO` `#0A6A94`/`#DFF0F8`; `POSTE_CAIDO` `#6442C2`/`#ECE6FA`; `DEJETO` `#7A5718`/`#F3ECDD`. Um `codigo` desconhecido usa ink-2 sobre canvas com ícone genérico (BC "Enums": tolerar valores novos). Status desconhecido vira pill neutra com o próprio texto. Tipografia Figtree: h1 28/800/-0.03em; subtítulo 15; corpo 14.5 a 15; ajuda 13.5; números `tabular-nums`. Raios: 9, 10, 11, 12, 14 e 18 px; pill 999. Barra lateral de 268 px, desktop ≥ 1280 px.

**Mapeamento de erros** (`internalCode` de BC; os códigos novos de B1 a B14 entram quando existirem):
| Causa | `PainelFailure` | Mensagem |
|---|---|---|
| `NAO_AUTENTICADO` | `naoAutenticado` (login: `credenciaisInvalidas`, código real UNKNOWN, B1) | AC-8 / AC-11 |
| `ACESSO_NEGADO` | `acessoNegado` | "Você não tem permissão para esta ação." |
| `RECURSO_NAO_ENCONTRADO` | `naoEncontrado` | por contexto |
| `CONFLITO` | `conflito` | AC-21 / AC-27 |
| `VALIDACAO_FALHOU` (com `response[].campo`), `CORPO_ILEGIVEL`, `PARAMETRO_*`, `REQUISICAO_INVALIDA`, `TIPO_MIDIA_*`, `CORPO_MUITO_GRANDE` | `requisicaoInvalida(campos)` | "Algum dado não foi aceito. Revise e tente novamente." |
| `LIMITE_EXCEDIDO` + `Retry-After` | `limiteExcedido(s)` | "Muitas tentativas. Aguarde N s." |
| `SERVICO_INDISPONIVEL` | `servicoIndisponivel` | "Serviço indisponível. Tente em instantes." |
| `ERRO_INTERNO`, 5xx | `servidor` | "Erro no servidor. Tente novamente." |
| sem envelope ou código desconhecido | pelo status (400, 401, 403, 404, 409, 429, 5xx) | — |
| rede / timeout / parse | `semConexao` / `tempoEsgotado` / `respostaInvalida` | — |

## Dados e ações por tela: (A) já existe vs (B) falta no backend
Legenda: **A** = fato de BC ou do código (fonte citada); **B** = lacuna (`Bn`, ver tabela consolidada). Tudo marcado B é PROPOSTA e não pode ser tratado como fato.

| Tela | Dado / ação | Classe | Fonte ou lacuna |
|---|---|---|---|
| Entrar | e-mail e senha de servidor cadastrado | B1 | tabela `gestor` com `hash_senha` existe (V2); não há rota, algoritmo de hash nem cadastro (UNKNOWN) |
| Entrar | "ações registradas com seu nome" | B12 | só `historico_status_demanda.gestor_id` e `revisao_matching.gestor_id` existem (V4) |
| Shell | nome e papel do gestor; contadores 59 e 4 | B1, B2, B11 | `gestor.nome`, `papel` (V2); sem rota |
| Fila | situação, categoria, `numeroProtocolo`, `criadoEm`, `encerradoEm`, `relatos`, id | A (campos) / B2 (rota) | BC "`GET /demandas/{id}`", "`GET /demandas`", mas só com `ANONIMO`, posição arredondada, sem ordem por relatos e caixa ≤ 0,5° |
| Fila | ordem relatos desc + mais antiga | B2 | hoje `criado_em DESC` (BC "`GET /demandas`") |
| Fila | "relatos independentes" | B10 | hoje `COUNT(*)` das ocorrências (`DemandaRepository`); a definição de "independente" é UNKNOWN |
| Fila | abas e filtros de situação e categoria | B2 | valores A (BC "Enums"); filtro de status de BC não aceita `REJEITADA` |
| Fila | bairro, endereço, busca por endereço | B9 | não existe coluna nem geocodificação (S10 MISSING em `2026-11-19-backend-gap-e-tarefas.md`) |
| Fila | busca por protocolo / código | B2 | as colunas `numero_protocolo` e `codigo_rastreio` existem (V3) |
| Demanda | cabeçalho, histórico com autor | A (situação, `historico` sem autor) / B3 | BC "`GET /demandas/{id}`" esconde o gestor; o painel precisa do nome |
| Demanda | ocorrências: data, descrição, `precisaoGps`, distância ao centro | B3 | colunas existem (V3); sem rota; a distância exige a posição sem arredondamento |
| Demanda | fotos | B4 | `imagem.chave_armazenamento` (V3); "no endpoint that returns the photos" (BC "imagem") |
| Demanda | autor (@usuario) | B14 | `ocorrencia.usuario_id` (V3); expor identidade é decisão de LGPD (Q6) |
| Demanda | "Agrupada automaticamente" / "Confirmada na revisão por" | B3 | deriváveis de `matching_ocorrencia.decisao` e `revisao_matching.gestor_id` (V4) |
| Demanda | raio de agrupamento | B3 | `categoria.raio_matching_metros` (V2), hoje nunca exposto |
| Demanda | separar ocorrência / corrigir categoria | B7 / B8 | nenhum serviço; o CHECK `ck_ocorrencia_demanda` (V3) restringe os estados |
| Alterar situação | transições e `numeroProtocolo` obrigatório em `EM_ANDAMENTO` | B5 | enums e CHECK `encerrado_em` (V3) existem; nenhuma transição no código (BC "Open questions") |
| Alterar situação | "6 pessoas acompanham" | B13 | não existe conceito de acompanhar |
| Unir | candidatas da mesma categoria, mais próximas primeiro, busca | B6 | sem rota; precisa de posição real e distância |
| Unir | absorvida sai da fila e do mapa | B6 | `ck_demanda_status` só tem 4 valores (V3): falta estado ou coluna de "unida em" (migration) |
| Revisão | ocorrências `EM_REVISAO` e total | B11 | o status existe (BC "Enums"); sem rota |
| Revisão | candidatas e scores por sinal + final | B11 | `score` e `matching_ocorrencia` (V4); internos hoje |
| Revisão | decisão associar / não associar | B11 | `revisao_matching` (V4) sem serviço; com 0 candidatas não há `matching_ocorrencia` para referenciar |

## Backend gaps (consolidado; PROPOSTA, nada disto é fato)
| ID | Lacuna | Proposta de contrato (PROPOSTA / UNKNOWN) | Toca schema? | Bloqueia |
|---|---|---|---|---|
| B1 | Login de gestor | `POST /gestor/sessao` `{email, senha}` → `200 {token, expiraEm, gestor:{nome, papel}}`; `POST /gestor/sessao/encerrar` 204; `GET /gestor/me`. Token opaco não rotativo (ADR-W2); tempos ocioso e absoluto UNKNOWN. Autoridade nova (nome UNKNOWN: `GESTOR` ou `SERVIDOR_PUBLICO`), separada de `ANONIMO`/`USUARIO`. Hash de senha com o `PasswordEncoder` do Spring Security (sem dependência nova, a confirmar). Rate limit e bloqueio por e-mail e IP com `429 LIMITE_EXCEDIDO`. `internalCode` de credencial inválida UNKNOWN. Cadastro de gestores (seed/CLI) UNKNOWN | sim (tabela `sessao_gestor`) | T15, AC-7 a AC-12 reais |
| B2 | Fila ordenada | `GET /gestor/demandas?aba=abertas\|encerradas&status=&categoriaId=&bairro=&q=&pagina=&tamanho=` → `{itens:[{id, categoria, status, relatos, criadoEm, encerradoEm?, numeroProtocolo?, endereco?, bairro?}], total, totaisPorAba}`; ordem relatos desc, `criado_em` asc; paginação por deslocamento (os relatos mudam e quebrariam um cursor); `GET /gestor/demandas/por-codigo` (código no corpo, POST) | não (índices talvez) | AC-13 a AC-16 reais |
| B3 | Detalhe completo | `GET /gestor/demandas/{id}` → campos da B2 + posição sem arredondamento, `raioAgrupamentoMetros`, `historico:[{status, em, gestorNome?}]`, `transicoesPermitidas`, versão para concorrência (`atualizadoEm` ou ETag); `GET /gestor/demandas/{id}/ocorrencias?pagina=` → `{id, criadoEm, descricao, precisaoGps?, distanciaMetros, identificada:boolean, origem: AUTOMATICA\|REVISAO\|MANUAL, revisadaPor?, imagens:[{id}]}` | não | AC-17 a AC-20 |
| B4 | Leitura de fotos | `GET /gestor/imagens/{id}` com bearer de gestor, transmite os bytes já sanitizados (`image/jpeg\|png`), `Cache-Control: private, no-store`; URLs pré-assinadas de S3 descartadas (vazam por histórico e Referer) | não | AC-18, AC-25 |
| B5 | Alterar situação | `POST /gestor/demandas/{id}/situacao` `{status, numeroProtocolo?, versao}`; `EM_ANDAMENTO` exige `numeroProtocolo` (1..50; formato UNKNOWN); terminal grava `encerrado_em`; grava histórico com `gestor_id`; transições permitidas, reabertura e edição de protocolo UNKNOWN (Q2); `409 CONFLITO` em versão velha | não | AC-21 |
| B6 | Unir | `GET /gestor/demandas/{id}/candidatas-uniao?q=` (mesma categoria, não encerradas, por distância); `POST /gestor/demandas/{id}/unir` `{demandaOrigemId, versao}`: move as ocorrências e marca a origem como unida (estado ou coluna nova); o que acontece com protocolo e status divergentes e com `GET /demandas/{origem}` do cidadão é UNKNOWN (Q3) | **sim** | AC-22 |
| B7 | Separar | `POST /gestor/ocorrencias/{id}/separar` → `{demandaNovaId}`: demanda `ABERTA` na posição da ocorrência, com histórico; o caso de ocorrência única é UNKNOWN | não | AC-23 |
| B8 | Corrigir categoria | `POST /gestor/ocorrencias/{id}/categoria` `{categoriaId}`: tira da demanda, troca a categoria e devolve ao matching (status e `demanda_id` respeitando `ck_ocorrencia_demanda`); reaproveitar embeddings e lidar com demanda vazia é UNKNOWN | talvez | AC-24 |
| B9 | Endereço e bairro | Geocodificação reversa na criação da demanda (provedor, chave, custo e LGPD UNKNOWN) + colunas `endereco` e `bairro`; ou cortar do MVP | **sim** | filtro bairro, busca por endereço, coluna Local |
| B10 | Relatos independentes | Definir (ocorrências distintas por dispositivo ou conta? janela?) e expor `relatos` com essa regra | talvez | ordem da fila |
| B11 | Revisão | `GET /gestor/revisoes?pagina=` → `{itens:[{ocorrencia (como B3), candidatas:[{demanda (como B2), scoreLocalizacao, scoreImagem?, scoreDescricao?, scoreFinal, distanciaMetros, raioMetros}]}], total}`; `POST /gestor/revisoes/{ocorrenciaId}` `{decisao: ASSOCIAR, demandaId} \| {decisao: NAO_ASSOCIAR}` → ASSOCIADA ou NOVA_DEMANDA + `revisao_matching`. Com 0 candidatas falta onde gravar a decisão (Q4) | talvez | AC-25 a AC-27 |
| B12 | Auditoria | Tabela `registro_acao_gestor` (gestor, ação, alvo, em) para login, situação, unir, separar, categoria e revisão; tela de consulta fora do escopo | **sim** | texto da tela Entrar (promessa) |
| B13 | "N pessoas acompanham" | Sem conceito; definir (dispositivos ou contas distintos com ocorrência?) ou cortar | talvez | rodapé do AC-21 |
| B14 | Autor da ocorrência | Expor só `identificada:boolean` (proposta) ou nome/usuário (exige decisão de LGPD) | não | AC-18 |
Também: `GET /categorias` exige `ANONIMO` (`J:config/SecurityConfig`): o painel precisa de `GET /gestor/categorias` ou da autoridade do gestor nessa rota (incluído em B2).

## O que dá para fazer já vs. o que espera o backend
- **Já (contra o repositório demo, com fatos A):** T0 a T14. Fundação, design system, cliente HTTP com o envelope e o catálogo reais (A), sessão BFF completa com um `AutenticacaoGestor` demo, e todas as telas com estados e testes. Nada disso vai para produção antes de T15, porque `demo` é recusado em produção (AC-2).
- **Espera o backend:** T15 (adaptadores HTTP), um por entrega de B1 a B11, depois do contrato publicado em BC e copiado por `contract-auditor` para `repara-web/docs/API_CONTRACT.md`.

## Tasks (repo `repara-web`)
Pré-requisitos humanos: **P0** `/harness-init` em `repara-web` (`quality.conf`: lint `npm run lint`, typecheck `npx next typegen && npx tsc --noEmit`, test `npm test`, build `npm run build`). **D1** aprovar as devDependencies de teste: `vitest`, `@vitejs/plugin-react`, `jsdom`, `@testing-library/react`, `@testing-library/dom`, `@testing-library/user-event` (versões a fixar). **D2** `zod` (opcional). **D3** `@playwright/test` (opcional, T16).

| ID | Título | Arquivos | ACs | Depende de | Nível | Modelo | Pronto quando |
|---|---|---|---|---|---|---|---|
| T0 | Fundação: pastas, tokens `@theme`, Figtree, layout raiz pt-BR, metadata noindex, headers de segurança, `.env.example` sem segredos, script `typecheck` | `src/app/{layout.tsx,globals.css,page.tsx}`, `next.config.ts`, `.env.example`, `package.json` (scripts), `eslint.config.mjs` | AC-3, AC-4 | P0 | S | haiku | lint + typecheck + build verdes; página inicial redireciona para `/demandas` |
| T1 | Runner de testes: `vitest.config.ts` (jsdom, alias `@/`, `server-only` → `next/dist/compiled/server-only/empty.js`), `npm test`, teste fumaça | `vitest.config.ts`, `package.json`, `src/test/setup.ts` | AC-30 | D1, T0 | S | haiku | `npm test` passa |
| T2 | Config `server-only` + cliente do backend + `PainelFailure` + tabela de erros | `src/server/config.ts`, `src/server/api/{client,erros,falhas}.ts` + testes | AC-1, AC-5, AC-6 | T1 | M | sonnet | testes por tabela de `internalCode`, timeout, parse e sentinelas |
| T3 | Design system: Button, StatusPill, CategoriaBadge, Panel, Field, Tabs, Select, Dialog (`<dialog>`), RadioCard, Skeleton, EmptyState, ErrorState, Toast `aria-live` | `src/ui/**` + testes | AC-28, AC-29 | T1 | M | sonnet | testes por papel/rótulo, foco do Dialog, Esc |
| T4 | Domínio do painel, portas `PainelRepositorio` e `AutenticacaoGestor`, repositório demo isolado, seleção por `PAINEL_MODO`, `DemoBanner`, regra ESLint | `src/server/painel/**`, `src/server/demo/**`, `eslint.config.mjs` | AC-2 | T2 | M | sonnet | testes da seleção; lint barra import do demo |
| T5 | Sessão BFF: selar/abrir (AES-256-GCM), cookie, DAL `getGestorAtual`, `proxy.ts`, actions `entrar`/`sair`, 401/403 | `src/server/session/**`, `src/proxy.ts`, `src/features/entrar/actions.ts` | AC-7 a AC-10 | T4 | L | sonnet | testes de adulteração, expiração, sem sessão sem chamada; security-reviewer (opus) |
| T6 | Tela Entrar | `src/app/(publico)/entrar/**`, `src/features/entrar/**` | AC-11, AC-12 | T3, T5 | M | sonnet | testes de validação, pendente e mensagens |
| T7 | Shell do painel: Sidebar, contadores, GestorBadge, Sair, loading/error/not-found | `src/app/(painel)/{layout,loading,error,not-found}.tsx`, `src/features/shell/**` | AC-8, AC-28 | T6 | M | sonnet | testes do shell com o gestor demo; token ausente nas props |
| T8 | Fila: tabela, abas, filtros, busca (action por código), paginação, estados | `src/app/(painel)/demandas/page.tsx`, `src/features/fila/**`, `src/lib/format/**` | AC-13 a AC-16 | T7 | M | sonnet | testes de ordem, dias em aberto (relógio injetado), busca e estados |
| T9 | Proxy de fotos (GET): sessão, allow-list de tipo, `no-store`, `nosniff`, `inline`, sem `next/image` | `src/app/api/fotos/[id]/route.ts`, `src/server/painel/fotos.ts` | AC-8, AC-18 | T5 | L | sonnet | testes de 401, 404 e tipo não permitido; security-reviewer (opus) |
| T10 | Detalhe da demanda (leitura): cabeçalho, indicadores, ocorrências paginadas, fotos, lateral | `src/app/(painel)/demandas/[id]/**`, `src/features/demanda/**` | AC-17 a AC-20 | T8, T9 | M | sonnet | testes de estados, encerrada, not-found |
| T11 | Alterar situação (diálogo + action + validação + revalidação) | `src/features/demanda/situacao/**` | AC-21 | T10 | M | sonnet | testes de transições, protocolo, 409 e envio duplo |
| T12 | Unir demandas | `src/features/demanda/unir/**` | AC-22 | T10 | M | sonnet | testes de lista, busca, prévia e vazio |
| T13 | Separar e corrigir categoria | `src/features/demanda/ocorrencia/**` | AC-23, AC-24 | T10 | M | sonnet | testes de confirmação, desabilitados e sucesso |
| T14 | Revisão de agrupamento | `src/app/(painel)/revisao/**`, `src/features/revisao/**` | AC-25 a AC-27 | T10 | M | sonnet | testes com 0, 1 e N candidatas, avanço e 409 |
| T15 | Adaptadores HTTP de `AutenticacaoGestor` e `PainelRepositorio` (um subtask por entrega B1 a B11) | `src/server/painel/http/**` + testes com `fetch` falso | AC-5, AC-7 a AC-27 (modo real) | backend B*, contrato | L | sonnet | testes afirmam método, path, headers, corpo e mapeamento; security-reviewer (opus) em B1/B4 |
| T16 | E2E Playwright do fluxo demo (opcional) | `e2e/**`, `playwright.config.ts` | AC-11, AC-14, AC-21, AC-27 | D3, T14 | M | sonnet | fluxo entrar → fila → situação → revisão passa |
| T17 | Docs do painel: README (rodar, envs), `docs/PROJECT_CONTEXT.md`, ADR-W1 a W4 | `repara-web/README.md`, `repara-web/docs/**` | — | T5 | S | haiku | docs batem com o código |

Ordem: P0 → T0 → (D1) T1 → T2 → T3 ∥ T4 → T5 → T6 → T7 → T8 → T9 → T10 → T11 ∥ T12 ∥ T13 ∥ T14 → T17; T15 por entrega do backend. Sem D1, T2 em diante não têm testes e ficam BLOCKED (regra 9 do `AGENTS.md`).

## Test plan
- Unidade (Vitest, D1): config (AC-1, AC-2), cliente e erros com `fetch` injetado, sem MSW (AC-5, AC-6), selo do cookie e DAL (AC-7, AC-8), formatação (dias, datas `America/Sao_Paulo`, código `RPR-`, distância), parsers.
- Componente (RTL + jsdom): cada tela com o repositório demo ou falsos, consultando por papel e rótulo: estados, diálogos, teclado, desabilitados, mensagens (AC-11 a AC-29). As Server Actions são testadas como funções, com sessão e repositório falsos. Os Server Components assíncronos ficam para o E2E.
- Rota de fotos: o handler é testado com `Request` e sessão falsos (AC-18, T9).
- E2E (D3, opcional): fluxo demo em `next build && next start` com `PAINEL_MODO=demo` e `NODE_ENV` diferente de produção. Isso também prova o redirecionamento do `proxy.ts`.
- Manual (NOT RUN até o backend): o painel contra o backend local com B1 a B11, os cookies no Chromium e no Firefox (`__Host-` + `Secure` em `http://localhost`) e o acesso negado com token `ANONIMO`.
- Mock: as fixtures (`src/server/demo/fixtures.ts`) usam nomes e textos visivelmente fictícios e nunca dados reais. O banner do AC-2 é obrigatório.

## Security and privacy
- **Sessão:** cookie `__Host-`, `HttpOnly`, `Secure`, `SameSite=Lax`, selado; novo cookie a cada login (contra fixação de sessão); logout por POST revoga no backend. O segredo `PAINEL_SESSION_SECRET` fica só no servidor e é rotacionável (uma chave antiga invalida as sessões, o que é aceitável).
- **CSRF:** mutações só por Server Action (POST + checagem de Origin/Host do Next) e `SameSite=Lax`; Route Handlers só GET e sem efeito colateral. O backend não é exposto ao navegador (o CSRF do Spring continua desligado, `J:config/SecurityConfig`, porque o cliente é server-side com bearer).
- **RBAC:** o backend é a autoridade (B1): rotas `/gestor/*` exigem a autoridade do gestor e recusam `ANONIMO`/`USUARIO`, e o inverso também. O BFF confere a sessão em cada página, action e handler (não só no `proxy.ts`). A semântica de `Papel.USUARIO` na tabela `gestor` é UNKNOWN (Q1); no MVP toda ação exige `SERVIDOR_PUBLICO` (A2).
- **Logs:** só a rota, o status, o `internalCode` e a duração. Nunca token, cookie, e-mail, senha, descrição, coordenada, código de rastreio, id de imagem com query ou termo de busca.
- **Fotos de cidadãos:** só passam pelo proxy autenticado, com `Cache-Control: private, no-store`, `Content-Type` da allow-list (`image/jpeg|png`), `nosniff` e `Content-Disposition: inline`. Sem `next/image`, cujo otimizador faria cache em disco no servidor, e sem URL pública ou pré-assinada.
- **PII e LGPD:** a descrição é texto livre e pode ter dados pessoais, por isso é renderizada como texto, sem HTML. A identidade do autor não é exibida (A3). O código de rastreio é uma capacidade de leitura e não entra em URLs (AC-15). O `Referrer-Policy: no-referrer` protege `q`.

## Risks and mitigations
- **Painel inútil sem o backend:** todo dado real depende de B1 a B11. A ordem do backend recomendada é B1 → B2 → B3 → B4 → B5 → B11 → B7 → B8 → B6, com B9, B10, B12, B13 e B14 por decisão de produto. Antes de T15 o painel é só demo.
- **Mock passar por real:** demo recusado em produção, banner fixo e regra de import (AC-2).
- **Corrida de refresh no BFF:** exigir token não rotativo ou janela de reuso (ADR-W2, B1).
- **Mutações concorrentes entre gestores:** versão otimista e 409 (B5, B6, B11).
- **Contrato proposto divergir do real:** os tipos de domínio ficam atrás das portas (ADR-W3); T15 ajusta os adaptadores, não as telas.
- **Next 16 com `cacheComponents`:** as APIs mudaram (`proxy.ts`, `searchParams` async, revalidação); o implementer lê o ND antes de cada tarefa.
- **Migrations no backend** (B1 sessão, B6, B9, B12) e geocodificação (custo e LGPD): exigem aprovação humana.

## Assumptions
- **A1** (auto): o painel é um repo separado; os ADRs e o contrato do painel vão para `repara-web/docs/` depois de P0. Este repo guarda só a spec.
- **A2**: no MVP, um papel só (`SERVIDOR_PUBLICO`) pode tudo; não há tela de gestão de usuários.
- **A3**: a ocorrência mostra "Relato anônimo" ou "Relato com conta", sem o `@usuario` do design, até Q6.
- **A4**: o fuso de exibição é `America/Sao_Paulo` (o design cita Porto Alegre). O nome do órgão vem de `PAINEL_NOME_ORGAO` (opcional, padrão "Painel da prefeitura").
- **A5**: "Esqueci minha senha" só orienta a falar com o administrador (não há fluxo de redefinição).
- **A6**: o destaque de "em aberto" começa em 30 dias (o design marca 34 e 41, não 18). É uma constante.
- **A7**: nas encerradas, a ordem é `encerradoEm` decrescente.
- **A8**, **A9**: a fila tem 50 itens por página e as ocorrências 10, com "Mostrar mais".
- **A10**: o mini-mapa sai do MVP (falta posição real e não há biblioteca de mapa aprovada).
- **A11**: uma demanda encerrada não aceita ações (reabertura é UNKNOWN, Q2).
- **A12**: "Separar" fica desabilitado com uma ocorrência só.
- **A13**: a fila de revisão começa pelas mais antigas.
- **A14**: o item "Mapa" do menu fica oculto (não há quadro).
- **A15**: o rodapé de "Alterar situação" não mostra número de pessoas (B13).
- **A16**: os testes usam `fetch` injetado, sem MSW. Sem D1, o trabalho para em T1 (BLOCKED, exige humano).

## Open questions
| # | Question | Blocking? | Owner | Answer |
|---|---|---|---|---|
| Q1 | `Papel` tem `USUARIO` e `SERVIDOR_PUBLICO` na tabela `gestor`: o que cada um pode fazer? | Sim (B1) | produto/backend | |
| Q2 | Transições permitidas: de Aberta direto para Resolvida ou Rejeitada? Reabrir uma encerrada? Editar o protocolo depois? Formato do protocolo? | Sim (B5) | produto | |
| Q3 | Unir: qual demanda sobrevive, o que acontece com protocolo e status divergentes, e o que o cidadão vê ao consultar a demanda absorvida? | Sim (B6) | produto/backend | |
| Q4 | Revisão com 0 candidatas (falha do varredor) e com N candidatas: onde gravar a decisão se não há `matching_ocorrencia`? | Sim (B11) | backend | |
| Q5 | Endereço e bairro: geocodificação reversa (qual provedor, custo, LGPD) ou cortar? | Sim (B9) | produto | |
| Q6 | O gestor pode ver nome ou usuário do cidadão com conta? | Não (A3) | produto/jurídico | |
| Q7 | O que é "relato independente"? | Não (usa `COUNT(*)`) | produto | |
| Q8 | "N pessoas acompanham": qual a definição? | Não (A15) | produto | |
| Q9 | Como os gestores são cadastrados e como se redefine a senha? Há tempo ocioso ou absoluto de sessão obrigatório? | Sim (B1) | produto/infra | |
| Q10 | O gestor vê o código de rastreio inteiro (design) ou mascarado? | Não | produto | |
| Q11 | O painel é de uma prefeitura só ou multi-órgão? | Não | produto | |
| Q12 | Hospedagem do painel, domínio e TLS; o backend fica acessível só pela rede interna? | Não | infra | |

## Progress
Status em 2026-11-23 (notas de andamento; os requisitos acima não mudaram). Detalhes: `repara-web/docs/PROJECT_CONTEXT.md` e `repara-web/docs/RELATORIO_DECISOES.md`.
- P0 e D1: aprovados e feitos.
- T0 a T14: feitos (contra o repositório demo). T14 teve as correções da revisão aplicadas.
- T17: feito (`repara-web/README.md`, `docs/PROJECT_CONTEXT.md`, ADR-001 a ADR-009 em `docs/DECISIONS.md`, `docs/API_CONTRACT.md` com todas as rotas do painel como PROPOSTA).
- T15: pendente, bloqueado pelo backend (B1 a B14 sem rotas nem contrato publicado).
- T16: não iniciado; exige a aprovação da dependência D3 (`@playwright/test`).
- D2 (`zod`): não aprovado e não instalado (validação própria, ADR-004).
