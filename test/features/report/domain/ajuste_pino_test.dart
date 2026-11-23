import 'dart:math' show sqrt;

import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/report/domain/ajuste_pino.dart';

void main() {
  test('dentro do limite o deslocamento não muda', () {
    final d = limitarDeslocamento(30, -40);
    expect(d.leste, 30);
    expect(d.norte, -40);
  });

  test('o limite é 90 m (margem sobre os 100 m do servidor)', () {
    expect(limiteAjustePinoMetros, 90);
  });

  test('exatamente no limite não é cortado', () {
    final d = limitarDeslocamento(limiteAjustePinoMetros, 0);
    expect(d.leste, limiteAjustePinoMetros);
  });

  test('além do limite o clamp é radial e mantém a direção', () {
    final d = limitarDeslocamento(300, 400);
    // 3-4-5: direção (0,6; 0,8) a 90 m.
    expect(d.leste, closeTo(54, 1e-9));
    expect(d.norte, closeTo(72, 1e-9));
    expect(
      sqrt(d.leste * d.leste + d.norte * d.norte),
      closeTo(limiteAjustePinoMetros, 1e-9),
    );
  });

  test('canto do quadrado (90, 90) fica no círculo, não no quadrado', () {
    final d = limitarDeslocamento(90, 90);
    expect(sqrt(d.leste * d.leste + d.norte * d.norte), lessThan(90.0001));
    expect(d.leste, lessThan(90));
  });
}
