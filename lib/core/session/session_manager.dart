import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:repara/core/api/api_client.dart';
import 'package:repara/core/api/api_erro.dart';
import 'package:repara/core/api/falha_de_api.dart';
import 'package:repara/core/session/sessao_tokens.dart';
import 'package:repara/core/session/session_store.dart';
import 'package:repara/core/session/uuid_v4.dart';
import 'package:repara/features/account/domain/google_id_token_gateway.dart';
import 'package:repara/features/account/domain/vinculo_google.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';

/// Relógio de parede injetável (os testes usam um fake). Só serve de reserva
/// quando a resposta não traz o cabeçalho `Date`; a validade do access token é
/// medida pelo relógio monotônico.
typedef Relogio = DateTime Function();

/// Relógio monotônico injetável: tempo decorrido desde uma origem qualquer.
/// Não é afetado por ajustes do relógio do aparelho.
typedef RelogioMonotonico = Duration Function();

/// Quanto antes da expiração o access token é renovado (AC-8).
const Duration kMargemRenovacao = Duration(seconds: 60);

/// Intervalo mínimo entre duas renovações PROATIVAS. Protege o servidor (e o
/// bloqueio por IP) de um laço de refresh quando a validade informada é curta
/// demais. A renovação reativa a um 401 não é limitada por ele.
const Duration kIntervaloMinimoRenovacao = Duration(seconds: 30);

/// Ciclo de vida padrão do access token (contrato do backend: 15 min). Teto da
/// estimativa quando a resposta não traz `Date`.
const Duration kVidaPadraoAccess = Duration(minutes: 15);

/// Teto defensivo para a vida restante calculada a partir do `Date` do servidor.
const Duration kVidaMaximaAccess = Duration(hours: 1);

/// Espera máxima pela trava de [SessionManager.exclusivo].
const Duration kTimeoutTrava = Duration(seconds: 30);

/// Duração máxima de um voo (renovar ou criar sessão), já com a trava em mãos.
/// Cobre o HTTP (15 s) e a gravação no store.
const Duration kTimeoutVoo = Duration(seconds: 60);

/// Duração máxima de cada operação no [SessionStore].
const Duration kTimeoutStore = Duration(seconds: 10);

/// Falha (repetível) quando o refresh guardado não pôde ser lido do store.
/// Mensagem fixa, sem dado sensível.
const ReparaFailure kFalhaLeituraDaSessao = ReparaFailure.servicoIndisponivel(
  message:
      'Não foi possível acessar sua sessão neste aparelho. '
      'Tente novamente.',
);

/// Espera máxima pela tela do Google (a pessoa pode largá-la aberta). Passou,
/// a tentativa falha como [IdTokenFalhou] e o estado em andamento é limpo.
const Duration kTimeoutIdToken = Duration(minutes: 5);

/// Limites do servidor para `POST /session/google` (BC): ID token até 4096
/// caracteres e refresh até 128. Acima disso o envio nem é tentado.
const int kIdTokenMaxCaracteres = 4096;
const int kRefreshMaxNoVinculo = 128;

/// Vida do access quando a resposta 200 do vínculo traz uma validade que o
/// cálculo recusa: o refresh novo já foi gravado e o access dura pouco, em vez
/// de a resposta (já consumida no servidor) ser jogada fora.
const Duration kVidaAccessVinculoInvalido = Duration(seconds: 90);

/// O refresh guardado foi recusado depois de um envio do vínculo (ou o 200 se
/// perdeu): a sessão local morreu e o vínculo pode ter sido concluído no
/// servidor. Texto do app.
const ReparaFailure kFalhaVinculoTalvezConcluido = ReparaFailure.sessaoInvalida(
  message: 'Talvez o vínculo tenha sido concluído. Entre novamente.',
);

const String kRotaSessaoAnonima = '/session/anonymous';
const String kRotaSessaoRefresh = '/session/refresh';
const String kRotaSessaoLogout = '/session/logout';
const String kRotaGoogleNonce = '/session/google/nonce';
const String kRotaGoogle = '/session/google';

/// Sinaliza, só dentro deste arquivo, um 401 `NAO_AUTENTICADO` numa chamada
/// autenticada do vínculo Google.
final class _SessaoNaoReconhecida implements Exception {
  const _SessaoNaoReconhecida();
}

/// Resultado de [SessionManager.sair]. A sessão local SEMPRE termina (tokens
/// em memória descartados, [SessionManager.identidade] incrementada); o que
/// varia é o que não pôde ser confirmado.
enum ResultadoSaida {
  /// O servidor revogou a sessão (ou ela já não existia) e o armazenamento
  /// foi limpo.
  concluida,

  /// Saiu neste aparelho, mas o servidor não confirmou a revogação (rede,
  /// 429, 5xx...). A sessão antiga só expira sozinha lá.
  servidorNaoConfirmou,

