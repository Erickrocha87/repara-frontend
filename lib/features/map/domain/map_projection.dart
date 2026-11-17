import 'dart:math' show cos, pi, sqrt;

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

/// Inverso de [projectToMapArea]: a coordenada que cai em ([x], [y]) numa área
/// de [width] x [height] centrada em [center], com o mesmo [radiusMeters].
///
/// Função pura; `unprojectFromMapArea(projectToMapArea(p))` devolve `p` a
/// menos de erro numérico.
Coordenada unprojectFromMapArea({
  required Coordenada center,
  required MapPoint point,
  required double radiusMeters,
  required double width,
  required double height,
}) {
  final shortestSide = width < height ? width : height;
  final scale = shortestSide / (radiusMeters * _radiiAcrossShortestSide);

  return coordinateAtOffset(
    origin: center,
    eastMeters: (point.x - width / 2) / scale,
    northMeters: -(point.y - height / 2) / scale,
  );
}

/// Deslocamento em metros (leste, norte) de [origin] até [target], na mesma
/// aproximação plana local de [projectToMapArea] (referenciada na latitude de
/// [origin]). Precisa para distâncias de até algumas centenas de metros.
({double east, double north}) offsetMeters({
  required Coordenada origin,
  required Coordenada target,
}) {
  final metersPerDegreeLng =
      _metersPerDegreeLat * cos(origin.latitude * pi / 180);
  return (
    east: (target.longitude - origin.longitude) * metersPerDegreeLng,
    north: (target.latitude - origin.latitude) * _metersPerDegreeLat,
  );
}

/// Coordenada a [eastMeters] a leste e [northMeters] ao norte de [origin]
/// (inverso de [offsetMeters]).
Coordenada coordinateAtOffset({
  required Coordenada origin,
  required double eastMeters,
  required double northMeters,
}) {
  final metersPerDegreeLng =
      _metersPerDegreeLat * cos(origin.latitude * pi / 180);
  return Coordenada(
    latitude: origin.latitude + northMeters / _metersPerDegreeLat,
    longitude: origin.longitude + eastMeters / metersPerDegreeLng,
  );
}

/// Distância em metros entre [a] e [b] (mesma aproximação de [offsetMeters]).
double distanceMeters(Coordenada a, Coordenada b) {
  final o = offsetMeters(origin: a, target: b);
  return sqrt(o.east * o.east + o.north * o.north);
}
