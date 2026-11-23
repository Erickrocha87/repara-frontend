import 'package:repara/core/formatting/codigo_protocolo.dart';
import 'package:repara/features/demands/domain/entities/status_ocorrencia.dart';

/// Resultado de um envio de ocorrência registrado com sucesso.
///
/// O backend devolve só `{status, codigoRastreio}` (`docs/API_CONTRACT.md`,
/// `POST /ocorrencia`); [statusOcorrencia] e [codigoRastreio] são o contrato.
/// [registradoEm] é o relógio do app. [demandaId], [relatosTotais] e
/// [somadoAExistente] só existem no mock de demonstração (nulos no modo real).
final class ResultadoEnvio {
  const ResultadoEnvio({
    required this.codigoRastreio,
    required this.statusOcorrencia,
    required this.registradoEm,
    this.demandaId,
    this.relatosTotais,
    this.somadoAExistente,
  });

  /// Código de rastreio gerado. Ex: '7K2MQ9XT' (forma canônica).
  final String codigoRastreio;

  /// Status da ocorrência no momento da resposta (num replay idempotente pode
  /// ser diferente de `RECEBIDA`).
  final StatusOcorrencia statusOcorrencia;

  final DateTime registradoEm;

  /// Demanda à qual a ocorrência ficou ligada (só o mock).
  final String? demandaId;

  /// Total de relatos da demanda depois deste envio (só o mock).
  final int? relatosTotais;

  /// Verdadeiro quando o relato foi somado a uma demanda existente (só o
  /// mock).
  final bool? somadoAExistente;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ResultadoEnvio &&
          runtimeType == other.runtimeType &&
          codigoRastreio == other.codigoRastreio &&
          statusOcorrencia == other.statusOcorrencia &&
          registradoEm == other.registradoEm &&
          demandaId == other.demandaId &&
          relatosTotais == other.relatosTotais &&
          somadoAExistente == other.somadoAExistente;

  @override
  int get hashCode => Object.hash(
    codigoRastreio,
    statusOcorrencia,
    registradoEm,
    demandaId,
    relatosTotais,
    somadoAExistente,
  );

  /// O código é mascarado: ele é a única credencial de consulta (ADR-004).
  @override
  String toString() =>
      'ResultadoEnvio(codigoRastreio: ${mascararCodigo(codigoRastreio)}, '
      'statusOcorrencia: ${statusOcorrencia.name}, '
      'registradoEm: $registradoEm, demandaId: $demandaId, '
      'relatosTotais: $relatosTotais, somadoAExistente: $somadoAExistente)';
}
