import 'package:repara/features/demands/domain/entities/coordenada.dart';

/// Raio (m) das demandas próximas ao redor da origem do mapa.
///
/// Variação da spec: a constante vive neste arquivo (domínio do mapa) e
/// `regiaoDemonstracao` foi para `demands/data/mock/demo_layout.dart`, para o
/// domínio não importar a camada de dados.
const double kRaioDemandasMetros = 2000;

/// Região do mapa (hoje só a região de demonstração, `regiaoDemonstracao`).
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