  /// O armazenamento seguro não apagou o refresh token. Repetir [sair] tenta
  /// só a exclusão; até lá nenhuma sessão guardada é reaproveitada.
  limpezaIncompleta,
}

/// Nome de plataforma aceito por `POST /session/anonymous` (BC: `android`,
/// `ios`, `web`, `windows`, `macos`, `linux`, sem diferenciar maiúsculas).
/// `null` quando o sistema não existe no contrato (ex.: Fuchsia).
String? plataformaDoSistema() {
  if (kIsWeb) return 'WEB';
  return switch (defaultTargetPlatform) {
    TargetPlatform.android => 'ANDROID',
    TargetPlatform.iOS => 'IOS',
    TargetPlatform.macOS => 'MACOS',
    TargetPlatform.windows => 'WINDOWS',
    TargetPlatform.linux => 'LINUX',
    TargetPlatform.fuchsia => null,
  };
}

final Stopwatch _cronometroDoProcesso = Stopwatch()..start();

Duration _monotonicoPadrao() => _cronometroDoProcesso.elapsed;

/// Tokens recebidos e quanto tempo o access ainda vale, medido na recepção.
final class _Recebido {
  const _Recebido(this.tokens, this.vidaRestante);

  final SessaoTokens tokens;
  final Duration vidaRestante;
}

/// Estado em memória da sessão do dispositivo e o fluxo para obtê-la.
///
/// - O access token e a validade ficam só em memória.
/// - A validade NÃO depende do relógio do aparelho: ao receber os tokens
///   calcula-se a vida restante (`accessTokenExpiraEm` menos o `Date` da
///   resposta; sem `Date`, no máximo [kVidaPadraoAccess]) e soma-se ao relógio
///   monotônico local. Um `expira` que já passou segundo o servidor é resposta
///   inválida. A renovação proativa acontece no máximo uma vez a cada
///   [kIntervaloMinimoRenovacao].
/// - Criar sessão anônima e renovar são single-flight: chamadas concorrentes
///   esperam o mesmo voo, também dentro de [exclusivo].
/// - Na rotação o refresh novo é gravado no [SessionStore] ANTES de o voo
///   concluir. Se a gravação falhar, os tokens seguem em memória (inclusive o
///   refresh, para a próxima renovação não usar o antigo, já revogado) e a
///   falha é reportada sem dado sensível.
/// - [exclusivo] é um mutex reentrante para o vínculo Google: refresh e criação
///   de sessão esperam a trava, mas o código que a detém pode chamar a API
///   (e renovar) sem deadlock.
/// - [identidade] sobe a cada sessão nova (e, nas próximas tarefas, vínculo e
///   logout); a UI a usa para reiniciar a chave de idempotência.
/// - Só um 401 com o envelope `NAO_AUTENTICADO` no refresh descarta o refresh
///   guardado e cria sessão nova. Um 401 sem envelope (HTML, corpo vazio,
///   portal cativo) é falha transitória: mantém os tokens.
/// - Nenhuma falha fora de [ReparaFailure] sai daqui ([kFalhaInesperada]).
///
/// Nenhum `toString` expõe token, refresh ou `installationId` (AC-13).
///
/// Limitação conhecida: o item M4 da revisão de segurança de 2026-11-22 não
/// foi tratado nesta rodada e permanece como limitação aceita (ver o relatório
/// da revisão).
final class SessionManager {
  SessionManager({
    required this._api,
    required this._store,
    required this._relogio,
    this._plataforma = plataformaDoSistema,
    this._monotonico = _monotonicoPadrao,
    this._gerarId = gerarUuidV4,
    this._timeoutTrava = kTimeoutTrava,
    this._timeoutVoo = kTimeoutVoo,
    this._timeoutStore = kTimeoutStore,
    this._timeoutIdToken = kTimeoutIdToken,
    void Function(String descricao)? reportar,
  }) : _reportar = reportar ?? _reportarAoFlutter;

  final ApiClient _api;
  final SessionStore _store;
  final Relogio _relogio;
  final String? Function() _plataforma;
  final RelogioMonotonico _monotonico;
  final String Function() _gerarId;
  final Duration _timeoutTrava;
  final Duration _timeoutVoo;
  final Duration _timeoutStore;
  final Duration _timeoutIdToken;
  final void Function(String descricao) _reportar;

  static final Object _chaveExclusivo = Object();

