// Utilitário de formatação de distância em pt-BR.

/// Formata uma distância em metros para exibição amigável.
///
/// - Abaixo de 1000 m: exibe em metros arredondados. Ex: `'180 m'`.
/// - A partir de 1000 m: exibe em quilômetros com 1 decimal,
///   separador decimal vírgula. Ex: `'1,5 km'`.
String formatDistance(double metros) {
  if (metros < 1000) return '${metros.round()} m';
  final km = metros / 1000;
  return '${km.toStringAsFixed(1).replaceAll('.', ',')} km';
}
