import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpDate, IOException;
import 'dart:typed_data' show BytesBuilder;

import 'package:flutter/foundation.dart' show FlutterError, FlutterErrorDetails;
import 'package:http/http.dart' as http;
import 'package:repara/core/api/api_config.dart';
import 'package:repara/core/api/api_erro.dart';
import 'package:repara/core/api/falha_de_api.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';

const ReparaFailure _falhaInesperada = ReparaFailure.desconhecida(
  message: 'Algo deu errado. Tente novamente.',
);

/// Falha sanitizada fixa para qualquer erro inesperado da camada HTTP.
const ReparaFailure kFalhaInesperada = _falhaInesperada;

/// Texto fixo reportado ao framework no lugar da causa original (que pode
/// carregar URI, coordenadas ou token).
const String kDescricaoErroInesperado =
    'Erro inesperado na camada HTTP (detalhes omitidos por privacidade).';

/// Tamanho máximo do corpo de uma resposta (JSON ou erro): 1 MiB. O que passar
/// disso vira [kFalhaRespostaInvalida], sem ser lido até o fim.
const int kLimiteCorpoBytes = 1024 * 1024;

/// Resposta de sucesso (2xx) já lida.
///
/// [json] é o corpo decodificado (`null` com corpo vazio, ex.: 204).
/// [idempotencyReplayed] é `true` quando o servidor devolveu a resposta
/// guardada de um envio repetido com a mesma `Idempotency-Key`.
/// Nada daqui entra em `toString`: o corpo pode ter dados pessoais.
final class RespostaApi {
  const RespostaApi({
    required this.status,
    this.json,
    this.idempotencyReplayed = false,
    this.dataServidor,
  });

  final int status;
  final Object? json;
  final bool idempotencyReplayed;

  /// Horário do servidor (cabeçalho `Date`, em UTC), quando presente e válido.
  /// Serve de referência de tempo imune ao relógio do aparelho.
  final DateTime? dataServidor;

  @override
  String toString() =>
      'RespostaApi(status: $status, replayed: $idempotencyReplayed)';
}

/// Cliente HTTP base do app: URI, JSON, timeouts e tradução de erros.
///
/// Todas as falhas saem como [ReparaFailure]. Exceções de rede NUNCA são
/// repassadas: a `ClientException` do `http` traz a URI (com o bbox do mapa) e
/// qualquer erro propagado poderia vazar coordenadas, query, token ou código.
/// Não há nova tentativa automática aqui; autenticação e a nova tentativa
/// única após 401 pertencem à camada de sessão.
///
/// Redirecionamentos nunca são seguidos (`followRedirects = false`): um 3xx
/// reenviaria o corpo, os cabeçalhos e o bearer a outro destino. Um 3xx vira
/// falha `desconhecida` curada. O corpo da resposta é limitado a
/// [kLimiteCorpoBytes] (conferido pelo `content-length` e durante a leitura).
final class ApiClient {
  ApiClient({
    required this._client,
    required this._config,
    this._limiteCorpoBytes = kLimiteCorpoBytes,
  });

  final http.Client _client;
  final ApiConfig _config;
  final int _limiteCorpoBytes;

  /// Timeout padrão de leitura e sessão.
  Duration get timeoutLeitura => _config.timeoutLeitura;

  /// URI de [path] sob a base configurada (para montar requisições multipart).
  Uri uri(String path, {Map<String, Object>? query}) =>
      _config.resolver(path, query: query);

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

  /// Requisição JSON. [corpo] (se houver) é serializado com `jsonEncode`.
  /// [headers] extras prevalecem sobre os padrões.
  Future<RespostaApi> requisitar(
    String metodo,
    String path, {
    Object? corpo,
    Map<String, Object>? query,
    Map<String, String>? headers,
    ContextoFalha contexto = ContextoFalha.leitura,
    Duration? timeout,
    void Function(ApiErro erro)? aoErroHttp,
  }) {
    return enviarAbortavel(
      (abortar) => requisicaoJson(
        metodo,
        path,
        abortar: abortar,
        corpo: corpo,
        query: query,
        headers: headers,
      ),
      contexto: contexto,
      timeout: timeout ?? _config.timeoutLeitura,
      aoErroHttp: aoErroHttp,
    );
  }

  /// Monta uma requisição JSON abortável (a mesma de [requisitar]); a camada
  /// de sessão a usa dentro da fábrica que recria a requisição a cada tentativa.
  http.AbortableRequest requisicaoJson(
    String metodo,
    String path, {
    required Future<void> abortar,
    Object? corpo,
    Map<String, Object>? query,
    Map<String, String>? headers,
  }) {
    final requisicao = http.AbortableRequest(
      metodo,
      _config.resolver(path, query: query),
      abortTrigger: abortar,
    )..followRedirects = false;
    requisicao.headers['accept'] = 'application/json';
    if (corpo != null) {
      requisicao.headers['content-type'] = 'application/json; charset=utf-8';
      requisicao.bodyBytes = utf8.encode(jsonEncode(corpo));
    }
    if (headers != null) requisicao.headers.addAll(headers);
    return requisicao;
  }

  /// Envia uma [http.BaseRequest] já montada (ex.: multipart). Só o timeout é
  /// aplicado; para abortar a requisição no timeout use [enviarAbortavel].
  /// O padrão do timeout é o de upload.
  Future<RespostaApi> enviar(
    http.BaseRequest requisicao, {
    required ContextoFalha contexto,
    Duration? timeout,
    void Function(ApiErro erro)? aoErroHttp,
  }) => _executar(
    () => requisicao,
    contexto: contexto,
    timeout: timeout ?? _config.timeoutEnvio,
    aoErroHttp: aoErroHttp,
  );