  String? _access;
  // Instante (no relógio monotônico) em que o access deixa de valer, e
  // instante em que os tokens atuais foram recebidos.
  Duration? _accessValidoAte;
  Duration? _recebidoEm;
  // Só preenchido quando a gravação do refresh no store falhou.
  String? _refreshEmMemoria;
  String? _installationIdEmMemoria;
  int _identidade = 0;
  // Sobe a cada par de tokens aplicado (renovação ou sessão nova).
  int _geracao = 0;
  // Verdadeiro quando o logout não conseguiu apagar o refresh do store.
  bool _limpezaPendente = false;
  // A marca persistida de saída pendente já foi lida neste processo.
  bool _saidaPendenteVerificada = false;
  // Se o servidor confirmou a revogação no logout cuja limpeza ficou pendente.
  bool? _servidorConfirmouSaida;
  // Só `true`, e só quando a gravação da flag "vinculada" falhou depois de um
  // vínculo: a UI não pode afirmar "anônima" numa sessão vinculada.
  bool? _vinculadaEmMemoria;
  Completer<String>? _voo;
  Completer<String>? _vooInterno;
  Future<ResultadoVinculoGoogle>? _vinculoEmAndamento;
  Future<void> _fila = Future<void>.value();

  /// Contador que sobe em sessão nova, vínculo e logout.
  int get identidade => _identidade;

  /// Access token em uso agora (`null` antes da primeira sessão). Serve para o
  /// `AuthenticatedClient` saber se um 401 veio de um token que já foi trocado.
  String? get accessAtual => _access;

  /// Devolve um access token válido por mais de [kMargemRenovacao]; renova ou
  /// cria a sessão anônima (single-flight) quando preciso.
  Future<String> token() => _curar(() async {
    if (_valido(null)) return _access!;
    return _garantir(null);
  });

  /// Chamado quando uma requisição feita com [accessRejeitado] recebeu 401.
  ///
  /// Se o access atual já é outro, devolve-o sem renovar (AC-10). Senão renova
  /// uma única vez para todos os chamadores concorrentes (AC-9). Nunca faz uma
  /// segunda rotação se o voo que acabou de rodar já renovou (mesmo que o
  /// servidor tenha devolvido o mesmo access).
  Future<String> renovarAposRejeicao(String accessRejeitado) =>
      _curar(() async {
        final geracaoAntes = _geracao;
        var novo = await _garantir(accessRejeitado);
        if (novo == accessRejeitado && _geracao == geracaoAntes) {
          // Entrou num voo que não distinguia este token: força uma vez mais.
          novo = await _garantir(accessRejeitado);
        }
        return novo;
      });

  /// Executa [acao] com exclusão mútua. Refresh e criação de sessão de outros
  /// chamadores esperam; chamadas feitas dentro de [acao] não (reentrância) e
  /// continuam single-flight entre si.
  ///
  /// A espera pela trava tem limite ([kTimeoutTrava]): estourou, falha com
  /// [kFalhaTempoEsgotado] sem executar [acao]. A própria [acao] NÃO tem
  /// timeout aqui e deve se limitar sozinha. Ela também não pode deixar
  /// trabalho pendente depois de terminar (futuros sem `await`): a trava é
  /// liberada no fim da [acao] e esse trabalho rodaria fora dela.
  Future<T> exclusivo<T>(Future<T> Function() acao) async {
    if (Zone.current[_chaveExclusivo] == this) return acao();
    final anterior = _fila;
    final liberar = Completer<void>();
    _fila = liberar.future;
    try {
      await anterior.timeout(_timeoutTrava);
    } on TimeoutException {
      // Quem detém a trava ainda não terminou: a fila só avança depois dele.
      unawaited(anterior.whenComplete(liberar.complete));
      throw kFalhaTempoEsgotado;
    }
    try {
      return await Zone.current
          .fork(zoneValues: {_chaveExclusivo: this})
          .run(acao);
    } finally {
      liberar.complete();
    }
  }

  /// Se o aparelho guarda uma sessão vinculada a uma conta (`true`), anônima
  /// (`false`) ou `null` quando o store não pôde ser lido (quem chama decide).
  Future<bool?> vinculada() async {
    final emMemoria = _vinculadaEmMemoria;
    if (emMemoria != null) return emMemoria;
    try {
      return await _io(_store.lerVinculada);
    } on Object {
      _reportar('Falha ao ler o estado de vínculo da sessão.');
      return null;
    }
  }

  /// Logout: `POST /session/logout` e limpeza da sessão local.
  ///
  /// Roda sob [exclusivo] (nenhum refresh concorrente). Os tokens em memória
  /// são descartados e [identidade] sobe MESMO quando a chamada ao servidor ou
  /// a exclusão no store falham; o `installationId` fica. A próxima chamada
  /// autenticada cria uma sessão anônima nova. Se o store não apagou o refresh,
  /// o resultado é [ResultadoSaida.limpezaIncompleta]: repetir [sair] (ou
  /// qualquer tentativa de obter sessão) repete só a exclusão e nunca reutiliza
  /// o refresh que ficou.
  Future<ResultadoSaida> sair() => _curar(() => exclusivo(_sairComTrava));

