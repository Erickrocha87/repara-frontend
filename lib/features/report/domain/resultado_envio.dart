/// Resultado de um envio de ocorrência registrado com sucesso.
///
/// ATENÇÃO: este modelo é mock — a resposta real do backend é desconhecida
/// e será atualizada quando a integração HTTP for implementada.
final class ResultadoEnvio {
  const ResultadoEnvio({
    required this.codigoRastreio,
    required this.registradoEm,
  });

  /// Código de rastreio gerado. Ex: 'REP-DEMO-000123'.
  final String codigoRastreio;

  final DateTime registradoEm;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ResultadoEnvio &&
          runtimeType == other.runtimeType &&
          codigoRastreio == other.codigoRastreio &&
          registradoEm == other.registradoEm;

  @override
  int get hashCode => Object.hash(codigoRastreio, registradoEm);

  @override
  String toString() =>
      'ResultadoEnvio(codigoRastreio: $codigoRastreio, '
      'registradoEm: $registradoEm)';
}
