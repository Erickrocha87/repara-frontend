import 'dart:math' show sqrt;

/// Deslocamento máximo do pino em relação à leitura original do GPS.
///
/// O servidor recusa mais de 100 m (`LOCALIZACAO_DESLOCADA`, valor
/// configurável no servidor); o app para em 90 m, com margem, como o contrato
/// recomenda (`docs/API_CONTRACT.md`, `POST /ocorrencia`).
const double limiteAjustePinoMetros = 90;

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