  Future<ResultadoSaida> _sairComTrava() async {
    // Uma leitura que falha aqui não impede a saída: ela vai gravar a marca e
    // limpar de qualquer jeito.
    try {
      await _verificarSaidaPendente();
    } on ReparaFailure {
      // ignorado de propósito
    }
    final bool servidorConfirmou;
    if (_limpezaPendente) {
      // Repetição: só a exclusão. Lembra se o servidor confirmou na primeira
      // vez (L1); sem essa memória (app reiniciado) não afirma que confirmou.
      servidorConfirmou = _servidorConfirmouSaida ?? false;
    } else {
      // Marca ANTES de revogar: se o app morrer ou a exclusão falhar, o
      // refresh guardado não volta a ser usado. Se o store nem aceita esta
      // escrita, a limitação é a documentada em [SessionStore].
      await _guardar(() => _store.gravarSaidaPendente(pendente: true));
      servidorConfirmou = await _revogarNoServidor();
      _servidorConfirmouSaida = servidorConfirmou;
    }
    _esquecerTokens();
    final limpou = await _limparArmazenamento();
    _limpezaPendente = !limpou;
    if (!limpou) return ResultadoSaida.limpezaIncompleta;
    _servidorConfirmouSaida = null;
    return servidorConfirmou
        ? ResultadoSaida.concluida
        : ResultadoSaida.servidorNaoConfirmou;
  }

  /// Vincula a sessão a uma conta Google (`POST /session/google/nonce`, o ID
  /// token de [gateway], `POST /session/google`).
  ///
  /// Single-flight: chamadas concorrentes esperam o mesmo voo (e o mesmo
  /// resultado). Cada tentativa pede um nonce NOVO e o usa uma vez.
  ///
  /// A trava [exclusivo] cobre as duas fases de rede (nonce; vínculo), mas NÃO a
  /// tela do Google: ela depende da pessoa e travaria toda requisição do app
  /// por mais que [kTimeoutTrava]. Um refresh entre as fases é inofensivo (o
  /// nonce vale para a sessão, que o refresh mantém); logout ou sessão nova
  /// mudam [identidade] e abortam a tentativa antes de enviar o ID token.
  ///
  /// Em 200 os DOIS tokens são trocados de uma vez: o refresh novo é gravado no
  /// store antes de a trava ser liberada, a flag "vinculada" vai a `true` e
  /// [identidade] sobe (a chave de idempotência gira). O refresh e o access
  /// antigos morrem no servidor.
  ///
  /// Falhas (todas [ReparaFailure], texto do app):
  /// - 401 `TOKEN_GOOGLE_INVALIDO`: a sessão está intacta; nada é renovado nem
  ///   recriado, e quem chama pode tentar de novo (nonce novo).
  /// - 401 `NAO_AUTENTICADO`: UMA renovação com o refresh guardado e UMA nova
  ///   tentativa. Se o refresh também for recusado, falha sem criar sessão
  ///   anônima (isso desfaria o vínculo).
  /// - 409, 400, 413, 415, 429 (sem repetir; [ReparaFailure.retryAfter]) e 503
  ///   não repetem nada.
  ///
  /// Cancelar a tela do Google devolve [VinculoGoogleCancelado] sem mudar
  /// estado. Nonce e ID token nunca são guardados, logados nem ecoados.
  Future<ResultadoVinculoGoogle> vincularGoogle(GoogleIdTokenGateway gateway) {
    final atual = _vinculoEmAndamento;
    if (atual != null) return atual;
    final voo = _curar(() => _vincularGoogle(gateway))
        .whenComplete(() => _vinculoEmAndamento = null);
    _vinculoEmAndamento = voo;
    return voo;
  }

  Future<ResultadoVinculoGoogle> _vincularGoogle(
    GoogleIdTokenGateway gateway,
  ) async {
    final preparo = await exclusivo(_prepararVinculo);
    final ResultadoIdToken obtido;
    try {
      obtido = await gateway
          .obterIdToken(nonce: preparo.nonce)
          .timeout(_timeoutIdToken, onTimeout: () => const IdTokenFalhou());
    } on Object catch (erro) {
      // A causa pode carregar o ID token ou dados da conta: nunca é repassada.
      if (erro is Error) _reportar('Erro inesperado no adaptador do Google.');
      throw kFalhaLoginGoogleFalhou;
    }
    switch (obtido) {
      case IdTokenCancelado():
        return const VinculoGoogleCancelado();
      case IdTokenIndisponivel():
        throw kFalhaLoginGoogleIndisponivel;
      case IdTokenFalhou():
        throw kFalhaLoginGoogleFalhou;
      case IdTokenObtido(:final idToken):
        // Acima do limite do servidor o envio nem é tentado.
        if (idToken.isEmpty || idToken.length > kIdTokenMaxCaracteres) {
          throw kFalhaLoginGoogleFalhou;
        }
        return exclusivo(() => _concluirVinculo(idToken, preparo.identidade));
    }
  }

