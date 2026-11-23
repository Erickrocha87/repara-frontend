import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpDate;

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:repara/core/api/api_client.dart';
import 'package:repara/core/api/api_config.dart';
import 'package:repara/core/session/authenticated_client.dart';
import 'package:repara/core/session/session_manager.dart';
import 'package:repara/core/session/session_store.dart';
import 'package:repara/core/session/uuid_v4.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';

final Uri kBaseTeste = Uri.parse('https://api.exemplo.com.br');

http.Response jsonResposta(Object corpo, [int status = 200]) => http.Response(
  jsonEncode(corpo),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

http.Response erroResposta(int status, String? internalCode) =>
    jsonResposta({'statusCode': status, 'internalCode': ?internalCode}, status);

Future<ReparaFailure> capturarFalha(Future<Object?> Function() chamada) async {
  try {
    await chamada();
  } on ReparaFailure catch (falha) {
    return falha;
  }
  throw StateError('esperava ReparaFailure');
}

/// Store que registra a ordem das gravações e pode falhar ou demorar.
final class StoreDeTeste implements SessionStore {
  StoreDeTeste(this.eventos);

  final List<String> eventos;
  final InMemorySessionStore interno = InMemorySessionStore();
  Duration atrasoGravacao = Duration.zero;
  bool falharGravacaoDoRefresh = false;
  bool falharLeituraDoInstallationId = false;
  final List<String> installationIdsGravados = [];

  /// Faz a leitura do refresh nunca terminar (store travado).
  bool travarLeituraDoRefresh = false;

  /// Faz a leitura do refresh lançar (Keystore indisponível, por exemplo).
  bool falharLeituraDoRefresh = false;

  @override
  Future<String?> lerRefreshToken() {
    if (falharLeituraDoRefresh) {
      return Future<String?>.error(StateError('leitura simulada do refresh'));
    }
    if (travarLeituraDoRefresh) return Completer<String?>().future;
    return interno.lerRefreshToken();
  }

  @override
  Future<void> gravarRefreshToken(String refreshToken) async {
    if (atrasoGravacao > Duration.zero) {
      await Future<void>.delayed(atrasoGravacao);
    }
    if (falharGravacaoDoRefresh) {
      throw StateError('falha simulada com $refreshToken');
    }
    eventos.add('store:$refreshToken');
    await interno.gravarRefreshToken(refreshToken);
  }

  @override
  Future<String?> lerInstallationId() async {
    if (falharLeituraDoInstallationId) throw StateError('leitura simulada');
    return interno.lerInstallationId();
  }

  @override
  Future<void> gravarInstallationId(String installationId) {
    installationIdsGravados.add(installationId);
    return interno.gravarInstallationId(installationId);
  }

  /// Faz `limparSessao` lançar (Keystore indisponível, por exemplo).
  bool falharLimpeza = false;

  /// Faz a leitura da marca de saída pendente lançar.
  bool falharLeituraDaSaidaPendente = false;

  @override
  Future<bool> lerSaidaPendente() {
    if (falharLeituraDaSaidaPendente) {
      return Future<bool>.error(StateError('leitura simulada da marca'));
    }
    return interno.lerSaidaPendente();
  }

  @override
  Future<void> gravarSaidaPendente({required bool pendente}) =>
      interno.gravarSaidaPendente(pendente: pendente);

  /// Faz a leitura do flag de vínculo lançar.
  bool falharLeituraDaVinculada = false;

  /// Faz a gravação do flag de vínculo lançar.
  bool falharGravacaoDaVinculada = false;

  /// Quando definido, a leitura do flag devolve sempre este valor.
  bool? vinculadaLidaFixa;

  @override
  Future<bool> lerVinculada() {
    if (falharLeituraDaVinculada) {
      return Future<bool>.error(StateError('leitura simulada do vínculo'));
    }
    final fixa = vinculadaLidaFixa;
    if (fixa != null) return Future<bool>.value(fixa);
    return interno.lerVinculada();
  }

  @override
  Future<void> gravarVinculada({required bool vinculada}) async {
    if (falharGravacaoDaVinculada) {
      throw StateError('gravação simulada do vínculo');
    }
    await interno.gravarVinculada(vinculada: vinculada);
  }

  @override
  Future<void> limparSessao() async {
    eventos.add('store:limpar');
    if (falharLimpeza) {
      throw StateError('falha simulada ao limpar ${await lerRefreshToken()}');
    }
    await interno.limparSessao();
  }
}

/// Backend simulado: sessão anônima, refresh rotativo e uma rota `GET /x`.
final class BackendDeTeste {
  BackendDeTeste(this.agora);

  final DateTime Function() agora;
  final List<http.Request> pedidos = [];
  final List<String> eventos = [];
  final Set<String> refreshesValidos = {};
  String accessValido = '';
  int _sequencia = 0;
  Duration atrasoRefresh = Duration.zero;
  int? falhaRefresh;
  String? codigoFalhaRefresh;
  Object? excecaoRefresh;
  http.Response? respostaRefresh;
  int? falhaAnonima;
  http.Response? respostaAnonima;
  Duration duracaoAccess = const Duration(minutes: 15);

  /// Substitui a resposta de `GET /me` (por padrão, uma conta válida).
  http.Response? respostaMe;

  /// Faz `GET /me` lançar (rede).
  Object? excecaoMe;

  int get consultasMe => rota('GET', '/me').length;

  /// Substitui a resposta de `POST /session/logout`.
  http.Response? respostaLogout;

  /// Faz `POST /session/logout` lançar (rede).
  Object? excecaoLogout;

  int get logouts => rota('POST', '/session/logout').length;

  /// Quando falso, as respostas de sessão não trazem o cabeçalho `Date`.
  bool enviarDate = true;

  /// Quando definido, o access emitido tem sempre este valor (servidor que
  /// repete o mesmo access ao renovar).
  String? accessFixo;

  /// Atraso antes de responder `GET /x`, por pedido.
  Duration Function(http.Request pedido) atrasoGet = (_) => Duration.zero;

  /// Substitui a resposta de `GET /x`.
  http.Response? Function(http.Request pedido)? respostaGet;

  Iterable<http.Request> rota(String metodo, String path) => pedidos.where(
    (p) => p.method.toUpperCase() == metodo && p.url.path == path,
  );

  /// Vínculo Google (T17). Os nonces emitidos valem até o ID token
  /// `idtoken-<nonce>` ser aceito.
  final Set<String> noncesValidos = {};
  int _nonces = 0;
  http.Response? respostaNonce;
  http.Response? respostaGoogle;

  /// Processa o vínculo normalmente (o servidor consome o refresh e emite os
  /// tokens novos) mas a resposta se perde: o cliente vê um timeout.
  bool perderRespostaGoogle = false;

  /// Resposta forçada por pedido (`null` segue o comportamento normal).
  http.Response? Function(http.Request pedido)? interceptarNonce;
  http.Response? Function(http.Request pedido)? interceptarGoogle;
  Duration atrasoGoogle = Duration.zero;

  int get nonces => rota('POST', '/session/google/nonce').length;
  List<http.Request> get vinculos => rota('POST', '/session/google').toList();

  Map<String, Object?> corpoDe(http.Request pedido) =>
      jsonDecode(pedido.body) as Map<String, Object?>;

  int get anonimas => rota('POST', '/session/anonymous').length;
  int get refreshes => rota('POST', '/session/refresh').length;
  List<http.Request> get gets => rota('GET', '/x').toList();

  List<String> get refreshesEnviados => [
    for (final p in rota('POST', '/session/refresh'))
      (jsonDecode(p.body) as Map<String, Object?>)['refreshToken']! as String,
  ];

  Future<http.Response> tratar(http.Request pedido) async {
    pedidos.add(pedido);
    final path = pedido.url.path;
    final metodo = pedido.method.toUpperCase();
    if (metodo == 'POST' && path == '/session/anonymous') {
      if (respostaAnonima != null) return respostaAnonima!;
      if (falhaAnonima != null) return erroResposta(falhaAnonima!, null);
      return _emitir(201);
    }
    if (metodo == 'POST' && path == '/session/refresh') {
      await Future<void>.delayed(atrasoRefresh);
      if (excecaoRefresh != null) throw excecaoRefresh!;
      if (respostaRefresh != null) return respostaRefresh!;
      if (falhaRefresh != null) {
        return erroResposta(falhaRefresh!, codigoFalhaRefresh);
      }
      final enviado =
          (jsonDecode(pedido.body) as Map<String, Object?>)['refreshToken'];
      if (!refreshesValidos.remove(enviado)) {
        return erroResposta(401, 'NAO_AUTENTICADO');
      }
      return _emitir(200);
    }
    if (metodo == 'POST' && path == '/session/google/nonce') {
      eventos.add('nonce');
      final auth = pedido.headers['authorization'];
      final forcada = interceptarNonce?.call(pedido);
      if (forcada != null) return forcada;
      if (respostaNonce != null) return respostaNonce!;
      if (auth != 'Bearer $accessValido') {
        return erroResposta(401, 'NAO_AUTENTICADO');
      }
      final nonce = 'nonce-${++_nonces}';
      noncesValidos.add(nonce);
      return jsonResposta({'nonce': nonce, 'expiraEm': '2026-11-22T12:10:00Z'});
    }
    if (metodo == 'POST' && path == '/session/google') {
      eventos.add('google');
      await Future<void>.delayed(atrasoGoogle);
      final forcada = interceptarGoogle?.call(pedido);
      if (forcada != null) return forcada;
      if (respostaGoogle != null) return respostaGoogle!;
      if (pedido.headers['authorization'] != 'Bearer $accessValido') {
        return erroResposta(401, 'NAO_AUTENTICADO');
      }
      final corpo = jsonDecode(pedido.body) as Map<String, Object?>;
      if (!refreshesValidos.contains(corpo['refreshToken'])) {
        return erroResposta(401, 'NAO_AUTENTICADO');
      }
      final idToken = corpo['idToken'];
      if (idToken is! String ||
          !idToken.startsWith('idtoken-') ||
          !noncesValidos.remove(idToken.substring('idtoken-'.length))) {
        return erroResposta(401, 'TOKEN_GOOGLE_INVALIDO');
      }
      refreshesValidos.remove(corpo['refreshToken']);
      final emitida = _emitir(
        200,
        extra: {
          'usuario': {'nome': 'Maria Silva', 'email': 'maria@example.com'},
        },
      );
      if (perderRespostaGoogle) throw TimeoutException('resposta perdida');
      return emitida;
    }
    if (metodo == 'GET' && path == '/me') {
      eventos.add('me:${pedido.headers['authorization']}');
      if (excecaoMe != null) throw excecaoMe!;
      return respostaMe ??
          jsonResposta({
            'nome': 'Maria Silva',
            'email': 'maria@example.com',
            'criadoEm': '2026-11-01T10:00:00Z',
          });
    }
    if (metodo == 'POST' && path == '/session/logout') {
      eventos.add('logout:${pedido.headers['authorization']}');
      if (excecaoLogout != null) throw excecaoLogout!;
      if (respostaLogout != null) return respostaLogout!;
      return pedido.headers['authorization'] == 'Bearer $accessValido'
          ? http.Response('', 204)
          : erroResposta(401, 'NAO_AUTENTICADO');
    }
    if (path == '/x') {
      eventos.add('get:${pedido.headers['authorization']}');
      final resposta =
          respostaGet?.call(pedido) ??
          (pedido.headers['authorization'] == 'Bearer $accessValido'
              ? jsonResposta({'ok': true})
              : erroResposta(401, 'NAO_AUTENTICADO'));
      await Future<void>.delayed(atrasoGet(pedido));
      return resposta;
    }
    return erroResposta(404, null);
  }

  http.Response _emitir(int status, {Map<String, Object>? extra}) {
    _sequencia++;
    accessValido = accessFixo ?? 'access-$_sequencia';
    final refresh = 'refresh-$_sequencia';
    refreshesValidos.add(refresh);
    final base = jsonResposta({
      'accessToken': accessValido,
      'accessTokenExpiraEm': agora().add(duracaoAccess).toIso8601String(),
      'refreshToken': refresh,
      'refreshTokenExpiraEm': agora()
          .add(const Duration(days: 90))
          .toIso8601String(),
      ...?extra,
    }, status);
    if (!enviarDate) return base;
    return http.Response(
      base.body,
      status,
      headers: {...base.headers, 'date': HttpDate.format(agora())},
    );
  }
}

/// Monta backend, store, gerenciador e cliente autenticado com relógio fake.
final class Montagem {
  Montagem({
    String? Function()? plataforma,
    StoreDeTeste? storeProprio,
    bool reportarPadrao = false,
    String Function()? gerarId,
    Duration? timeoutTrava,
    Duration? timeoutVoo,
    Duration? timeoutStore,
    Duration? timeoutIdToken,
  }) {
    store = storeProprio ?? StoreDeTeste(backend.eventos);
    api = ApiClient(
      client: MockClient(backend.tratar),
      config: ApiConfig(baseUrl: kBaseTeste),
    );
    manager = SessionManager(
      api: api,
      store: store,
      // Relógio de parede do aparelho: pode estar errado (ver [desvioAparelho]).
      relogio: () => agora.add(desvioAparelho),
      // O monotônico anda junto com o tempo verdadeiro ([agora]).
      monotonico: () => agora.difference(_origem),
      plataforma: plataforma ?? () => 'ANDROID',
      gerarId: gerarId ?? gerarUuidV4,
      timeoutTrava: timeoutTrava ?? kTimeoutTrava,
      timeoutVoo: timeoutVoo ?? kTimeoutVoo,
      timeoutStore: timeoutStore ?? kTimeoutStore,
      timeoutIdToken: timeoutIdToken ?? kTimeoutIdToken,
      reportar: reportarPadrao ? null : reportes.add,
    );
    cliente = AuthenticatedClient(api: api, sessao: manager);
  }

  static final DateTime _origem = DateTime.utc(2026, 11, 22, 12);

  /// Tempo verdadeiro (o mesmo do servidor e do relógio monotônico).
  DateTime agora = DateTime.utc(2026, 11, 22, 12);

  /// Erro do relógio de parede do aparelho: positivo = adiantado.
  Duration desvioAparelho = Duration.zero;
  late final BackendDeTeste backend = BackendDeTeste(() => agora);
  late final StoreDeTeste store;
  late final ApiClient api;
  late final SessionManager manager;
  late final AuthenticatedClient cliente;
  final List<String> reportes = [];
}
