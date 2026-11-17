/// Representação local de um ponto geográfico (latitude/longitude).
///
/// Corresponde conceitualmente ao tipo `geography(Point)` do backend,
/// mas não é um DTO de rede — não contém lógica de serialização JSON.
final class Coordenada {
  const Coordenada({required this.latitude, required this.longitude});

  final double latitude;
  final double longitude;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Coordenada &&
          runtimeType == other.runtimeType &&
          latitude == other.latitude &&
          longitude == other.longitude;

  @override
  int get hashCode => Object.hash(latitude, longitude);

  @override
  // Localização é dado pessoal: não vai para logs nem mensagens de erro.
  String toString() => 'Coordenada(<omitida>)';
}
