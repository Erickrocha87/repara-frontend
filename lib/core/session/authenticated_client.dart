import 'package:http/http.dart' as http;
import 'package:repara/core/api/api_client.dart';
import 'package:repara/core/api/api_erro.dart';
import 'package:repara/core/api/falha_de_api.dart';
import 'package:repara/core/session/session_manager.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';

/// Fábrica de requisição: recebe o gatilho de aborto e devolve uma requisição
/// NOVA a cada chamada (um multipart não pode ser reenviado depois de enviado).
typedef FabricaDeRequisicao = http.BaseRequest Function(Future<void> abortar);

/// Sinaliza, só dentro deste arquivo, um 401 que pede nova sessão.
final class _NaoAutenticado implements Exception {
  const _NaoAutenticado();
}

/// Cliente que anexa o bearer e aplica as regras de 401 (AC-7, AC-9 a AC-12).
///
/// - Toda rota leva `Authorization: Bearer <access>`, exceto
///   `POST /session/anonymous` e `POST /session/refresh`, que nunca levam e
///   passam direto, sem regra de 401.
/// - Só um 401 com o envelope `NAO_AUTENTICADO` dispara renovação, e a
///   chamada é repetida UMA vez com o token novo. Um segundo 401 vira
///   `sessaoInvalida`: não há laço. Um 401 sem envelope (HTML, corpo vazio,
///   portal cativo) não renova nada.
/// - 401 `TOKEN_GOOGLE_INVALIDO`, 503 e demais falhas não renovam nada.
/// - Uma chamada feita com um access que já foi trocado é repetida com o
///   atual, sem novo refresh.
/// - O bearer só é anexado a requisições cujo esquema, host e porta são os da
///   base configurada; qualquer outra URL falha sem ser enviada.
final class AuthenticatedClient {
  AuthenticatedClient({required this._api, required this._sessao});

  final ApiClient _api;
  final SessionManager _sessao;

  /// URI de [path] sob a base configurada, para quem monta a própria
  /// requisição (multipart) e a entrega a [enviar].
  Uri uri(String path) => _api.uri(path);

  /// Envia a requisição criada por [fabrica] (chamada a cada tentativa).
  ///
  /// [rotaPublica] diz explicitamente se a requisição vai para uma das duas
  /// rotas públicas de sessão (sem bearer). Quando `null` (padrão, compatível
  /// com quem já chamava), a fábrica é chamada uma vez a mais só para ler
  /// método e path.
  Future<RespostaApi> enviar(
    FabricaDeRequisicao fabrica, {
    required ContextoFalha contexto,
    Duration? timeout,
    bool? rotaPublica,
  }) async {
    if (rotaPublica ?? _sondarRotaPublica(fabrica)) {
      return _api.enviarAbortavel(
        fabrica,
        contexto: contexto,
        timeout: timeout,
      );
    }
    final access = await _sessao.token();
    try {
      return await _tentar(fabrica, access, contexto, timeout);
    } on _NaoAutenticado {
      final novo = await _sessao.renovarAposRejeicao(access);
      try {
        return await _tentar(fabrica, novo, contexto, timeout);
      } on _NaoAutenticado {
        throw falhaDeApi(
          const ApiErro(status: 401, internalCode: 'NAO_AUTENTICADO'),
          contexto: contexto,
        );
      }
    }
  }

  /// Requisição JSON. [corpo] vira `jsonEncode`; ver [ApiClient.requisitar].
  Future<RespostaApi> requisitar(
    String metodo,
    String path, {
    Object? corpo,
    Map<String, Object>? query,
    Map<String, String>? headers,
    ContextoFalha contexto = ContextoFalha.leitura,
    Duration? timeout,
  }) async {
    final bool rotaPublica;
    try {
      rotaPublica = _ehRotaPublica(metodo, _api.uri(path).path);
    } on Object {
      // A URI com path inválido pode carregar texto sensível na mensagem.
      throw kFalhaInesperada;
    }
    return enviar(
      (abortar) => _api.requisicaoJson(
        metodo,
        path,
        abortar: abortar,
        corpo: corpo,
        query: query,
        headers: headers,
      ),
      contexto: contexto,
      timeout: timeout ?? _api.timeoutLeitura,
      rotaPublica: rotaPublica,
    );
  }

  Future<RespostaApi> get(
    String path, {
    Map<String, Object>? query,
    Map<String, String>? headers,
    ContextoFalha contexto = ContextoFalha.leitura,
  }) => requisitar(
    'GET',
    path,
    query: query,
    headers: headers,
    contexto: contexto,
  );

  Future<RespostaApi> post(
    String path, {
    Object? corpo,
    Map<String, Object>? query,
    Map<String, String>? headers,
    ContextoFalha contexto = ContextoFalha.leitura,
  }) => requisitar(
    'POST',
    path,
    corpo: corpo,
    query: query,
    headers: headers,
    contexto: contexto,
  );

  Future<RespostaApi> _tentar(
    FabricaDeRequisicao fabrica,
    String access,
    ContextoFalha contexto,
    Duration? timeout,
  ) async {
    ApiErro? erroHttp;
    try {
      return await _api.enviarAbortavel(
        (abortar) {
          final requisicao = fabrica(abortar);
          if (!_mesmaOrigem(requisicao.url)) throw kFalhaInesperada;
          requisicao.headers['authorization'] = 'Bearer $access';
          return requisicao;
        },
        contexto: contexto,
        timeout: timeout,
        aoErroHttp: (erro) => erroHttp = erro,
      );
    } on ReparaFailure {
      final erro = erroHttp;
      if (erro != null && _pedeNovaSessao(erro)) throw const _NaoAutenticado();
      rethrow;
    }
  }

  /// Só o envelope `NAO_AUTENTICADO` conta: um 401 sem envelope pode vir de um
  /// portal cativo ou de um intermediário e não prova que o token expirou.
  static bool _pedeNovaSessao(ApiErro erro) =>
      erro.status == 401 && erro.internalCode == 'NAO_AUTENTICADO';

  /// O bearer nunca vai para fora da API configurada.
  bool _mesmaOrigem(Uri url) {
    final base = _api.uri('/');
    return url.scheme == base.scheme &&
        url.host == base.host &&
        url.port == base.port;
  }

  /// Monta a requisição só para ler método e path. Qualquer exceção da fábrica
  /// pode trazer URI ou coordenadas na mensagem: sai como falha sanitizada.
  bool _sondarRotaPublica(FabricaDeRequisicao fabrica) {
    try {
      final requisicao = fabrica(Future<void>.value());
      return _ehRotaPublica(requisicao.method, requisicao.url.path);
    } on ReparaFailure {
      rethrow;
    } on Object {
      throw kFalhaInesperada;
    }
  }

  bool _ehRotaPublica(String metodo, String path) {
    if (metodo.toUpperCase() != 'POST') return false;
    return path == _api.uri(kRotaSessaoAnonima).path ||
        path == _api.uri(kRotaSessaoRefresh).path;
  }

  @override
  String toString() => 'AuthenticatedClient(...)';
}