  /// Como [enviar], mas a requisição vem de uma fábrica que recebe o gatilho
  /// de aborto: passe-o como `abortTrigger` de uma [http.AbortableRequest] (ou
  /// de `AbortableMultipartRequest`) para que o timeout cancele a transferência.
  /// O padrão do timeout é o de upload.
  Future<RespostaApi> enviarAbortavel(
    http.BaseRequest Function(Future<void> abortar) fabrica, {
    required ContextoFalha contexto,
    Duration? timeout,
    void Function(ApiErro erro)? aoErroHttp,
  }) {
    final gatilho = Completer<void>();
    return _executar(
      () => fabrica(gatilho.future),
      contexto: contexto,
      timeout: timeout ?? _config.timeoutEnvio,
      gatilho: gatilho,
      aoErroHttp: aoErroHttp,
    );
  }

  Future<RespostaApi> _executar(
    http.BaseRequest Function() construir, {
    required ContextoFalha contexto,
    required Duration timeout,
    Completer<void>? gatilho,
    void Function(ApiErro erro)? aoErroHttp,
  }) async {
    try {
      // A requisição é montada aqui dentro: URI, query e corpo também podem
      // lançar com texto sensível. A interpretação (jsonDecode etc.) também.
      final resposta = await _enviarELer(construir()).timeout(timeout);
      return _interpretar(resposta, contexto, aoErroHttp);
    } on ReparaFailure {
      // Falha já tipada e sanitizada (ex.: lançada pela fábrica): passa como está.
      rethrow;
    } on TimeoutException {
      if (gatilho != null && !gatilho.isCompleted) gatilho.complete();
      throw kFalhaTempoEsgotado;
    } on http.ClientException {
      throw kFalhaSemConexao;
    } on IOException {
      // SocketException, HandshakeException etc.
      throw kFalhaSemConexao;
    } on Object catch (e) {
      // Exception ou Error (StateError de client fechado, TypeError...): a
      // mensagem pode carregar a URI, query ou token e nunca sai. Um Error é
      // erro de programação: é reportado com texto fixo, sem a causa nem a pilha.
      if (e is Error) {
        FlutterError.reportError(
          const FlutterErrorDetails(
            exception: kDescricaoErroInesperado,
            library: 'repara/core/api',
          ),
        );
      }
      throw _falhaInesperada;
    }
  }

  Future<http.Response> _enviarELer(http.BaseRequest requisicao) async {
    // Vale para JSON, multipart e qualquer requisição montada de fora.
    requisicao.followRedirects = false;
    final resposta = await _client.send(requisicao);
    final declarado = resposta.contentLength;
    if (declarado != null && declarado > _limiteCorpoBytes) {
      // Cancela a assinatura para a conexão não continuar baixando o corpo.
      await resposta.stream.listen(null).cancel();
      throw kFalhaRespostaInvalida;
    }
    final corpo = BytesBuilder(copy: false);
    // `await for` cancela a assinatura quando o laço termina por exceção.
    await for (final pedaco in resposta.stream) {
      corpo.add(pedaco);
      if (corpo.length > _limiteCorpoBytes) throw kFalhaRespostaInvalida;
    }
    return http.Response.bytes(
      corpo.takeBytes(),
      resposta.statusCode,
      request: resposta.request,
      headers: resposta.headers,
      isRedirect: resposta.isRedirect,
      persistentConnection: resposta.persistentConnection,
      reasonPhrase: resposta.reasonPhrase,
    );
  }

  static DateTime? _dataDoServidor(String? cabecalho) {
    if (cabecalho == null) return null;
    try {
      return HttpDate.parse(cabecalho.trim()).toUtc();
    } on Object {
      return null;
    }
  }

  RespostaApi _interpretar(
    http.Response resposta,
    ContextoFalha contexto,
    void Function(ApiErro erro)? aoErroHttp,
  ) {
    final status = resposta.statusCode;
    if (status >= 300 && status <= 399) {
      // Redirecionamento nunca é seguido; o destino (Location) é descartado.
      throw _falhaInesperada;
    }
    final texto = _decodificar(resposta.bodyBytes);
    if (status < 200 || status > 299) {
      final erro = ApiErro.analisar(
        status: status,
        corpo: texto,
        retryAfter: resposta.headers['retry-after'],
      );
      aoErroHttp?.call(erro);
      throw falhaDeApi(erro, contexto: contexto);
    }
    final replayed =
        resposta.headers['idempotency-replayed']?.trim().toLowerCase() ==
        'true';
    final data = _dataDoServidor(resposta.headers['date']);
    if (resposta.bodyBytes.isEmpty) {
      return RespostaApi(
        status: status,
        idempotencyReplayed: replayed,
        dataServidor: data,
      );
    }
    if (texto == null) throw kFalhaRespostaInvalida;
    final Object? json;
    try {
      json = jsonDecode(texto);
    } on FormatException {
      throw kFalhaRespostaInvalida;
    }
    return RespostaApi(
      status: status,
      json: json,
      idempotencyReplayed: replayed,
      dataServidor: data,
    );
  }

  static String? _decodificar(List<int> bytes) {
    try {
      return utf8.decode(bytes);
    } on FormatException {
      return null;
    }
  }
}
