import 'package:repara/core/formatting/codigo_protocolo.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';

/// Falha curada de "código desconhecido": a MESMA para um código inexistente
/// e para um código malformado (resposta uniforme, ADR-004), sem ecoar a
/// entrada. O contrato real é UNKNOWN: um tipo de falha próprio ("não
/// encontrado") só entra com o backend; até lá usa `dadosIndisponiveis`, e a
/// UI mostra "Tentar novamente" também aqui (cosmético).
const ReparaFailure kProtocoloNaoEncontrado = ReparaFailure.dadosIndisponiveis(
  message:
      'Não encontramos um protocolo com este código. '
      'Confira o código e tente novamente.',
);

/// Etapas da timeline de acompanhamento.
///
/// ENUM DE APRESENTAÇÃO DE DEMONSTRAÇÃO, não de domínio: "Confirmada" não
/// existe em [StatusDemanda] e o backend (UNKNOWN) pode não ter essa etapa.
/// "Encaminhada" é o rótulo de [StatusDemanda.emAndamento] (A-13).
enum EtapaAcompanhamento { aberta, confirmada, encaminhada, resolvida }

/// Um passo da timeline.
///
/// DEMONSTRAÇÃO: [data] e [orgao] são inventados pelo mock; a UI deve rotular
/// [orgao] (e a etapa Confirmada) com o selo "Demonstração". Um passo ainda não
/// alcançado ([alcancada] falso) não tem data nem órgão.
final class PassoAcompanhamento {
  const PassoAcompanhamento({
    required this.etapa,
    required this.alcancada,
    this.data,
    this.orgao,
  });

  final EtapaAcompanhamento etapa;
  final bool alcancada;

  /// MOCK. Nulo se a etapa não foi alcançada.
  final DateTime? data;

  /// MOCK. Órgão responsável na etapa; nulo se não se aplica ou não foi
  /// alcançada.
  final String? orgao;
}

/// Read model do acompanhamento de uma ocorrência pelo código de protocolo.
///
/// Sem coordenadas, foto nem descrição: só o que a tela de acompanhamento
/// mostra (privacidade, ADR-004).
///
/// Campos de DEMONSTRAÇÃO, que a UI rotula com o selo "Demonstração" (o
/// backend não existe e nada disto é contrato): [posicaoNaFila], a etapa
/// [EtapaAcompanhamento.confirmada], o `orgao` e as datas dos [timeline].
/// [codigo], [categoria], [status], [relatos] e [diasEmAberto] seguem a
/// demanda ligada ao protocolo (inclusive a existente, quando o relato foi
/// somado a ela, A-3).
final class AcompanhamentoDemanda {
  AcompanhamentoDemanda({
    required this.codigo,
    required this.demandaId,
    required this.categoria,
    required this.status,
    required this.relatos,
    required this.criadaEm,
    required this.diasEmAberto,
    required this.posicaoNaFila,
    required this.etapaAtual,
    required List<PassoAcompanhamento> timeline,
  }) : timeline = List.unmodifiable(timeline);

  /// Dias inteiros entre [criadaEm] e [agora] (nunca negativo). O relógio é
  /// sempre injetado por quem chama.
  static int calcularDiasEmAberto({
    required DateTime criadaEm,
    required DateTime agora,
  }) {
    final dias = agora.difference(criadaEm).inDays;
    return dias < 0 ? 0 : dias;
  }

  /// Código de protocolo consultado (credencial: nunca em logs inteiro).
  final String codigo;
  final String demandaId;
  final Categoria categoria;

  /// Status de domínio da demanda. A UI exibe [StatusDemanda.emAndamento] como
  /// "Encaminhada".
  final StatusDemanda status;
  final int relatos;
  final DateTime criadaEm;
  final int diasEmAberto;

  /// MOCK. Posição de demonstração na fila (>= 1).
  final int posicaoNaFila;
  final EtapaAcompanhamento etapaAtual;

  /// Sempre as 4 etapas, em ordem; imutável.
  final List<PassoAcompanhamento> timeline;

  @override
  // Sem localização, e o código é mascarado: pode ir a logs.
  String toString() =>
      'AcompanhamentoDemanda(codigo: ${mascararCodigo(codigo)}, '
      'demandaId: $demandaId, status: ${status.name}, '
      'etapaAtual: ${etapaAtual.name})';
}
