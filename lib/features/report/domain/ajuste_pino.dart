import 'dart:math' show sqrt;

/// Deslocamento máximo do pino em relação à leitura original do GPS (AC-14).
const double limiteAjustePinoMetros = 100;

/// Passo dos botões alternativos ao arrasto (N/S/L/O).
const double passoAjustePinoMetros = 10;

/// Deslocamento em metros (leste, norte).
typedef DeslocamentoMetros = ({double leste, double norte});

/// Limita [leste]/[norte] a um círculo de [limiteAjustePinoMetros] (clamp
/// radial: preserva a direção, só encurta o módulo).
DeslocamentoMetros limitarDeslocamento(double leste, double norte) {
  final modulo = sqrt(leste * leste + norte * norte);
  if (modulo <= limiteAjustePinoMetros) {
    return (leste: leste, norte: norte);
  }
  final fator = limiteAjustePinoMetros / modulo;
  return (leste: leste * fator, norte: norte * fator);
}