  Future<({String nonce, int identidade})> _prepararVinculo() async {
    final resposta = await _comUmaRenovacao(
      (access) => _postarComBearer(kRotaGoogleNonce, access),
    );
    final json = resposta.json;
    final nonce = json is Map<String, Object?> ? json['nonce'] : null;
    if (nonce is! String || nonce.isEmpty || nonce.length > 512) {
      throw kFalhaRespostaInvalida;
    }
    return (nonce: nonce, identidade: _identidade);
  }

  Future<ResultadoVinculoGoogle> _concluirVinculo(
    String idToken,
    int identidadeDoNonce,
  ) async {
    final resposta = await _comUmaRenovacao(
      identidadeEsperada: identidadeDoNonce,
      (access) async {
        // Logout ou sessão nova durante a tela do Google: o nonce era de outra
        // sessão e o ID token não deve ser enviado.
        if (_identidade != identidadeDoNonce) throw kFalhaSessaoInvalida;
        // O refresh ATUAL (pode ter girado numa renovação desde a fase anterior).
        final refresh = _refreshEmMemoria ?? await _lerRefreshDoStore();
        if (refresh == null) throw kFalhaSessaoInvalida;
        // O servidor recusa acima do limite: nem envia.
        if (refresh.length > kRefreshMaxNoVinculo) throw kFalhaSessaoInvalida;
        return _postarComBearer(
          kRotaGoogle,
          access,
          corpo: {'idToken': idToken, 'refreshToken': refresh},
        );
      },
    );
    final json = resposta.json;
    final SessaoTokens tokens;
    try {
      tokens = SessaoTokens.deJson(json);
    } on ReparaFailure {
      // O servidor já consumiu o refresh antigo: sem os tokens novos a sessão
      // local não serve mais. Descarta e avisa; a próxima tentativa cria outra.
      await _marcarSessaoMorta();
      throw kFalhaVinculoTalvezConcluido;
    }
    Duration vida;
    try {
      vida = _vidaRestante(tokens.accessExpiraEm, resposta.dataServidor);
    } on ReparaFailure {
      // Grava o refresh novo (em [_aplicar]) e deixa o access vivo por pouco
      // tempo, em vez de perder a única cópia do refresh.
      vida = kVidaAccessVinculoInvalido;
    }
    final recebido = _Recebido(tokens, vida);
    await _aplicar(recebido, vinculada: true, novaIdentidade: true);
    final usuario = json is Map<String, Object?> ? json['usuario'] : null;
    final nome = usuario is Map<String, Object?> ? usuario['nome'] : null;
    final email = usuario is Map<String, Object?> ? usuario['email'] : null;
    return VinculoGoogleConcluido(
      nome: nome is String ? nome : '',
      email: email is String ? email : '',
    );
  }

  /// Executa [chamada] com o access atual. Um 401 `NAO_AUTENTICADO` renova UMA
  /// vez com o refresh guardado e repete UMA vez; o segundo vira
  /// [kFalhaSessaoInvalida]. Nunca cria sessão anônima.
  ///
  /// Com [identidadeEsperada], uma identidade diferente (logout ou sessão nova)
  /// aborta ANTES de [token], que criaria uma sessão anônima.
  Future<RespostaApi> _comUmaRenovacao(
    Future<RespostaApi> Function(String access) chamada, {
    int? identidadeEsperada,
  }) async {
    if (identidadeEsperada != null && _identidade != identidadeEsperada) {
      throw kFalhaSessaoInvalida;
    }
    final access = await token();
    try {
      return await chamada(access);
    } on _SessaoNaoReconhecida {
      final novo = await _renovarSemCriar();
      try {
        return await chamada(novo);
      } on _SessaoNaoReconhecida {
        throw kFalhaSessaoInvalida;
      }
    }
  }

  /// Renova com o refresh em uso. Se não há refresh ou ele é recusado, a sessão
  /// do aparelho morreu: falha (repetível) e NÃO cria sessão anônima.
  Future<String> _renovarSemCriar() async {
    final refresh = _refreshEmMemoria ?? await _lerRefreshDoStore();
    if (refresh == null) throw kFalhaSessaoInvalida;
    final recebido = await _renovar(refresh)
        .timeout(_timeoutVoo, onTimeout: () => throw kFalhaTempoEsgotado);
    if (recebido == null) {
      // Refresh recusado (401 NAO_AUTENTICADO): o vínculo pode ter sido
      // concluído e a resposta se perdido. A sessão local está morta: descarta
      // os tokens e o refresh guardado para a próxima chamada criar uma sessão
      // anônima nova (sem laço: nada é repetido aqui).
      await _marcarSessaoMorta();
      throw kFalhaVinculoTalvezConcluido;
    }
    await _aplicar(recebido, novaIdentidade: false);
    return recebido.tokens.accessToken;
  }

