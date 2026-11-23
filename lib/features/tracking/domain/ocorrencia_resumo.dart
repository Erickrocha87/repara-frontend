import 'package:repara/core/formatting/codigo_protocolo.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';
import 'package:repara/features/demands/domain/entities/status_ocorrencia.dart';
import 'package:repara/features/tracking/domain/etapas_acompanhamento.dart';

/// Item de "Meus registros" (`GET /me/ocorrencias`): sem linha do tempo (use a
/// consulta por código para o detalhe).
final class OcorrenciaResumo {
  const OcorrenciaResumo({
    required this.codigo,
    required this.statusOcorrencia,
    required this.categoria,
    required this.criadoEm,
    required this.atualizadoEm,
    this.statusDemanda,
    this.numeroProtocolo,
  });

  /// Código de rastreio (credencial: nunca inteiro em logs).
  final String codigo;
  final StatusOcorrencia statusOcorrencia;

  /// Nulo até haver demanda.
  final StatusDemanda? statusDemanda;
  final String? numeroProtocolo;
  final Categoria categoria;
  final DateTime criadoEm;
  final DateTime atualizadoEm;

  /// Etapa em que o registro está agora.
  TipoEtapa get etapa => etapaAtual(statusOcorrencia, statusDemanda);

  @override
  String toString() =>
      'OcorrenciaResumo(codigo: ${mascararCodigo(codigo)}, '
      'statusOcorrencia: ${statusOcorrencia.name}, '
      'statusDemanda: ${statusDemanda?.name})';
}

/// Uma página de `GET /me/ocorrencias`. [proximoCursor] é opaco (devolvido ao
/// servidor sem alteração) e nulo na última página.
final class PaginaOcorrencias {
  PaginaOcorrencias({required List<OcorrenciaResumo> itens, this.proximoCursor})
    : itens = List.unmodifiable(itens);

  final List<OcorrenciaResumo> itens;
  final String? proximoCursor;

  @override
  String toString() =>
      'PaginaOcorrencias(itens: ${itens.length}, '
      'temMais: ${proximoCursor != null})';
}
