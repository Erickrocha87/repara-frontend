import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/map/domain/map_projection.dart';

const _center = Coordenada(latitude: -30.0277, longitude: -51.2287);
const _width = 320.0;
const _height = 400.0;
const _radius = 125.0;

MapPoint _project(Coordenada p) => projectToMapArea(
  center: _center,
  point: p,
  radiusMeters: _radius,
  width: _width,
  height: _height,
);

Coordenada _unproject(MapPoint p) => unprojectFromMapArea(
  center: _center,
  point: p,
  radiusMeters: _radius,
  width: _width,
  height: _height,
);

void main() {
  group('unprojectFromMapArea', () {
    test('o centro da área volta ao centro da região', () {
      final c = _unproject((x: _width / 2, y: _height / 2));
      expect(c.latitude, closeTo(_center.latitude, 1e-12));
      expect(c.longitude, closeTo(_center.longitude, 1e-12));
    });

    test('ida e volta devolve a mesma coordenada', () {
      const p = Coordenada(latitude: -30.0272, longitude: -51.2281);
      final back = _unproject(_project(p));
      expect(back.latitude, closeTo(p.latitude, 1e-9));
      expect(back.longitude, closeTo(p.longitude, 1e-9));
    });

    test('pixel acima do centro é ao norte; à direita é a leste', () {
      final up = _unproject((x: _width / 2, y: _height / 2 - 20));
      expect(up.latitude, greaterThan(_center.latitude));
      expect(up.longitude, closeTo(_center.longitude, 1e-12));

      final right = _unproject((x: _width / 2 + 20, y: _height / 2));
      expect(right.longitude, greaterThan(_center.longitude));
      expect(right.latitude, closeTo(_center.latitude, 1e-12));
    });

    test('a escala é a da projeção: 20 px equivalem aos metros esperados', () {
      // menor lado 320 cobre 2,5 * 125 m: 1 px = 0,9765625 m.
      final c = _unproject((x: _width / 2 + 100, y: _height / 2));
      final o = offsetMeters(origin: _center, target: c);
      expect(o.east, closeTo(100 * _radius * 2.5 / _width, 1e-6));
      expect(o.north, closeTo(0, 1e-6));
    });
  });

  group('offsetMeters / coordinateAtOffset / distanceMeters', () {
    test('coordinateAtOffset é o inverso de offsetMeters', () {
      final c = coordinateAtOffset(
        origin: _center,
        eastMeters: 37.5,
        northMeters: -12.25,
      );
      final o = offsetMeters(origin: _center, target: c);
      expect(o.east, closeTo(37.5, 1e-6));
      expect(o.north, closeTo(-12.25, 1e-6));
    });

    test('norte positivo aumenta a latitude; leste, a longitude', () {
      final n = coordinateAtOffset(
        origin: _center,
        eastMeters: 0,
        northMeters: 50,
      );
      expect(n.latitude, greaterThan(_center.latitude));
      final e = coordinateAtOffset(
        origin: _center,
        eastMeters: 50,
        northMeters: 0,
      );
      expect(e.longitude, greaterThan(_center.longitude));
    });

    test('distanceMeters: 3-4-5 e distância zero', () {
      final c = coordinateAtOffset(
        origin: _center,
        eastMeters: 30,
        northMeters: 40,
      );
      expect(distanceMeters(_center, c), closeTo(50, 1e-6));
      expect(distanceMeters(_center, _center), 0);
    });

    test('10 m ao norte vale ~10 m (111,32 km por grau de latitude)', () {
      final c = coordinateAtOffset(
        origin: _center,
        eastMeters: 0,
        northMeters: 10,
      );
      expect((c.latitude - _center.latitude) * 111320, closeTo(10, 1e-6));
    });
  });
}
