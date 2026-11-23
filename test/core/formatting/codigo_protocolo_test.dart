import 'package:flutter_test/flutter_test.dart';
import 'package:repara/core/formatting/codigo_protocolo.dart';

void main() {
  group('normalizarCodigo', () {
    test('forma canônica passa sem mudar', () {
      expect(normalizarCodigo('7K2MQ9XT'), '7K2MQ9XT');
    });

    test('forma de exibição RPR-XXXX-XXXX vira canônica', () {
      expect(normalizarCodigo('RPR-7K2M-Q9XT'), '7K2MQ9XT');
    });

    test('trim, minúsculas e prefixo com espaço', () {
      expect(normalizarCodigo('  rpr-7k2m-q9xt \n'), '7K2MQ9XT');
      expect(normalizarCodigo('RPR 7K2M Q9XT'), '7K2MQ9XT');
      expect(normalizarCodigo('7k2m q9xt'), '7K2MQ9XT');
      expect(normalizarCodigo('7K2-MQ9-XT'), '7K2MQ9XT');
    });

    test('rejeita O, I, L e U (sem substituição de parecidos)', () {
      expect(normalizarCodigo('7K2MQ9XO'), isNull);
      expect(normalizarCodigo('7K2MQ9XI'), isNull);
      expect(normalizarCodigo('7K2MQ9XL'), isNull);
      expect(normalizarCodigo('7K2MQ9XU'), isNull);
    });

    test('rejeita tamanho errado, vazio e entrada longa', () {
      expect(normalizarCodigo(''), isNull);
      expect(normalizarCodigo('   '), isNull);
      expect(normalizarCodigo('7K2MQ9X'), isNull);
      expect(normalizarCodigo('7K2MQ9XTT'), isNull);
      expect(normalizarCodigo('A' * 33), isNull);
      expect(normalizarCodigo('RPR-${'0' * 40}'), isNull);
    });

    test('limite de 32 caracteres vale depois de aparar as pontas', () {
      expect(normalizarCodigo('${' ' * 30}7K2MQ9XT${' ' * 30}'), '7K2MQ9XT');
      expect(normalizarCodigo('  ${'A' * 33}  '), isNull);
      expect(normalizarCodigo('RPR-${'0' * 29}'), isNull);
    });

    test('rejeita caracteres estranhos', () {
      expect(normalizarCodigo('7K2MQ9X/'), isNull);
      expect(normalizarCodigo('7K2M\tQ9XT'), isNull);
      expect(normalizarCodigo('7K2MQ9XÁ'), isNull);
      expect(normalizarCodigo('REP-DEMO-000001'), isNull);
    });
  });

  group('formatarCodigo', () {
    test('canônica vira RPR-XXXX-XXXX', () {
      expect(formatarCodigo('7K2MQ9XT'), 'RPR-7K2M-Q9XT');
    });

    test('é idempotente e aceita a forma de exibição', () {
      expect(formatarCodigo('RPR-7K2M-Q9XT'), 'RPR-7K2M-Q9XT');
    });

    test('entrada inválida volta sem alteração', () {
      expect(formatarCodigo('abc'), 'abc');
    });
  });

  group('mascararCodigo', () {
    test('mantém só o prefixo genérico e os 2 últimos caracteres', () {
      expect(mascararCodigo('7K2MQ9XT'), 'RPR-…XT');
      expect(mascararCodigo('RPR-7K2M-Q9XT'), 'RPR-…XT');
    });

    test('não vaza o miolo do código', () {
      final mascarado = mascararCodigo('7K2MQ9XT');
      expect(mascarado, isNot(contains('7K2')));
      expect(mascarado, isNot(contains('Q9')));
    });

    test('código curto demais vira só reticências', () {
      expect(mascararCodigo('AB'), '…');
      expect(mascararCodigo('ABCD'), '…');
      expect(mascararCodigo(''), '…');
    });
  });
}
