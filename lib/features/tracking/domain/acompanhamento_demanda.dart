import 'package:repara/core/formatting/codigo_protocolo.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';
import 'package:repara/features/demands/domain/entities/status_ocorrencia.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/tracking/domain/etapas_acompanhamento.dart';
import 'package:repara/features/tracking/domain/linha_do_tempo.dart';

/// Falha curada de "código desconhecido": a MESMA para um código inexistente
/// e para um código malformado (resposta uniforme, ADR-004), sem ecoar a
/// entrada.
const ReparaFailure kProtocoloNaoEncontrado = ReparaFailure.naoEncontrado(
  message:
      'Não encontramos um protocolo com este código. '
      'Confira o código e tente novamente.',
);

/// Read model do acompanhamento de uma ocorrência pelo código de rastreio
/// (`POST /ocorrencia/consulta`).
///
/// Só o que o backend devolve: sem fila, órgão, relatos, descrição, fotos nem
/// coordenadas (privacidade, ADR-004). As etapas exibidas saem de [passos].
final class AcompanhamentoDemanda {
  AcompanhamentoDemanda({
    required this.codigo,
    required this.statusOcorrencia,
    required this.categoria,
    required this.criadoEm,
    required this.atualizadoEm,
    required List<EventoLinhaDoTempo> linhaDoTempo,
    required this.minha,
    this.statusDemanda,
    this.numeroProtocolo,
    this.demandaId,
  }) : linhaDoTempo = List.unmodifiable(linhaDoTempo);

  /// Código de rastreio consultado (credencial: nunca inteiro em logs).
  final String codigo;

  final StatusOcorrencia statusOcorrencia;

  /// Nulo até a ocorrência ter uma demanda (ou se o status for desconhecido).
  final StatusDemanda? statusDemanda;

  /// Número do protocolo da prefeitura; ausente até um gestor preenchê-lo.
  final String? numeroProtocolo;

  final Categoria categoria;
  final DateTime criadoEm;
  final DateTime atualizadoEm;
  final List<EventoLinhaDoTempo> linhaDoTempo;

  /// O registro é do chamador (conta ou dispositivo).
  final bool minha;

  /// Id da demanda no mapa. A consulta real não o devolve (nulo): só o mock o
  /// preenche. Sem ele a tela não oferece "Ver no mapa".
  final String? demandaId;

  /// Etapa em que o registro está agora.
  TipoEtapa get etapa => etapaAtual(statusOcorrencia, statusDemanda);

  /// Passos da linha do tempo (ver [derivarPassos]).
  List<PassoAcompanhamento> get passos => derivarPassos(
    statusOcorrencia: statusOcorrencia,
    statusDemanda: statusDemanda,
    linhaDoTempo: linhaDoTempo,
    criadoEm: criadoEm,
    atualizadoEm: atualizadoEm,
  );

  @override
  // Sem localização, e o código é mascarado: pode ir a logs.
  String toString() =>
      'AcompanhamentoDemanda(codigo: ${mascararCodigo(codigo)}, '
      'statusOcorrencia: ${statusOcorrencia.name}, '
      'statusDemanda: ${statusDemanda?.name})';
}
