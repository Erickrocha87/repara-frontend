import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';

void main() {
  final now = DateTime(2025, 1, 15, 10, 30);

  group('ResultadoEnvio', () {
    final r1 = ResultadoEnvio(
      codigoRastreio: 'REP-DEMO-000001',
      registradoEm: now,
    );
    final r1b = ResultadoEnvio(
      codigoRastreio: 'REP-DEMO-000001',
      registradoEm: now,
    );
    final r2 = ResultadoEnvio(
      codigoRastreio: 'REP-DEMO-000002',
      registradoEm: now,
    );

    test('equality — mesmos valores são iguais', () {
      expect(r1, equals(r1b));
    });

    test('equality — códigos diferentes não são iguais', () {
      expect(r1, isNot(equals(r2)));
    });

    test('hashCode — igual para instâncias iguais', () {
      expect(r1.hashCode, equals(r1b.hashCode));
    });

    test('toString — contém código de rastreio', () {
      expect(r1.toString(), contains('REP-DEMO-000001'));
    });
  });
}
