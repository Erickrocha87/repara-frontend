import 'dart:math' show cos, pi;

import 'package:repara/features/demands/domain/entities/coordenada.dart';

/// Ponto em coordenadas de área do mapa (pixels lógicos, origem no canto
/// superior esquerdo, `y` cresce para baixo).
typedef MapPoint = ({double x, double y});

/// Metros por grau de latitude (aproximação esférica).
const double _metersPerDegreeLat = 111320;

/// Fração da menor dimensão da área que representa o diâmetro da região, com
/// folga de ~25% de padding (diâmetro = 2 raios; a área cobre 2,5 raios).
const double _radiiAcrossShortestSide = 2.5;

/// Projeta [point] numa área de [width] x [height] centrada em [center].
///
/// - [center] cai no centro da área.
/// - Norte fica acima (`y` menor) e leste à direita (`x` maior).
/// - A escala é proporcional ao [radiusMeters]: a menor dimensão da área cobre
///   `2,5 * radiusMeters`, então um ponto a [radiusMeters] do centro fica a
///   `shortestSide / 2,5` dele, qualquer que seja a região.
///
/// Função pura, sem dependência de Flutter.
MapPoint projectToMapArea({
  required Coordenada center,
  required Coordenada point,
  required double radiusMeters,
  required double width,
  required double height,
}) {
  final metersPerDegreeLng =
      _metersPerDegreeLat * cos(center.latitude * pi / 180);

  final dx = (point.longitude - center.longitude) * metersPerDegreeLng;
  final dy = (point.latitude - center.latitude) * _metersPerDegreeLat;

  final shortestSide = width < height ? width : height;
  final scale = shortestSide / (radiusMeters * _radiiAcrossShortestSide);

  return (
    x: width / 2 + dx * scale,
    y: height / 2 - dy * scale, // inverte Y: a tela cresce para baixo
  );
}
