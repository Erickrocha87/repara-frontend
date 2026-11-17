import 'package:flutter_test/flutter_test.dart';

import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/map/domain/map_projection.dart';

const _center = Coordenada(latitude: -30.0277, longitude: -51.2287);

/// ~0,01 grau de latitude (~1113 m) acima/abaixo do centro.
const _north = Coordenada(latitude: -30.0177, longitude: -51.2287);
const _south = Coordenada(latitude: -30.0377, longitude: -51.2287);
const _east = Coordenada(latitude: -30.0277, longitude: -51.2187);
const _west = Coordenada(latitude: -30.0277, longitude: -51.2387);

MapPoint _project(
  Coordenada point, {
  double radiusMeters = 2000,
  double width = 390,
  double height = 844,
}) => projectToMapArea(
  center: _center,
  point: point,
  radiusMeters: radiusMeters,
  width: width,
  height: height,
);

void main() {
  group('projectToMapArea', () {
    test('o centro da região cai no centro da área', () {
      final p = _project(_center);
      expect(p.x, closeTo(195, 1e-9));
      expect(p.y, closeTo(422, 1e-9));
    });

    test('norte fica acima e sul abaixo do centro', () {
      expect(_project(_north).y, lessThan(422));
      expect(_project(_south).y, greaterThan(422));
      // Mesma longitude: sem deslocamento horizontal.
      expect(_project(_north).x, closeTo(195, 1e-9));
    });

    test('leste fica à direita e oeste à esquerda do centro', () {
      expect(_project(_east).x, greaterThan(195));
      expect(_project(_west).x, lessThan(195));
      // Mesma latitude: sem deslocamento vertical.
      expect(_project(_east).y, closeTo(422, 1e-9));
    });

    test('é simétrico em torno do centro', () {
      expect(_project(_north).y - 422, closeTo(-(_project(_south).y - 422), 1));
      expect(_project(_east).x - 195, closeTo(-(_project(_west).x - 195), 1));
    });

    test('a escala é proporcional ao raio: raio dobrado, deslocamento pela '
        'metade', () {
      final near = _project(_north, radiusMeters: 1000);
      final far = _project(_north, radiusMeters: 2000);
      expect(422 - near.y, closeTo(2 * (422 - far.y), 1e-6));
    });

    test('um ponto a um raio do centro fica a shortestSide / 2,5 dele', () {
      // 1 grau de latitude = 111320 m; o raio de 1113,2 m = 0,01 grau.
      final p = _project(_north, radiusMeters: 1113.2);
      expect(422 - p.y, closeTo(390 / 2.5, 1e-6));
    });

    test('usa a menor dimensão da área para a escala', () {
      final portrait = _project(_north, width: 390, height: 844);
      final landscape = _project(_north, width: 844, height: 390);
      expect(
        422 - portrait.y,
        closeTo(195 - landscape.y, 1e-6),
        reason: 'ambos usam shortestSide = 390',
      );
    });
  });
}
