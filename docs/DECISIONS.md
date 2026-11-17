# Architecture decisions

Short records of durable decisions, newest first. One entry per decision.
Task history does not belong here.

## ADR-001: Providers do app só têm implementação mock por enquanto
- Date: 2026-11-16
- Status: accepted
- Context: o protótipo (spec `2026-11-16-prototipo-fluxo-completo`) não tem backend, HTTP nem persistência. Os providers de `lib/features/demands/application/demands_providers.dart` (`reparaRepositoryProvider` e os que dependem dele, como `nearbyDemandsControllerProvider`) precisam de uma implementação concreta para o app rodar.
- Decision: `reparaRepositoryProvider` devolve sempre `MockReparaRepository`, com o cenário vindo de `AppConfig.mockScenario` (`--dart-define`). Não existe implementação HTTP, e os providers não escolhem entre mock e real. Testes sobrescrevem o provider com `overrideWithValue`.
- Consequences: o app nunca fala com rede; os dados exibidos são fixtures. Quando houver backend (fora do escopo do protótipo), a troca acontece nesse provider, atrás da interface `ReparaRepository`, sem mudar controllers nem telas. Até lá, nada na UI deve sugerir dados reais.

<!--
## ADR-000: <title>
- Date: YYYY-MM-DD
- Status: proposed | accepted | superseded by ADR-xxx
- Context: why a decision was needed
- Decision: what was chosen
- Consequences: trade-offs and follow-ups
-->
