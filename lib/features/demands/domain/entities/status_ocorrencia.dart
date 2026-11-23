/// Status de uma ocorrência (relato) registrada, como o backend o informa
/// (`docs/API_CONTRACT.md`, enum `StatusOcorrencia`).
///
/// Fluxo normal: `RECEBIDA` → `PROCESSANDO` → `ASSOCIADA`, `EM_REVISAO` ou
/// `NOVA_DEMANDA`. O servidor pode acrescentar valores: um valor que o app não
/// conhece vira [desconhecido] (nunca quebra a tela).
enum StatusOcorrencia {
  recebida,
  processando,
  associada,
  emRevisao,
  novaDemanda,
  desconhecido;

  /// Converte o valor de rede (`RECEBIDA`, `NOVA_DEMANDA`, ...); qualquer outro
  /// valor, inclusive `null`, vira [desconhecido].
  static StatusOcorrencia deCodigo(String? codigo) => switch (codigo) {
    'RECEBIDA' => recebida,
    'PROCESSANDO' => processando,
    'ASSOCIADA' => associada,
    'EM_REVISAO' => emRevisao,
    'NOVA_DEMANDA' => novaDemanda,
    _ => desconhecido,
  };
}
