import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Referência de tela dos testes de UI: 390 x 844 (celular comum).
const kPhoneScreen = Size(390, 844);

/// Tela pequena usada para checar layouts apertados: 360 x 640.
const kSmallPhoneScreen = Size(360, 640);

/// Define a tela de teste como [size] (pixel ratio 1.0, então px lógicos =
/// físicos) e, opcionalmente, a escala de texto do sistema.
///
/// Restaura os valores originais ao fim do teste.
void useTestScreen(
  WidgetTester tester, {
  Size size = kPhoneScreen,
  double textScale = 1.0,
}) {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1.0;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(() {
    tester.view.reset();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });
}
