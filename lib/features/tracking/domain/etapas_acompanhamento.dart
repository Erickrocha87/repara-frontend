import 'package:repara/features/demands/domain/entities/status_demanda.dart';
import 'package:repara/features/demands/domain/entities/status_ocorrencia.dart';
import 'package:repara/features/tracking/domain/linha_do_tempo.dart';

/// Etapas do acompanhamento, derivadas do que o backend informa (tabela
/// "Status e etapas" da spec de integração). Não existe "Encaminhada" no
/// backend.
enum TipoEtapa {
  recebido,
  emAnalise,
  demandaAberta,
  somadoADemanda,
  emAndamento,
  resolvida,
  rejeitada,
}

/// Um passo da linha do tempo exibida.
final class PassoAcompanhamento {
  const PassoAcompanhamento({
    required this.tipo,
    required this.alcancada,
    required this.atual,
    this.data,
  });

  final TipoEtapa tipo;

  /// A etapa já foi alcançada (inclui a atual).
  final bool alcancada;

  /// É a etapa em que o registro está agora.
  final bool atual;

  /// Nula quando o backend não informa a data da etapa (por exemplo "Em
  /// análise") ou quando ela não foi alcançada.
  final DateTime? data;

  @override
  String toString() =>
      'PassoAcompanhamento(tipo: ${tipo.name}, alcancada: $alcancada, '
      'atual: $atual)';
}

/// Etapa em que o registro está agora, a partir de [statusOcorrencia] e
/// [statusDemanda] (`null` até haver demanda). O status da demanda, quando
/// presente, prevalece sobre o da ocorrência. Um [StatusOcorrencia.desconhecido]
/// sem demanda fica em [TipoEtapa.recebido] (a etapa mais conservadora).
TipoEtapa etapaAtual(
  StatusOcorrencia statusOcorrencia,
  StatusDemanda? statusDemanda,
) {
  return switch (statusDemanda) {
    StatusDemanda.resolvida => TipoEtapa.resolvida,
    StatusDemanda.rejeitada => TipoEtapa.rejeitada,
    StatusDemanda.emAndamento => TipoEtapa.emAndamento,
    StatusDemanda.aberta => _comDemanda(statusOcorrencia),
    null => switch (statusOcorrencia) {
      StatusOcorrencia.recebida ||
      StatusOcorrencia.desconhecido => TipoEtapa.recebido,
      StatusOcorrencia.processando ||
      StatusOcorrencia.emRevisao => TipoEtapa.emAnalise,
      StatusOcorrencia.associada ||
      StatusOcorrencia.novaDemanda => _comDemanda(statusOcorrencia),
    },
  };
}

TipoEtapa _comDemanda(StatusOcorrencia statusOcorrencia) =>
    statusOcorrencia == StatusOcorrencia.associada
    ? TipoEtapa.somadoADemanda
    : TipoEtapa.demandaAberta;

int _nivel(TipoEtapa etapa) => switch (etapa) {
  TipoEtapa.recebido => 1,
  TipoEtapa.emAnalise => 2,
  TipoEtapa.demandaAberta || TipoEtapa.somadoADemanda => 3,
  TipoEtapa.emAndamento => 4,
  TipoEtapa.resolvida || TipoEtapa.rejeitada => 5,
};

