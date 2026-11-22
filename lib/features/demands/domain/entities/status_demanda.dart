/// Lifecycle status of a demand (spec §7.1).
///
/// The values derive from `docs/API_CONTRACT.md` §6 (`ABERTA`,
/// `EM_ANDAMENTO`, `RESOLVIDA`, `REJEITADA`). "Em andamento" is the UI label
/// for [StatusDemanda.emAndamento] (spec Q5); the presentation mapping lives in
/// `StatusChip`.
enum StatusDemanda { aberta, emAndamento, resolvida, rejeitada }
