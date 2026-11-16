import 'package:repara/features/demands/domain/entities/coordenada.dart';

/// Região do mapa apresentada no seletor de localização.
final class MapRegion {
  const MapRegion({
    required this.nome,
    required this.centro,
    required this.raioMetros,
  });

  final String nome;
  final Coordenada centro;
  final double raioMetros;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MapRegion &&
          runtimeType == other.runtimeType &&
          nome == other.nome &&
          centro == other.centro &&
          raioMetros == other.raioMetros;

  @override
  int get hashCode => Object.hash(nome, centro, raioMetros);

  @override
  String toString() =>
      'MapRegion(nome: $nome, centro: $centro, raioMetros: $raioMetros)';
}