/// Passos da linha do tempo de um registro: Recebido, Em análise, Demanda
/// aberta (ou Somado a uma demanda), Em andamento e Resolvida (ou Rejeitada).
///
/// - A etapa atual vem de [etapaAtual]; as anteriores são "alcançadas".
/// - As datas vêm de [linhaDoTempo]: Recebido usa o evento `RECEBIDA` (ou
///   [criadoEm]); Demanda aberta usa o evento `ABERTA` e, sem ele, fica sem
///   data (nunca cai em [atualizadoEm], que não é a data de abertura); Em
///   andamento e a etapa final usam o evento mais recente do ciclo atual (ver
///   abaixo). Eventos de demanda anteriores ao `RECEBIDA` não viram etapa nem
///   data. [atualizadoEm] não é usado hoje e é mantido só pela assinatura.
/// - Reabertura: o painel pode reabrir uma demanda `RESOLVIDA`/`REJEITADA`, e
///   a linha do tempo repete status sem marcar a reabertura
///   (`docs/API_CONTRACT.md`). O ciclo atual são os eventos depois do último
///   encerramento seguido de um evento `ABERTA`/`EM_ANDAMENTO`; um
///   encerramento anterior nunca vira a data da etapa final.
/// - Eventos desconhecidos e datas nulas são tolerados (datas nulas ficam por
///   último na ordenação).
/// - Uma demanda rejeitada que não esteve em andamento no ciclo atual não
///   mostra a etapa "Em andamento".
List<PassoAcompanhamento> derivarPassos({
  required StatusOcorrencia statusOcorrencia,
  required StatusDemanda? statusDemanda,
  required List<EventoLinhaDoTempo> linhaDoTempo,
  required DateTime criadoEm,
  required DateTime atualizadoEm,
}) {
  final atual = etapaAtual(statusOcorrencia, statusDemanda);
  final nivelAtual = _nivel(atual);
  final eventos = _ordenar(linhaDoTempo);

  final recebidaEm = _primeiraData(eventos, TipoEventoLinhaDoTempo.recebida);
  final inicio = recebidaEm ?? criadoEm;

  DateTime? dataDe(TipoEventoLinhaDoTempo tipo) {
    for (final e in eventos) {
      if (e.tipo != tipo) continue;
      final em = e.em;
      if (em == null || em.isBefore(inicio)) continue;
      return em;
    }
    return null;
  }

  final ciclo = _cicloAtual([
    for (final e in eventos)
      if (e.em case final em? when !em.isBefore(inicio)) e,
  ]);

  DateTime? ultimaNoCiclo(TipoEventoLinhaDoTempo tipo) {
    for (final e in ciclo.reversed) {
      if (e.tipo == tipo) return e.em;
    }
    return null;
  }

  final somado = statusOcorrencia == StatusOcorrencia.associada;
  final rejeitada = atual == TipoEtapa.rejeitada;
  final teveAndamento =
      ultimaNoCiclo(TipoEventoLinhaDoTempo.emAndamento) != null;

  final slots = <({TipoEtapa tipo, int nivel, DateTime? Function() data})>[
    (tipo: TipoEtapa.recebido, nivel: 1, data: () => inicio),
    (tipo: TipoEtapa.emAnalise, nivel: 2, data: () => null),
    (
      tipo: somado ? TipoEtapa.somadoADemanda : TipoEtapa.demandaAberta,
      nivel: 3,
      // Sem evento `ABERTA` (ou só um anterior ao `RECEBIDA`) a data fica
      // nula: `atualizadoEm` muda a cada alteração e não é a data de abertura.
      data: () => dataDe(TipoEventoLinhaDoTempo.aberta),
    ),
    if (!rejeitada || teveAndamento)
      (
        tipo: TipoEtapa.emAndamento,
        nivel: 4,
        data: () => ultimaNoCiclo(TipoEventoLinhaDoTempo.emAndamento),
      ),
    (
      tipo: rejeitada ? TipoEtapa.rejeitada : TipoEtapa.resolvida,
      nivel: 5,
      data: () => ultimaNoCiclo(
        rejeitada
            ? TipoEventoLinhaDoTempo.rejeitada
            : TipoEventoLinhaDoTempo.resolvida,
      ),
    ),
  ];

  return List.unmodifiable([
    for (final s in slots)
      PassoAcompanhamento(
        tipo: s.tipo,
        alcancada: s.nivel <= nivelAtual,
        atual: s.tipo == atual,
        data: s.nivel <= nivelAtual ? s.data() : null,
      ),
  ]);
}

bool _encerramento(TipoEventoLinhaDoTempo tipo) =>
    tipo == TipoEventoLinhaDoTempo.resolvida ||
    tipo == TipoEventoLinhaDoTempo.rejeitada;

bool _reabertura(TipoEventoLinhaDoTempo tipo) =>
    tipo == TipoEventoLinhaDoTempo.aberta ||
    tipo == TipoEventoLinhaDoTempo.emAndamento;

/// Recebe eventos já ordenados, com data e a partir do `RECEBIDA`. Devolve os
/// eventos depois do último encerramento que tem um evento `ABERTA` ou
/// `EM_ANDAMENTO` depois dele; sem isso, todos.
List<EventoLinhaDoTempo> _cicloAtual(List<EventoLinhaDoTempo> eventos) {
  var inicioDoCiclo = 0;
  var reabriuDepois = false;
  for (var i = eventos.length - 1; i >= 0; i--) {
    final tipo = eventos[i].tipo;
    if (_encerramento(tipo) && reabriuDepois) {
      inicioDoCiclo = i + 1;
      break;
    }
    if (_reabertura(tipo)) reabriuDepois = true;
  }
  return eventos.sublist(inicioDoCiclo);
}

DateTime? _primeiraData(
  List<EventoLinhaDoTempo> eventos,
  TipoEventoLinhaDoTempo tipo,
) {
  for (final e in eventos) {
    if (e.tipo == tipo && e.em != null) return e.em;
  }
  return null;
}

/// Cópia ordenada por data, com datas nulas por último e ordem original nos
/// empates (a ordenação do Dart não é estável).
List<EventoLinhaDoTempo> _ordenar(List<EventoLinhaDoTempo> eventos) {
  final indexados = eventos.indexed.toList()
    ..sort((a, b) {
      final x = a.$2.em;
      final y = b.$2.em;
      if (x == null && y == null) return a.$1.compareTo(b.$1);
      if (x == null) return 1;
      if (y == null) return -1;
      final c = x.compareTo(y);
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
  return [for (final e in indexados) e.$2];
}
