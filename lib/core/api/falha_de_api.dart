import 'package:repara/core/api/api_erro.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';

/// Onde a chamada acontece. Só muda o texto de alguns códigos
/// (`RECURSO_NAO_ENCONTRADO` e `CONFLITO`).
enum ContextoFalha { leitura, envio, consulta, conta }

/// Espera usada quando um 429 chega sem `Retry-After` válido.
const Duration kEsperaPadraoLimite = Duration(seconds: 5);

const ReparaFailure kFalhaSemConexao = ReparaFailure.semConexao(
  message: 'Sem conexão com a internet. Verifique a rede e tente novamente.',
);

const ReparaFailure kFalhaTempoEsgotado = ReparaFailure.tempoEsgotado(
  message: 'A resposta demorou demais. Tente novamente.',
);

const ReparaFailure kFalhaRespostaInvalida = ReparaFailure.respostaInvalida(
  message: 'Recebemos uma resposta inesperada. Tente novamente.',
);

const ReparaFailure _requisicaoInvalida = ReparaFailure.requisicaoInvalida(
  message: 'Algum dado não foi aceito. Revise e tente novamente.',
);

const ReparaFailure _fotoInvalida = ReparaFailure.fotoInvalida(
  message: 'Uma das fotos não pôde ser usada. Use JPEG ou PNG menor.',
);

const ReparaFailure _sessaoInvalida = ReparaFailure.sessaoInvalida(
  message: 'Sua sessão expirou. Tente novamente.',
);

const ReparaFailure _acessoNegado = ReparaFailure.acessoNegado(
  message: 'Você não tem acesso a este recurso.',
);

const ReparaFailure _localizacaoDeslocada = ReparaFailure.localizacaoDeslocada(
  message: 'O local marcado está longe demais da sua posição.',
);

const ReparaFailure _servidor = ReparaFailure.servidor(
  message: 'Erro no servidor. Tente novamente.',
);

const ReparaFailure _desconhecida = ReparaFailure.desconhecida(
  message: 'Algo deu errado. Tente novamente.',
);

const ReparaFailure _loginGoogleFalhou = ReparaFailure.loginGoogleFalhou(
  message: 'Não foi possível entrar com o Google. Tente novamente.',
);

const ReparaFailure _loginGoogleIndisponivel =
    ReparaFailure.loginGoogleIndisponivel(
      message: 'Entrar com o Google não está disponível no momento.',
    );

/// Falhas do vínculo Google usadas fora do mapeamento HTTP (a recusa do ID
/// token, ou o plugin que não o obteve).
const ReparaFailure kFalhaLoginGoogleFalhou = _loginGoogleFalhou;
const ReparaFailure kFalhaLoginGoogleIndisponivel = _loginGoogleIndisponivel;

/// Falha de sessão (retentável): o servidor não reconheceu a sessão do
/// aparelho.
const ReparaFailure kFalhaSessaoInvalida = _sessaoInvalida;

/// Códigos do catálogo que viram [ReparaFailure.requisicaoInvalida].
const Set<String> _codigosRequisicaoInvalida = {
  'VALIDACAO_FALHOU',
  'CORPO_ILEGIVEL',
  'PARAMETRO_AUSENTE',
  'PARAMETRO_INVALIDO',
  'PARTE_AUSENTE',
  'MULTIPART_INVALIDO',
  'REQUISICAO_INVALIDA',
  'TIPO_MIDIA_NAO_ACEITO',
  'TIPO_MIDIA_NAO_SUPORTADO',
  'METODO_NAO_PERMITIDO',
  'CORPO_MUITO_GRANDE',
};

const Set<String> _codigosFotoInvalida = {
  'TIPO_IMAGEM_NAO_SUPORTADO',
  'IMAGEM_INVALIDA',
  'ARQUIVO_MUITO_GRANDE',
};

/// Traduz um [ApiErro] para [ReparaFailure].
///
/// O `internalCode` conhecido vence o status. Código desconhecido, ausente ou
/// envelope malformado caem no mapeamento pelo status. A mensagem é sempre do
/// app, escolhida aqui; nada do corpo ou da URL chega a ela.
ReparaFailure falhaDeApi(ApiErro erro, {required ContextoFalha contexto}) {
  final codigo = erro.internalCode;
  if (codigo != null) {
    final porCodigo = _porCodigo(codigo, erro, contexto);
    if (porCodigo != null) return porCodigo;
  }
  return _porStatus(erro, contexto);
}

ReparaFailure? _porCodigo(String codigo, ApiErro erro, ContextoFalha contexto) {
  if (_codigosRequisicaoInvalida.contains(codigo)) return _requisicaoInvalida;
  if (_codigosFotoInvalida.contains(codigo)) return _fotoInvalida;
  switch (codigo) {
    case 'NAO_AUTENTICADO':
      return _sessaoInvalida;
    case 'ACESSO_NEGADO':
      return _acessoNegado;
    case 'RECURSO_NAO_ENCONTRADO':
      return _naoEncontrado(contexto);
    case 'CONFLITO':
      return _conflito(contexto);
    case 'LOCALIZACAO_DESLOCADA':
      return _localizacaoDeslocada;
    case 'LIMITE_EXCEDIDO':
      return _limite(erro);
    case 'SERVICO_INDISPONIVEL':
      return _servicoIndisponivel(erro);
    case 'TOKEN_GOOGLE_INVALIDO':
      return _loginGoogleFalhou;
    case 'LOGIN_GOOGLE_INDISPONIVEL':
      return _loginGoogleIndisponivel;
    case 'ERRO_INTERNO':
      return _servidor;
  }
  return null;
}

ReparaFailure _porStatus(ApiErro erro, ContextoFalha contexto) {
  final status = erro.status;
  if (status >= 500 && status <= 599) return _servidor;
  return switch (status) {
    400 => _requisicaoInvalida,
    401 => _sessaoInvalida,
    403 => _acessoNegado,
    404 => _naoEncontrado(contexto),
    409 => _conflito(contexto),
    413 => _fotoInvalida,
    429 => _limite(erro),
    _ => _desconhecida,
  };
}

ReparaFailure _naoEncontrado(ContextoFalha contexto) {
  final mensagem = switch (contexto) {
    ContextoFalha.consulta =>
      'Não encontramos um protocolo com este código. '
          'Confira o código e tente novamente.',
    ContextoFalha.envio => 'Categoria indisponível. Escolha outra.',
    ContextoFalha.leitura ||
    ContextoFalha.conta => 'Não encontramos o que você procurou.',
  };
  return ReparaFailure.naoEncontrado(message: mensagem);
}

ReparaFailure _conflito(ContextoFalha contexto) {
  final mensagem = switch (contexto) {
    ContextoFalha.envio =>
      'Este registro conflita com um envio anterior. '
          'Revise os dados e tente novamente.',
    ContextoFalha.conta => 'Esta conta não pôde ser vinculada.',
    ContextoFalha.leitura || ContextoFalha.consulta =>
      'Não foi possível concluir por um conflito. Tente novamente.',
  };
  return ReparaFailure.conflito(message: mensagem);
}

ReparaFailure _limite(ApiErro erro) {
  final espera = erro.retryAfter ?? kEsperaPadraoLimite;
  return ReparaFailure.limiteExcedido(
    message: 'Muitas tentativas. Aguarde ${espera.inSeconds} s.',
    retryAfter: espera,
  );
}

ReparaFailure _servicoIndisponivel(ApiErro erro) {
  return ReparaFailure.servicoIndisponivel(
    message: 'Serviço indisponível. Tente em instantes.',
    retryAfter: erro.retryAfter,
  );
}
