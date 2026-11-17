import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';

void main() {
  final now = DateTime(2025, 1, 15, 10, 30);

  group('ResultadoEnvio', () {
    final r1 = ResultadoEnvio(
      codigoRastreio: 'REP-DEMO-000001',
      registradoEm: now,
      demandaId: 'demo-dem-000001',
      relatosTotais: 1,
      somadoAExistente: false,
    );
    final r1b = ResultadoEnvio(
      codigoRastreio: 'REP-DEMO-000001',
      registradoEm: now,
      demandaId: 'demo-dem-000001',
      relatosTotais: 1,
      somadoAExistente: false,
    );
    final r2 = ResultadoEnvio(
      codigoRastreio: 'REP-DEMO-000002',
      registradoEm: now,
      demandaId: 'demo-dem-000001',
      relatosTotais: 1,
      somadoAExistente: false,
    );

    test('equality — mesmos valores são iguais', () {
      expect(r1, equals(r1b));
    });

    test('equality — códigos diferentes não são iguais', () {
      expect(r1, isNot(equals(r2)));
    });

    test('equality — demandaId, relatos e somadoAExistente contam', () {
      expect(
        r1,
        isNot(
          equals(
            ResultadoEnvio(
              codigoRastreio: 'REP-DEMO-000001',
              registradoEm: now,
              demandaId: 'd-001',
              relatosTotais: 5,
              somadoAExistente: true,
            ),
          ),
        ),
      );
    });

    test('hashCode — igual para instâncias iguais', () {
      expect(r1.hashCode, equals(r1b.hashCode));
    });

    test(
      'toString — mascara o código de rastreio (credencial de consulta)',
      () {
        expect(r1.toString(), contains('REP-…01'));
        expect(r1.toString(), isNot(contains('REP-DEMO-000001')));
      },
    );
  });
}
