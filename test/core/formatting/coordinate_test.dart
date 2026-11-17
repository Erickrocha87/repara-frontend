import 'package:flutter_test/flutter_test.dart';

import 'package:repara/core/formatting/coordinate.dart';

void main() {
  group('formatCoordinates', () {
    test('usa vírgula decimal, 5 casas e hemisfério S/O no Brasil', () {
      expect(formatCoordinates(-30.0346, -51.23), '30,03460° S, 51,23000° O');
    });

    test('usa N para latitude positiva e L para longitude positiva', () {
      expect(formatCoordinates(10.5, 20.25), '10,50000° N, 20,25000° L');
    });

    test('arredonda para 5 casas', () {
      expect(
        formatCoordinates(-30.034649, -51.230004),
        '30,03465° S, 51,23000° O',
      );
    });

    test('zero conta como N/L', () {
      expect(formatCoordinates(0, 0), '0,00000° N, 0,00000° L');
    });
  });
}