  /// Descarta a sessão local morta (tokens em memória, refresh em memória e no
  /// store) e sobe [identidade]. Não usa a marca de saída pendente (só do
  /// logout). O `installationId` fica.
  Future<void> _marcarSessaoMorta() async {
    _esquecerTokens();
    await _guardar(_store.limparSessao);
  }

  /// POST autenticado das rotas Google. Um 401 `NAO_AUTENTICADO` sobe como
  /// [_SessaoNaoReconhecida]; `TOKEN_GOOGLE_INVALIDO` e as demais falhas saem
  /// como [ReparaFailure] sem renovar nada.
  Future<RespostaApi> _postarComBearer(
    String rota,
    String access, {
    Map<String, Object>? corpo,
  }) async {
    ApiErro? erroHttp;
    try {
      return await _api.requisitar(
        'POST',
        rota,
        corpo: corpo,
        headers: {'authorization': 'Bearer $access'},
        contexto: ContextoFalha.conta,
        aoErroHttp: (erro) => erroHttp = erro,
      );
    } on ReparaFailure {
      final erro = erroHttp;
      if (erro != null &&
          erro.status == 401 &&
          erro.internalCode == 'NAO_AUTENTICADO') {
        throw const _SessaoNaoReconhecida();
      }
      rethrow;
    }
  }

  /// Apaga a sessão guardada e só então a marca de saída pendente.
  Future<bool> _limparArmazenamento() async {
    if (!await _guardar(_store.limparSessao)) return false;
    return _guardar(() => _store.gravarSaidaPendente(pendente: false));
  }

  /// Lê a marca de saída pendente uma vez por processo. Falha na leitura
  /// (repetível) não pode ser tratada como "sem marca".
  Future<void> _verificarSaidaPendente() async {
    if (_saidaPendenteVerificada) return;
    try {
      if (await _io(_store.lerSaidaPendente)) _limpezaPendente = true;
      _saidaPendenteVerificada = true;
    } on Object {
      _reportar('Falha ao ler a marca de saída pendente.');
      throw kFalhaLeituraDaSessao;
    }
  }

  /// `true` quando não havia sessão a revogar, quando o servidor devolveu 204
  /// ou quando recusou o bearer com 401 `NAO_AUTENTICADO` (a sessão já não vale
  /// lá). Nunca cria sessão anônima (M1): usa só o access em memória ou uma
  /// renovação com o refresh guardado.
  Future<bool> _revogarNoServidor() async {
    final String access;
    try {
      final obtido = await _acessoParaSaida();
      // Nada a revogar: sem sessão, ou refresh já recusado pelo servidor.
      if (obtido == null) return true;
      access = obtido;
    } on ReparaFailure {
      return false;
    }
    ApiErro? erroHttp;
    try {
      await _api.requisitar(
        'POST',
        kRotaSessaoLogout,
        headers: {'authorization': 'Bearer $access'},
        contexto: ContextoFalha.conta,
        aoErroHttp: (erro) => erroHttp = erro,
      );
      return true;
    } on ReparaFailure {
      final erro = erroHttp;
      return erro != null &&
          erro.status == 401 &&
          erro.internalCode == 'NAO_AUTENTICADO';
    }
  }

  /// Access para o logout, ou `null` quando não há o que revogar. Só renova com
  /// o refresh; se ele for recusado (401 `NAO_AUTENTICADO`) a sessão já não
  /// existe e nada é criado.
  Future<String?> _acessoParaSaida() async {
    if (_valido(null)) return _access;
    final refresh = _refreshEmMemoria ?? await _lerRefreshDoStore();
    if (refresh == null) return null;
    final recebido = await _renovar(refresh)
        .timeout(_timeoutVoo, onTimeout: () => throw kFalhaTempoEsgotado);
    if (recebido == null) return null;
    await _aplicar(recebido, novaIdentidade: false);
    return recebido.tokens.accessToken;
  }

  void _esquecerTokens() {
    _access = null;
    _accessValidoAte = null;
    _recebidoEm = null;
    _refreshEmMemoria = null;
    _vinculadaEmMemoria = null;
    _geracao++;
    _identidade++;
  }

  bool _valido(String? rejeitado) {
    final access = _access;
    final validoAte = _accessValidoAte;
    final recebidoEm = _recebidoEm;
    if (access == null || validoAte == null || recebidoEm == null) return false;
    if (rejeitado != null) return access != rejeitado;
    final agora = _monotonico();
    if (validoAte - agora > kMargemRenovacao) return true;
    // Perto de expirar: renova, mas nunca mais de uma vez por intervalo.
    return agora - recebidoEm < kIntervaloMinimoRenovacao;
  }

