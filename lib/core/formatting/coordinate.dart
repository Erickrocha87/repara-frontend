// Formatação de coordenadas geográficas em pt-BR.

/// Formata [latitude] e [longitude] (graus decimais) para exibição.
///
/// Cinco casas decimais (cerca de 1 m), vírgula decimal e hemisfério em vez de
/// sinal: N/S para a latitude e L/O para a longitude. Ex.:
/// `'30,03460° S, 51,23000° O'`.
String formatCoordinates(double latitude, double longitude) {
  return '${_formatDegrees(latitude, positive: 'N', negative: 'S')}, '
      '${_formatDegrees(longitude, positive: 'L', negative: 'O')}';
}

String _formatDegrees(
  double value, {
  required String positive,
  required String negative,
}) {
  final hemisphere = value < 0 ? negative : positive;
  final degrees = value.abs().toStringAsFixed(5).replaceAll('.', ',');
  return '$degrees° $hemisphere';
}
