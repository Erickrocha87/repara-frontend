import 'package:flutter_test/flutter_test.dart';
import 'package:repara/core/formatting/distance.dart';

void main() {
  group('formatDistance', () {
    test('50 m → "50 m"', () => expect(formatDistance(50), '50 m'));
    test('180 m → "180 m"', () => expect(formatDistance(180), '180 m'));
    test('999 m → "999 m"', () => expect(formatDistance(999), '999 m'));
    test('1000 m → "1,0 km"', () => expect(formatDistance(1000), '1,0 km'));
    test('1500 m → "1,5 km"', () => expect(formatDistance(1500), '1,5 km'));
    test('2000 m → "2,0 km"', () => expect(formatDistance(2000), '2,0 km'));
  });
}
