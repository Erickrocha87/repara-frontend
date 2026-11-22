// Utilitários de formatação de plural em pt-BR.

/// Formata uma contagem de relatos com plural correto.
///
/// - `pluralRelatos(0)` → `'0 relatos'`
/// - `pluralRelatos(1)` → `'1 relato'`
/// - `pluralRelatos(5)` → `'5 relatos'`
String pluralRelatos(int n) => n == 1 ? '1 relato' : '$n relatos';

/// Formata uma contagem de demandas com plural correto.
///
/// - `pluralDemandas(0)` → `'0 demandas'`
/// - `pluralDemandas(1)` → `'1 demanda'`
/// - `pluralDemandas(5)` → `'5 demandas'`
String pluralDemandas(int n) => n == 1 ? '1 demanda' : '$n demandas';

/// Formata uma contagem de dias com plural correto.
///
/// - `pluralDias(0)` → `'0 dias'`
/// - `pluralDias(1)` → `'1 dia'`
/// - `pluralDias(12)` → `'12 dias'`
String pluralDias(int n) => n == 1 ? '1 dia' : '$n dias';
