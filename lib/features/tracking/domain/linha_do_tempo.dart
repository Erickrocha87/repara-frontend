import 'package:repara/features/demands/domain/entities/status_demanda.dart';

/// Tipo de um evento da `linhaDoTempo` de `POST /ocorrencia/consulta`
/// (`docs/API_CONTRACT.md`): `RECEBIDA` (a ocorrência) ou um status de
/// demanda. O servidor pode acrescentar valores: um valor que o app não
/// conhece vira [desconhecido] e nunca quebra a tela.
enum TipoEventoLinhaDoTempo {
  recebida,
  aberta,
  emAndamento,
  resolvida,
  rejeitada,
  desconhecido;

  /// Converte o valor de rede; qualquer outro valor, inclusive `null`, vira
  /// [desconhecido].
  static TipoEventoLinhaDoTempo deCodigo(String? codigo) => switch (codigo) {
    'RECEBIDA' => recebida,
    'ABERTA' => aberta,
    'EM_ANDAMENTO' => emAndamento,
    'RESOLVIDA' => resolvida,
    'REJEITADA' => rejeitada,
    _ => desconhecido,
  };
}

/// Converte o `statusDemanda` de rede; `null` e valores desconhecidos viram
/// `null` (ainda sem demanda, ou um status que esta versão não conhece).
///
/// Fallback deliberado: um status novo do servidor é tratado como "sem
/// demanda" e a etapa passa a ser derivada só de `statusOcorrencia` (ver
/// `etapaAtual`), em vez de quebrar a tela. Isso pode mostrar uma etapa
/// anterior à real até o app ser atualizado.
StatusDemanda? statusDemandaDeCodigo(String? codigo) => switch (codigo) {
  'ABERTA' => StatusDemanda.aberta,
  'EM_ANDAMENTO' => StatusDemanda.emAndamento,
  'RESOLVIDA' => StatusDemanda.resolvida,
  'REJEITADA' => StatusDemanda.rejeitada,
  _ => null,
};

/// Um evento `{status, em}` da linha do tempo. [em] é nulo quando o servidor
/// não informa a data (o servidor ordena com datas nulas por último).
final class EventoLinhaDoTempo {
  const EventoLinhaDoTempo({required this.tipo, this.em});

  final TipoEventoLinhaDoTempo tipo;
  final DateTime? em;

  @override
  String toString() => 'EventoLinhaDoTempo(tipo: ${tipo.name}, em: $em)';
}
