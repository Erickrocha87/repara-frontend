import 'package:repara/core/formatting/codigo_protocolo.dart';

/// Resultado de um envio de ocorrência registrado com sucesso.
///
/// ATENÇÃO: este modelo é mock — a resposta real do backend é desconhecida
/// e será atualizada quando a integração HTTP for implementada. Em especial,
/// [demandaId], [relatosTotais] e [somadoAExistente] são simulados pelo mock.
final class ResultadoEnvio {
  const ResultadoEnvio({
    required this.codigoRastreio,
    required this.registradoEm,
    required this.demandaId,
    required this.relatosTotais,
    required this.somadoAExistente,
  });

  /// Código de rastreio gerado. Ex: 'REP-DEMO-000123'.
  final String codigoRastreio;

  final DateTime registradoEm;

  /// Demanda à qual a ocorrência ficou ligada (simulado no mock).
  final String demandaId;

  /// Total de relatos da demanda depois deste envio (simulado no mock).
  final int relatosTotais;

  /// Verdadeiro quando o relato foi somado a uma demanda existente; falso
  /// quando abriu uma nova demanda (simulado no mock).
  final bool somadoAExistente;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ResultadoEnvio &&
          runtimeType == other.runtimeType &&
          codigoRastreio == other.codigoRastreio &&
          registradoEm == other.registradoEm &&
          demandaId == other.demandaId &&
          relatosTotais == other.relatosTotais &&
          somadoAExistente == other.somadoAExistente;

  @override
  int get hashCode => Object.hash(
    codigoRastreio,
    registradoEm,
    demandaId,
    relatosTotais,
    somadoAExistente,
  );

  /// O código é mascarado: ele é a única credencial de consulta (ADR-004).
  @override
  String toString() =>
      'ResultadoEnvio(codigoRastreio: ${mascararCodigo(codigoRastreio)}, '
      'registradoEm: $registradoEm, demandaId: $demandaId, '
      'relatosTotais: $relatosTotais, somadoAExistente: $somadoAExistente)';
}