  Future<String> _garantir(String? rejeitado) {
    if (Zone.current[_chaveExclusivo] == this) {
      // A trava já é nossa: sem o voo externo (evita deadlock com um voo de
      // fora que espera a trava), mas com um voo interno próprio para que duas
      // chamadas concorrentes da mesma ação não enviem o mesmo refresh.
      final atual = _vooInterno;
      if (atual != null) return atual.future;
      final voo = Completer<String>();
      _vooInterno = voo;
      _conduzir(voo, () => _trabalhar(rejeitado), () => _vooInterno = null);
      return voo.future;
    }
    final atual = _voo;
    if (atual != null) return atual.future;
    final voo = Completer<String>();
    _voo = voo;
    _conduzir(
      voo,
      () => exclusivo(() => _trabalhar(rejeitado)),
      () => _voo = null,
    );
    return voo.future;
  }

  void _conduzir(
    Completer<String> voo,
    Future<String> Function() trabalho,
    void Function() limpar,
  ) {
    unawaited(() async {
      try {
        final access = await trabalho();
        limpar();
        voo.complete(access);
      } on Object catch (erro, pilha) {
        limpar();
        voo.completeError(erro, pilha);
      }
    }());
  }

  /// Corpo de um voo, já com a trava: com tempo limite e sem exceção que não
  /// seja [ReparaFailure]. Se o tempo estourar, o trabalho de fundo ainda é
  /// limitado pelos timeouts do HTTP e do store.
  Future<String> _trabalhar(String? rejeitado) => _curar(
    () =>
        _obterSeNecessario(rejeitado)
            .timeout(_timeoutVoo, onTimeout: () => throw kFalhaTempoEsgotado),
  );

  Future<String> _obterSeNecessario(String? rejeitado) async {
    // Depois de esperar a trava outro chamador pode já ter resolvido.
    if (_valido(rejeitado)) return _access!;
    await _verificarSaidaPendente();
    if (_limpezaPendente) {
      // Logout incompleto (nesta execução ou numa anterior, pela marca no
      // store): o refresh que ficou não pode voltar a ser usado. Sem apagá-lo,
      // nenhuma sessão é obtida.
      if (!await _limparArmazenamento()) throw kFalhaLeituraDaSessao;
      _servidorConfirmouSaida = null;
      _limpezaPendente = false;
    }
    final refresh = _refreshEmMemoria ?? await _lerRefreshDoStore();
    if (refresh != null) {
      final recebido = await _renovar(refresh);
      if (recebido != null) {
        await _aplicar(recebido, novaIdentidade: false);
        return recebido.tokens.accessToken;
      }
      // Refresh recusado (401 NAO_AUTENTICADO): descarta o guardado e começa
      // de novo.
      _refreshEmMemoria = null;
      await _guardar(_store.limparSessao);
    }
    final recebido = await _criarAnonima();
    await _aplicar(recebido, vinculada: false, novaIdentidade: true);
    return recebido.tokens.accessToken;
  }

  /// `null` só quando o servidor recusou o refresh com 401 e o envelope
  /// `NAO_AUTENTICADO`. Qualquer outra falha (429, 503, 5xx, timeout, rede, e
  /// um 401 sem envelope, como o de um portal cativo) sobe e mantém os tokens
  /// (AC-11).
  Future<_Recebido?> _renovar(String refresh) async {
    ApiErro? erroHttp;
    try {
      return await _postarSessao(kRotaSessaoRefresh, {
        'refreshToken': refresh,
      }, (erro) => erroHttp = erro);
    } on ReparaFailure {
      final erro = erroHttp;
      if (erro != null) {
        if (erro.status == 401 && erro.internalCode == 'NAO_AUTENTICADO') {
          return null;
        }
        if (erro.status == 401) throw kFalhaInesperada;
      }
      rethrow;
    }
  }

  Future<_Recebido> _criarAnonima() async {
    final plataforma = _plataforma();
    if (plataforma == null) {
      throw const ReparaFailure.desconhecida(
        message: 'Este sistema não é suportado pelo serviço.',
      );
    }
    final installationId = await _installationId();
    return _postarSessao(kRotaSessaoAnonima, {
      'installationId': installationId,
      'plataforma': plataforma,
    }, null);
  }

  /// POST sem `Authorization`: as duas rotas públicas nunca levam bearer.
  Future<_Recebido> _postarSessao(
    String rota,
    Map<String, Object> corpo,
    void Function(ApiErro erro)? aoErroHttp,
  ) async {
    final resposta = await _api.requisitar(
      'POST',
      rota,
      corpo: corpo,
      contexto: ContextoFalha.conta,
      aoErroHttp: aoErroHttp,
    );
    final tokens = SessaoTokens.deJson(resposta.json);
    return _Recebido(
      tokens,
      _vidaRestante(tokens.accessExpiraEm, resposta.dataServidor),
    );
  }

