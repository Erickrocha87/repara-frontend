/// Falhas tipadas do domínio Repara.
///
/// As mensagens são seguras para exibição direta ao usuário em pt-BR.
/// Stack traces e detalhes internos de infraestrutura nunca são expostos
/// nas mensagens de [ReparaFailure].
sealed class ReparaFailure {
  const ReparaFailure({required this.message});

  /// Mensagem localizada em pt-BR, segura para exibição ao usuário.
  final String message;

  const factory ReparaFailure.dadosIndisponiveis({required String message}) =
      _DadosIndisponiveis;

  const factory ReparaFailure.envioFalhou({required String message}) =
      _EnvioFalhou;

  const factory ReparaFailure.localizacaoIndisponivel({
    required String message,
  }) = _LocalizacaoIndisponivel;

  const factory ReparaFailure.capturaFalhou({required String message}) =
      _CapturaFalhou;

  const factory ReparaFailure.desconhecida({required String message}) =
      _Desconhecida;
}

final class _DadosIndisponiveis extends ReparaFailure {
  const _DadosIndisponiveis({required super.message});

  @override
  String toString() => 'ReparaFailure.dadosIndisponiveis(message: $message)';
}

final class _EnvioFalhou extends ReparaFailure {
  const _EnvioFalhou({required super.message});

  @override
  String toString() => 'ReparaFailure.envioFalhou(message: $message)';
}

final class _LocalizacaoIndisponivel extends ReparaFailure {
  const _LocalizacaoIndisponivel({required super.message});

  @override
  String toString() =>
      'ReparaFailure.localizacaoIndisponivel(message: $message)';
}

final class _CapturaFalhou extends ReparaFailure {
  const _CapturaFalhou({required super.message});

  @override
  String toString() => 'ReparaFailure.capturaFalhou(message: $message)';
}

final class _Desconhecida extends ReparaFailure {
  const _Desconhecida({required super.message});

  @override
  String toString() => 'ReparaFailure.desconhecida(message: $message)';
}
