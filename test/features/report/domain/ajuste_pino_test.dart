import 'dart:math' show sqrt;

import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/report/domain/ajuste_pino.dart';

void main() {
  test('dentro do limite o deslocamento não muda', () {
    final d = limitarDeslocamento(30, -40);
    expect(d.leste, 30);
    expect(d.norte, -40);
  });

  test('exatamente no limite não é cortado', () {
    final d = limitarDeslocamento(100, 0);
    expect(d.leste, 100);
  });

  test('além do limite o clamp é radial e mantém a direção', () {
    final d = limitarDeslocamento(300, 400);
    expect(d.leste, closeTo(60, 1e-9));
    expect(d.norte, closeTo(80, 1e-9));
    expect(
      sqrt(d.leste * d.leste + d.norte * d.norte),
      closeTo(limiteAjustePinoMetros, 1e-9),
    );
  });

  test('canto do quadrado (100, 100) fica no círculo, não no quadrado', () {
    final d = limitarDeslocamento(100, 100);
    expect(sqrt(d.leste * d.leste + d.norte * d.norte), lessThan(100.0001));
    expect(d.leste, lessThan(100));
  });
}