  /// Quanto tempo o access ainda vale na recepção, sem confiar no relógio do
  /// aparelho quando o servidor informou o seu horário.
  Duration _vidaRestante(DateTime expiraEm, DateTime? horarioDoServidor) {
    if (horarioDoServidor != null) {
      final restante = expiraEm.difference(horarioDoServidor);
      if (restante <= Duration.zero) throw kFalhaRespostaInvalida;
      return restante > kVidaMaximaAccess ? kVidaMaximaAccess : restante;
    }
    // Sem `Date`: nunca mais que o ciclo padrão. O relógio do aparelho só pode
    // ENCURTAR a estimativa (e a renovação proativa é limitada em frequência).
    final pelaHoraLocal = expiraEm.difference(_relogio());
    final limitada = pelaHoraLocal > kVidaPadraoAccess
        ? kVidaPadraoAccess
        : pelaHoraLocal;
    return limitada < Duration.zero ? Duration.zero : limitada;
  }

  Future<String> _installationId() async {
    final emMemoria = _installationIdEmMemoria;
    if (emMemoria != null) return emMemoria;
    String? guardado;
    var leituraConfirmada = true;
    try {
      guardado = await _io(_store.lerInstallationId);
    } on Object {
      leituraConfirmada = false;
      _reportar('Falha ao ler o identificador da instalação.');
    }
    if (guardado != null && guardado.isNotEmpty) {
      _installationIdEmMemoria = guardado;
      return guardado;
    }
    final String novo;
    try {
      novo = _gerarId();
    } on Object {
      // Random.secure() pode falhar sem fonte de entropia do sistema.
      _reportar('Falha ao gerar o identificador da instalação.');
      throw kFalhaInesperada;
    }
    _installationIdEmMemoria = novo;
    // Só grava quando o store confirmou que não há id: uma leitura que falhou
    // não pode ser tratada como "vazio" (apagaria o id de um aparelho já
    // registrado). Sem confirmação o id vale só neste processo.
    if (leituraConfirmada) {
      await _guardar(() => _store.gravarInstallationId(novo));
    }
    return novo;
  }

  Future<String?> _lerRefreshDoStore() async {
    try {
      final valor = await _io(_store.lerRefreshToken);
      return (valor == null || valor.isEmpty) ? null : valor;
    } on Object {
      // Uma leitura que falhou não é "vazio": criar sessão nova agora
      // sobrescreveria um refresh (talvez vinculado) que ainda está guardado.
      // Nada é criado nem gravado; quem chamou pode tentar de novo.
      _reportar('Falha ao ler a sessão guardada.');
      throw kFalhaLeituraDaSessao;
    }
  }

  /// Grava o refresh no store ANTES de publicar o access em memória, e só
  /// então o voo é concluído pelo chamador.
  Future<void> _aplicar(
    _Recebido recebido, {
    required bool novaIdentidade,
    bool? vinculada,
  }) async {
    final tokens = recebido.tokens;
    final gravou = await _guardar(
      () => _store.gravarRefreshToken(tokens.refreshToken),
    );
    _refreshEmMemoria = gravou ? null : tokens.refreshToken;
    if (vinculada != null) {
      final gravouFlag = await _guardar(
        () => _store.gravarVinculada(vinculada: vinculada),
      );
      // Flag não gravada depois de um vínculo: lembra em memória para a UI não
      // afirmar "anônima".
      _vinculadaEmMemoria = (!gravouFlag && vinculada) ? true : null;
    }
    final agora = _monotonico();
    _access = tokens.accessToken;
    _accessValidoAte = agora + recebido.vidaRestante;
    _recebidoEm = agora;
    _geracao++;
    if (novaIdentidade) _identidade++;
  }

  /// Executa uma escrita no store; falha (ou timeout) vira um aviso sanitizado.
  Future<bool> _guardar(Future<void> Function() escrita) async {
    try {
      await _io(escrita);
      return true;
    } on Object {
      // A exceção original pode carregar o valor: nunca é repassada.
      _reportar('Falha ao gravar a sessão no armazenamento do aparelho.');
      return false;
    }
  }

  Future<T> _io<T>(Future<T> Function() operacao) =>
      operacao().timeout(_timeoutStore);

  /// Garante que só [ReparaFailure] sai: qualquer outra exceção vira
  /// [kFalhaInesperada] (a causa pode ter URI, token ou coordenadas). Um
  /// `Error` é erro de programação e é reportado com texto fixo.
  Future<T> _curar<T>(Future<T> Function() corpo) async {
    try {
      return await corpo();
    } on ReparaFailure {
      rethrow;
    } on Object catch (erro) {
      if (erro is Error) _reportar('Erro inesperado na camada de sessão.');
      throw kFalhaInesperada;
    }
  }

  static void _reportarAoFlutter(String descricao) {
    FlutterError.reportError(
      FlutterErrorDetails(exception: descricao, library: 'repara sessão'),
    );
  }

  @override
  String toString() => 'SessionManager(identidade: $_identidade)';
}
