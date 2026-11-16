/// Cenários de mock que controlam o comportamento do [MockReparaRepository].
///
/// MOVIDO de [lib/core/config/app_config.dart] — o arquivo original
/// re-exporta este enum para manter compatibilidade com imports existentes.
enum MockScenario {
  /// Retorna dados realistas com latência simulada (padrão: 350 ms).
  success,

  /// Retorna listas vazias — aciona o estado Empty na UI.
  empty,

  /// Lança [ReparaFailure.dadosIndisponiveis] — aciona o estado Error na UI.
  error,

  /// Igual a [success] com delay fixo de 2 s para testar loading states.
  slow,
}
