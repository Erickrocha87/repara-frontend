/// Falhas tipadas do domínio Repara.
///
/// As mensagens são seguras para exibição direta ao usuário em pt-BR.
/// Stack traces e detalhes internos de infraestrutura nunca são expostos
/// nas mensagens de [ReparaFailure].
sealed class ReparaFailure {
  const ReparaFailure({required this.message});

  /// Mensagem localizada em pt-BR, segura para exibição ao usuário.
  final String message;

  /// Verdadeiro para [ReparaFailure.naoEncontrado] (404): a UI mostra "não está
  /// mais disponível" em vez de "Tentar novamente".
  bool get ehNaoEncontrado => this is _NaoEncontrado;

  /// Verdadeiro para [ReparaFailure.requisicaoInvalida] (400), por exemplo um
  /// cursor de paginação recusado.
  bool get ehRequisicaoInvalida => this is _RequisicaoInvalida;

  /// Verdadeiro para [ReparaFailure.acessoNegado] (403): em `GET /me`, a
  /// sessão não está vinculada a uma conta.
  bool get ehAcessoNegado => this is _AcessoNegado;

  /// Verdadeiro para [ReparaFailure.limiteExcedido] (429): a UI não oferece
  /// repetir antes de [retryAfter].
  bool get ehLimiteExcedido => this is _LimiteExcedido;

  /// Espera pedida pelo servidor (`Retry-After`), quando existe.
  Duration? get retryAfter => null;

  /// Verdadeiro quando o servidor recusou o envio de forma definitiva (a
  /// ocorrência NÃO foi registrada com esta chave): a chave de idempotência
  /// pode ser descartada. Nas demais falhas o resultado é incerto (rede, tempo,
  /// 5xx, limite, resposta ilegível) e a chave deve ser mantida na nova
  /// tentativa.
  bool get recusaDefinitiva =>
      this is _Conflito ||
      this is _RequisicaoInvalida ||
      this is _FotoInvalida ||
      this is _LocalizacaoDeslocada ||
      this is _AcessoNegado ||
      this is _NaoEncontrado;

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

  // --- Falhas vindas da API real (mapeadas em `core/api/falha_de_api.dart`).
  // A mensagem é sempre texto do app, nunca do servidor, da URL ou do corpo.

  const factory ReparaFailure.requisicaoInvalida({required String message}) =
      _RequisicaoInvalida;

  const factory ReparaFailure.fotoInvalida({required String message}) =
      _FotoInvalida;

  const factory ReparaFailure.sessaoInvalida({required String message}) =
      _SessaoInvalida;

  const factory ReparaFailure.acessoNegado({required String message}) =
      _AcessoNegado;

  const factory ReparaFailure.naoEncontrado({required String message}) =
      _NaoEncontrado;

  const factory ReparaFailure.conflito({required String message}) = _Conflito;

  const factory ReparaFailure.localizacaoDeslocada({required String message}) =
      _LocalizacaoDeslocada;

  /// Limite de requisições (429). [retryAfter] vem do `Retry-After`.
  const factory ReparaFailure.limiteExcedido({
    required String message,
    required Duration retryAfter,
  }) = _LimiteExcedido;

  /// Serviço indisponível (503). [retryAfter] só existe em alguns casos.
  const factory ReparaFailure.servicoIndisponivel({
    required String message,
    Duration? retryAfter,
  }) = _ServicoIndisponivel;

  const factory ReparaFailure.loginGoogleFalhou({required String message}) =
      _LoginGoogleFalhou;

  const factory ReparaFailure.loginGoogleIndisponivel({
    required String message,
  }) = _LoginGoogleIndisponivel;

  const factory ReparaFailure.servidor({required String message}) = _Servidor;

  const factory ReparaFailure.semConexao({required String message}) =
      _SemConexao;

  const factory ReparaFailure.tempoEsgotado({required String message}) =
      _TempoEsgotado;

  const factory ReparaFailure.respostaInvalida({required String message}) =
      _RespostaInvalida;
}

final class _RequisicaoInvalida extends ReparaFailure {
  const _RequisicaoInvalida({required super.message});

  @override
  String toString() => 'ReparaFailure.requisicaoInvalida(message: $message)';
}

final class _FotoInvalida extends ReparaFailure {
  const _FotoInvalida({required super.message});

  @override
  String toString() => 'ReparaFailure.fotoInvalida(message: $message)';
}

final class _SessaoInvalida extends ReparaFailure {
  const _SessaoInvalida({required super.message});

  @override
  String toString() => 'ReparaFailure.sessaoInvalida(message: $message)';
}

final class _AcessoNegado extends ReparaFailure {
  const _AcessoNegado({required super.message});

  @override
  String toString() => 'ReparaFailure.acessoNegado(message: $message)';
}

final class _NaoEncontrado extends ReparaFailure {
  const _NaoEncontrado({required super.message});

  @override
  String toString() => 'ReparaFailure.naoEncontrado(message: $message)';
}

final class _Conflito extends ReparaFailure {
  const _Conflito({required super.message});

  @override
  String toString() => 'ReparaFailure.conflito(message: $message)';
}

final class _LocalizacaoDeslocada extends ReparaFailure {
  const _LocalizacaoDeslocada({required super.message});

  @override
  String toString() => 'ReparaFailure.localizacaoDeslocada(message: $message)';
}

final class _LimiteExcedido extends ReparaFailure {
  const _LimiteExcedido({required super.message, required this.retryAfter});

  @override
  final Duration retryAfter;

  @override
  String toString() =>
      'ReparaFailure.limiteExcedido(message: $message, '
      'retryAfter: ${retryAfter.inSeconds}s)';
}

final class _ServicoIndisponivel extends ReparaFailure {
  const _ServicoIndisponivel({required super.message, this.retryAfter});

  @override
  final Duration? retryAfter;

  @override
  String toString() =>
      'ReparaFailure.servicoIndisponivel(message: $message, '
      'retryAfter: ${retryAfter?.inSeconds}s)';
}

final class _LoginGoogleFalhou extends ReparaFailure {
  const _LoginGoogleFalhou({required super.message});

  @override
  String toString() => 'ReparaFailure.loginGoogleFalhou(message: $message)';
}

final class _LoginGoogleIndisponivel extends ReparaFailure {
  const _LoginGoogleIndisponivel({required super.message});

  @override
  String toString() =>
      'ReparaFailure.loginGoogleIndisponivel(message: $message)';
}

final class _Servidor extends ReparaFailure {
  const _Servidor({required super.message});

  @override
  String toString() => 'ReparaFailure.servidor(message: $message)';
}

final class _SemConexao extends ReparaFailure {
  const _SemConexao({required super.message});

  @override
  String toString() => 'ReparaFailure.semConexao(message: $message)';
}

final class _TempoEsgotado extends ReparaFailure {
  const _TempoEsgotado({required super.message});

  @override
  String toString() => 'ReparaFailure.tempoEsgotado(message: $message)';
}

final class _RespostaInvalida extends ReparaFailure {
  const _RespostaInvalida({required super.message});

  @override
  String toString() => 'ReparaFailure.respostaInvalida(message: $message)';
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
