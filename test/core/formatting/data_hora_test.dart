import 'package:flutter_test/flutter_test.dart';
import 'package:repara/core/formatting/data_hora.dart';

void main() {
  group('formatarDiaMes', () {
    test('abrevia os 12 meses em pt-BR, minúsculos', () {
      const esperados = [
        'jan',
        'fev',
        'mar',
        'abr',
        'mai',
        'jun',
        'jul',
        'ago',
        'set',
        'out',
        'nov',
        'dez',
      ];
      for (var mes = 1; mes <= 12; mes++) {
        expect(
          formatarDiaMes(DateTime(2026, mes, 15)),
          '15 ${esperados[mes - 1]}',
        );
      }
    });

    test('completa o dia com zero à esquerda', () {
      expect(formatarDiaMes(DateTime(2026, 11, 6)), '06 nov');
      expect(formatarDiaMes(DateTime(2026, 3, 1)), '01 mar');
    });

    test('mantém dois dígitos a partir de 10 e no último dia do ano', () {
      expect(formatarDiaMes(DateTime(2026, 11, 14)), '14 nov');
      expect(formatarDiaMes(DateTime(2026, 12, 31)), '31 dez');
    });

    test('usa a hora local do aparelho para instantes em UTC', () {
      final utc = DateTime.utc(2026, 11, 14, 12);
      final local = utc.toLocal();
      expect(
        formatarDiaMes(utc),
        formatarDiaMes(DateTime(local.year, local.month, local.day)),
      );
    });
  });

  group('diasDesde', () {
    test('mesmo dia: 0', () {
      expect(
        diasDesde(DateTime(2026, 11, 18, 8), DateTime(2026, 11, 18, 22)),
        0,
      );
    });

    test('conta viradas de dia, não períodos de 24 h', () {
      expect(
        diasDesde(DateTime(2026, 11, 17, 23, 58), DateTime(2026, 11, 18, 0, 2)),
        1,
      );
    });

    test('vários dias, inclusive entre meses', () {
      expect(diasDesde(DateTime(2026, 11, 6), DateTime(2026, 11, 18)), 12);
      expect(diasDesde(DateTime(2026, 10, 30), DateTime(2026, 11, 2)), 3);
    });

    test('início no futuro nunca dá valor negativo', () {
      expect(diasDesde(DateTime(2026, 11, 20), DateTime(2026, 11, 18)), 0);
    });
  });
}
