import 'package:flutter_test/flutter_test.dart';
import 'package:repara/core/formatting/codigo_protocolo.dart';

void main() {
  group('mascararCodigo', () {
    test('mantém só o prefixo genérico e os 2 últimos caracteres', () {
      expect(mascararCodigo('REP-DEMO-000123'), 'REP-…23');
    });

    test('não vaza o miolo do código', () {
      final mascarado = mascararCodigo('REP-DEMO-000123');
      expect(mascarado, isNot(contains('DEMO')));
      expect(mascarado, isNot(contains('0001')));
    });

    test('código curto demais vira só reticências', () {
      expect(mascararCodigo('AB'), '…');
      expect(mascararCodigo('ABCD'), '…');
      expect(mascararCodigo(''), '…');
    });
  });
}
