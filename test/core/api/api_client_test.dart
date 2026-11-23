import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show FlutterError, FlutterErrorDetails;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:repara/core/api/api_client.dart';
import 'package:repara/core/api/api_config.dart';
import 'package:repara/core/api/api_providers.dart';
import 'package:repara/core/api/falha_de_api.dart';
import 'package:repara/core/config/app_config.dart';
import 'package:repara/core/config/app_config_providers.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';

final Uri _base = Uri.parse('https://api.exemplo.com.br');

ApiClient _cliente(MockClient mock, {Uri? base}) => ApiClient(
  client: mock,
  config: ApiConfig(baseUrl: base ?? _base),
);

http.Response _json(Object corpo, [int status = 200]) => http.Response(
  jsonEncode(corpo),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Future<ReparaFailure> _falha(Future<Object?> Function() chamada) async {
  try {
    await chamada();
  } on ReparaFailure catch (f) {
    return f;
  }
  fail('esperava ReparaFailure');
}

void main() {
  group('ApiConfig.resolver', () {
    test('junta base e path sem barras duplicadas', () {
      final config = ApiConfig(baseUrl: Uri.parse('https://h.com/api'));
      expect(
        config.resolver('/categorias').toString(),
        'https://h.com/api/categorias',
      );
      expect(
        config.resolver('categorias').toString(),
        'https://h.com/api/categorias',
      );
      expect(config.resolver('//a//b').toString(), 'https://h.com/api/a/b');
    });

    test('base sem path', () {
      final config = ApiConfig(baseUrl: Uri.parse('http://10.0.2.2:8090'));
      expect(config.resolver('/x').toString(), 'http://10.0.2.2:8090/x');
    });

    test('query com parametros repetidos e codificacao', () {
      final uri = ApiConfig(baseUrl: _base).resolver(
        '/demandas',
        query: {
          'bbox': ['-23.5', '-46.6'],
          'q': 'a b&c',
          'n': 3,
        },
      );
      expect(uri.queryParametersAll['bbox'], ['-23.5', '-46.6']);
      expect(uri.queryParameters['q'], 'a b&c');
      expect(uri.queryParameters['n'], '3');
      expect(uri.query.contains('&c'), isFalse);
    });

    test('sem query nao deixa ponto de interrogacao', () {
      expect(
        ApiConfig(baseUrl: _base).resolver('/x', query: {}).hasQuery,
        isFalse,
      );
    });
  });

  group('requisicoes JSON', () {
    test('GET: metodo, path, query, headers e JSON de resposta', () async {
      late http.Request recebida;
      final cliente = _cliente(
        MockClient((req) async {
          recebida = req;
          return _json({'ok': true});
        }),
      );
      final resposta = await cliente.get(
        '/demandas',
        query: {
          'tipo': ['A', 'B'],
        },
        headers: {'authorization': 'Bearer abc'},
      );
      expect(recebida.method, 'GET');
      expect(recebida.url.path, '/demandas');
      expect(recebida.url.queryParametersAll['tipo'], ['A', 'B']);
      expect(recebida.headers['accept'], 'application/json');
      expect(recebida.headers['authorization'], 'Bearer abc');
      expect(recebida.headers.containsKey('content-type'), isFalse);
      expect(recebida.body, isEmpty);
      expect(resposta.status, 200);
      expect(resposta.json, {'ok': true});
      expect(resposta.idempotencyReplayed, isFalse);
    });

    test('POST: corpo JSON e content-type', () async {
      late http.Request recebida;
      final cliente = _cliente(
        MockClient((req) async {
          recebida = req;
          return _json({'id': 1}, 201);
        }),
      );
      final resposta = await cliente.post(
        '/session/anonymous',
        corpo: {'plataforma': 'android'},
        headers: {'idempotency-key': 'k1'},
      );
      expect(recebida.method, 'POST');
      expect(recebida.headers['content-type'], startsWith('application/json'));
      expect(recebida.headers['idempotency-key'], 'k1');
      expect(jsonDecode(recebida.body), {'plataforma': 'android'});
      expect(resposta.status, 201);
    });

    test('headers extras prevalecem sobre os padroes', () async {
      late http.Request recebida;
      final cliente = _cliente(
        MockClient((req) async {
          recebida = req;
          return _json({});
        }),
      );
      await cliente.get('/x', headers: {'accept': 'text/plain'});
      expect(recebida.headers['accept'], 'text/plain');
    });

    test('Idempotency-Replayed true e lido', () async {
      final cliente = _cliente(
        MockClient(
          (_) async => http.Response(
            '{"a":1}',
            200,
            headers: {'idempotency-replayed': 'true'},
          ),
        ),
      );
      expect((await cliente.get('/x')).idempotencyReplayed, isTrue);
    });

    test('corpo vazio (204) vira json nulo', () async {
      final cliente = _cliente(MockClient((_) async => http.Response('', 204)));
      final resposta = await cliente.get('/x');
      expect(resposta.status, 204);
      expect(resposta.json, isNull);
    });

    test('enviar aceita BaseRequest multipart ja montada', () async {
      late http.BaseRequest recebida;
      final cliente = _cliente(
        MockClient.streaming((req, corpo) async {
          recebida = req;
          await corpo.drain<void>();
          return http.StreamedResponse(
            Stream.value(utf8.encode('{"status":"RECEBIDA"}')),
            201,
          );
        }),
      );
      final req = http.MultipartRequest('POST', cliente.uri('/ocorrencia'))
        ..fields['descricao'] = 'x'
        ..headers['authorization'] = 'Bearer t';
      final resposta = await cliente.enviar(req, contexto: ContextoFalha.envio);
      expect(recebida.method, 'POST');
      expect(recebida.url.path, '/ocorrencia');
      expect(recebida.headers['authorization'], 'Bearer t');
      expect(resposta.json, {'status': 'RECEBIDA'});
    });
  });

  group('erros HTTP', () {
    test('envelope com internalCode e convertido com o contexto', () async {
      final cliente = _cliente(
        MockClient(
          (_) async => _json({
            'statusCode': 404,
            'internalCode': 'RECURSO_NAO_ENCONTRADO',
            'message': 'texto do servidor',
          }, 404),
        ),
      );
      final falha = await _falha(
        () => cliente.get('/x', contexto: ContextoFalha.consulta),
      );
      expect(
        falha.toString(),
        const ReparaFailure.naoEncontrado(
          message:
              'Não encontramos um protocolo com este código. '
              'Confira o código e tente novamente.',
        ).toString(),
      );
      expect(falha.message, isNot(contains('servidor')));
    });

    test('429 le Retry-After', () async {
      final cliente = _cliente(
        MockClient(
          (_) async => http.Response(
            '{"internalCode":"LIMITE_EXCEDIDO"}',
            429,
            headers: {'retry-after': '12'},
          ),
        ),
      );
      final falha = await _falha(() => cliente.get('/x'));
      expect(
        falha.toString(),
        'ReparaFailure.limiteExcedido(message: Muitas tentativas. Aguarde 12 s., retryAfter: 12s)',
      );
    });

    test('503 sem corpo cai no mapeamento por status', () async {
      final cliente = _cliente(MockClient((_) async => http.Response('', 503)));
      final falha = await _falha(() => cliente.get('/x'));
      expect(falha.toString(), startsWith('ReparaFailure.servidor'));
    });

    test('corpo de erro nao JSON usa o status', () async {
      final cliente = _cliente(
        MockClient((_) async => http.Response('<html>oops</html>', 401)),
      );
      final falha = await _falha(() => cliente.get('/x'));
      expect(falha.toString(), startsWith('ReparaFailure.sessaoInvalida'));
    });

    test('bytes invalidos em erro nao quebram', () async {
      final cliente = _cliente(
        MockClient((_) async => http.Response.bytes([0xff, 0xfe], 400)),
      );
      final falha = await _falha(() => cliente.get('/x'));
      expect(falha.toString(), startsWith('ReparaFailure.requisicaoInvalida'));
    });
  });

  group('sucesso malformado', () {
    test('JSON invalido vira respostaInvalida', () async {
      final cliente = _cliente(
        MockClient((_) async => http.Response('{nao json', 200)),
      );
      expect(await _falha(() => cliente.get('/x')), kFalhaRespostaInvalida);
    });

    test('bytes nao UTF-8 viram respostaInvalida', () async {
      final cliente = _cliente(
        MockClient((_) async => http.Response.bytes([0xff, 0xfe], 200)),
      );
      expect(await _falha(() => cliente.get('/x')), kFalhaRespostaInvalida);
    });
  });

  group('conexao, timeout e saneamento', () {
    const segredo = 'bbox=-23.5501,-46.6333';
    const token = 'Bearer segredo-token';

    void semVazamento(ReparaFailure f) {
      final texto = '$f ${f.message}';
      expect(texto, isNot(contains('exemplo.com.br')));
      expect(texto, isNot(contains('23.55')));
      expect(texto, isNot(contains('segredo')));
      expect(texto, isNot(contains('bbox')));
    }

    test('ClientException com URI vira semConexao sem a URI', () async {
      final cliente = _cliente(
        MockClient(
          (req) async => throw http.ClientException('falhou', req.url),
        ),
      );
      final falha = await _falha(
        () => cliente.get(
          '/demandas',
          query: {'bbox': '-23.5501,-46.6333'},
          headers: {'authorization': token},
        ),
      );
      expect(falha, kFalhaSemConexao);
      semVazamento(falha);
      expect(segredo, isNotEmpty);
    });

    test('SocketException vira semConexao', () async {
      final cliente = _cliente(
        MockClient((_) async => throw const SocketException('host 10.0.0.1')),
      );
      final falha = await _falha(() => cliente.get('/x'));
      expect(falha, kFalhaSemConexao);
      expect(falha.toString(), isNot(contains('10.0.0.1')));
    });

    test(
      'excecao inesperada vira falha generica sem o texto original',
      () async {
        final cliente = _cliente(
          MockClient(
            (req) async => throw FormatException('https://x/${req.url}'),
          ),
        );
        final falha = await _falha(() => cliente.get('/x'));
        expect(falha.toString(), startsWith('ReparaFailure.desconhecida'));
        semVazamento(falha);
      },
    );

    /// Captura o que o app reporta ao framework (sem falhar o teste).
    List<FlutterErrorDetails> capturarReportes() {
      final anterior = FlutterError.onError;
      final reportes = <FlutterErrorDetails>[];
      FlutterError.onError = reportes.add;
      addTearDown(() => FlutterError.onError = anterior);
      return reportes;
    }

    test('StateError do client com a URI vira falha fixa sem a URI', () async {
      final reportes = capturarReportes();
      final cliente = _cliente(
        MockClient((_) async => throw StateError('http://x?lat=1&lng=2')),
      );
      final falha = await _falha(() => cliente.get('/x'));
      expect(falha, kFalhaInesperada);
      expect(falha.toString(), startsWith('ReparaFailure.desconhecida'));
      expect('$falha ${falha.message}', isNot(contains('http://x')));
      expect('$falha ${falha.message}', isNot(contains('lat')));
      // O erro de programação é reportado só com texto fixo.
      expect(reportes, hasLength(1));
      expect(reportes.single.exception, kDescricaoErroInesperado);
      expect(reportes.single.stack, isNull);
      expect(reportes.single.toString(), isNot(contains('lat=1')));
    });

    test('Error generico (TypeError) vira falha fixa e e reportado', () async {
      final reportes = capturarReportes();
      final cliente = _cliente(
        MockClient((_) async => throw ArgumentError('token segredo')),
      );
      final falha = await _falha(() => cliente.get('/x'));
      expect(falha, kFalhaInesperada);
      expect('$falha ${falha.message}', isNot(contains('segredo')));
      expect(reportes, hasLength(1));
      expect(reportes.single.exception, kDescricaoErroInesperado);
    });

    test('Exception comum vira falha fixa sem reportar', () async {
      final reportes = capturarReportes();
      final cliente = _cliente(
        MockClient((_) async => throw const FormatException('http://x?lat=1')),
      );
      expect(await _falha(() => cliente.get('/x')), kFalhaInesperada);
      expect(reportes, isEmpty);
    });

    test('excecao ao construir a requisicao vira falha sem a URI', () async {
      final reportes = capturarReportes();
      var enviada = false;
      final cliente = _cliente(
        MockClient((_) async {
          enviada = true;
          return _json({});
        }),
      );
      final falha = await _falha(
        () => cliente.enviarAbortavel(
          (_) => throw ArgumentError('http://x?lat=1&lng=2'),
          contexto: ContextoFalha.leitura,
        ),
      );
      expect(falha, kFalhaInesperada);
      expect('$falha ${falha.message}', isNot(contains('http://x')));
      expect(enviada, isFalse);
      expect(reportes, hasLength(1));
    });

    test('ReparaFailure lancada pela fabrica passa inalterada', () async {
      final reportes = capturarReportes();
      final cliente = _cliente(MockClient((_) async => _json({})));
      final falha = await _falha(
        () => cliente.enviarAbortavel(
          (_) => throw kFalhaSemConexao,
          contexto: ContextoFalha.leitura,
        ),
      );
      expect(identical(falha, kFalhaSemConexao), isTrue);
      expect(reportes, isEmpty);
    });

    test('ReparaFailure lancada pelo client passa inalterada', () async {
      final cliente = _cliente(
        MockClient((_) async => throw kFalhaRespostaInvalida),
      );
      expect(await _falha(() => cliente.get('/x')), kFalhaRespostaInvalida);
    });

    test('Retry-After em HTTP-date cai no padrao', () async {
      final cliente = _cliente(
        MockClient(
          (_) async => http.Response(
            '{"internalCode":"LIMITE_EXCEDIDO"}',
            429,
            headers: {'retry-after': 'Wed, 21 Oct 2026 07:28:00 GMT'},
          ),
        ),
      );
      final falha = await _falha(() => cliente.get('/x'));
      expect(
        falha.toString(),
        'ReparaFailure.limiteExcedido(message: Muitas tentativas. Aguarde '
        '${kEsperaPadraoLimite.inSeconds} s., retryAfter: '
        '${kEsperaPadraoLimite.inSeconds}s)',
      );
    });

    testWidgets('timeout de leitura (15 s) vira tempoEsgotado e aborta', (
      tester,
    ) async {
      {
        final pendente = Completer<http.StreamedResponse>();
        Future<void>? abortTrigger;
        final cliente = _cliente(
          MockClient.streaming((req, _) {
            abortTrigger = (req as http.Abortable).abortTrigger;
            return pendente.future;
          }),
        );
        ReparaFailure? falha;
        unawaited(
          cliente
              .get('/x')
              .then<void>(
                (_) {},
                onError: (Object e) {
                  falha = e as ReparaFailure;
                },
              ),
        );
        await tester.pump(const Duration(seconds: 14));
        expect(falha, isNull);
        await tester.pump(const Duration(seconds: 2));
        expect(falha, kFalhaTempoEsgotado);
        var abortado = false;
        unawaited(abortTrigger?.then((_) => abortado = true));
        await tester.pump();
        expect(abortado, isTrue);
      }
    });

    testWidgets('upload tem 90 s de timeout', (tester) async {
      {
        final cliente = _cliente(
          MockClient((_) => Completer<http.Response>().future),
        );
        ReparaFailure? falha;
        unawaited(
          cliente
              .enviar(
                http.MultipartRequest('POST', cliente.uri('/ocorrencia')),
                contexto: ContextoFalha.envio,
              )
              .then<void>(
                (_) {},
                onError: (Object e) {
                  falha = e as ReparaFailure;
                },
              ),
        );
        await tester.pump(const Duration(seconds: 89));
        expect(falha, isNull);
        await tester.pump(const Duration(seconds: 2));
        expect(falha, kFalhaTempoEsgotado);
      }
    });
  });

  group('redirecionamentos nunca sao seguidos (M1)', () {
    http.StreamedResponse redirecionar(int status) => http.StreamedResponse(
      Stream.value(utf8.encode('<a href="https://evil.example/x?token=1">')),
      status,
      headers: {'location': 'https://evil.example/x?token=1'},
      isRedirect: true,
    );

    test('requisicao JSON sai com followRedirects falso', () async {
      late http.BaseRequest recebida;
      final cliente = _cliente(
        MockClient.streaming((req, corpo) async {
          recebida = req;
          return http.StreamedResponse(Stream.value(utf8.encode('{}')), 200);
        }),
      );
      await cliente.get('/x');
      expect(recebida.followRedirects, isFalse);
      await cliente.post('/x', corpo: {'a': 1});
      expect(recebida.followRedirects, isFalse);
    });

    test('requisicao enviada por enviarAbortavel (multipart) tambem', () async {
      late http.BaseRequest recebida;
      final cliente = _cliente(
        MockClient.streaming((req, corpo) async {
          recebida = req;
          await corpo.drain<void>();
          return http.StreamedResponse(Stream.value(utf8.encode('{}')), 201);
        }),
      );
      await cliente.enviarAbortavel(
        (abortar) => http.AbortableMultipartRequest(
          'POST',
          cliente.uri('/ocorrencia'),
          abortTrigger: abortar,
        )..fields['a'] = 'b',
        contexto: ContextoFalha.envio,
      );
      expect(recebida.followRedirects, isFalse);
    });

    test('requisicao montada de fora (enviar) tambem', () async {
      late http.BaseRequest recebida;
      final cliente = _cliente(
        MockClient.streaming((req, corpo) async {
          recebida = req;
          await corpo.drain<void>();
          return http.StreamedResponse(Stream.value(utf8.encode('{}')), 201);
        }),
      );
      final req = http.MultipartRequest('POST', cliente.uri('/ocorrencia'));
      expect(req.followRedirects, isTrue); // padrao do pacote
      await cliente.enviar(req, contexto: ContextoFalha.envio);
      expect(recebida.followRedirects, isFalse);
    });

    for (final status in [301, 302, 303, 307, 308]) {
      test('$status vira falha desconhecida curada, sem seguir', () async {
        var pedidos = 0;
        final cliente = _cliente(
          MockClient.streaming((req, corpo) async {
            pedidos++;
            return redirecionar(status);
          }),
        );

        final falha = await _falha(() => cliente.get('/x'));

        expect(falha, kFalhaInesperada);
        expect(falha.toString(), startsWith('ReparaFailure.desconhecida'));
        expect('$falha ${falha.message}', isNot(contains('evil')));
        expect(pedidos, 1);
      });
    }

    test('3xx no POST de sessao nao reenvia o corpo a outro destino', () async {
      final destinos = <Uri>[];
      final cliente = _cliente(
        MockClient.streaming((req, corpo) async {
          destinos.add(req.url);
          return redirecionar(307);
        }),
      );

      await _falha(() => cliente.post('/session/refresh', corpo: {'a': 1}));

      expect(destinos.map((u) => u.host), everyElement('api.exemplo.com.br'));
    });
  });

  group('limite de tamanho do corpo (L1)', () {
    test('corpo dentro do limite passa', () async {
      final cliente = _cliente(
        MockClient(
          (_) async =>
              http.Response('{"a":"${'x' * (kLimiteCorpoBytes - 100)}"}', 200),
        ),
      );
      expect((await cliente.get('/x')).status, 200);
    });

    test('content-length acima do limite falha sem ler o corpo', () async {
      var cancelado = false;
      var lido = false;
      final controle = StreamController<List<int>>(
        onListen: () => lido = true,
        onCancel: () => cancelado = true,
      );
      final cliente = _cliente(
        MockClient.streaming(
          (req, corpo) async => http.StreamedResponse(
            controle.stream,
            200,
            contentLength: kLimiteCorpoBytes + 1,
          ),
        ),
      );

      final falha = await _falha(() => cliente.get('/x'));

      expect(falha, kFalhaRespostaInvalida);
      expect(lido, isTrue); // so para poder cancelar
      expect(cancelado, isTrue);
      await controle.close();
    });

    test(
      'sem content-length, estourar durante a leitura falha e cancela',
      () async {
        var cancelado = false;
        var blocosEmitidos = 0;
        Stream<List<int>> corpo() async* {
          try {
            for (var i = 0; i < 100; i++) {
              blocosEmitidos++;
              yield List<int>.filled(256 * 1024, 0x20);
            }
          } finally {
            cancelado = true;
          }
        }

        final cliente = _cliente(
          MockClient.streaming(
            (req, _) async => http.StreamedResponse(corpo(), 200),
          ),
        );

        expect(await _falha(() => cliente.get('/x')), kFalhaRespostaInvalida);
        expect(cancelado, isTrue);
        // 1 MiB = 4 blocos; o quinto estoura. Nao leu os 100.
        expect(blocosEmitidos, lessThan(10));
      },
    );

    test(
      'corpo de ERRO acima do limite tambem vira respostaInvalida',
      () async {
        final cliente = _cliente(
          MockClient(
            (_) async => http.Response('x' * (kLimiteCorpoBytes + 1), 500),
          ),
        );
        expect(await _falha(() => cliente.get('/x')), kFalhaRespostaInvalida);
      },
    );

    test('o limite e configuravel por instancia', () async {
      final cliente = ApiClient(
        client: MockClient(
          (_) async => http.Response('{"a":"1234567890"}', 200),
        ),
        config: ApiConfig(baseUrl: _base),
        limiteCorpoBytes: 10,
      );
      expect(await _falha(() => cliente.get('/x')), kFalhaRespostaInvalida);
    });
  });

  group('cabecalho Date do servidor', () {
    test('e lido em UTC', () async {
      final cliente = _cliente(
        MockClient(
          (_) async => http.Response(
            '{}',
            200,
            headers: {'date': 'Sun, 22 Nov 2026 12:00:00 GMT'},
          ),
        ),
      );
      expect(
        (await cliente.get('/x')).dataServidor,
        DateTime.utc(2026, 11, 22, 12),
      );
    });

    test('ausente ou invalido vira nulo', () async {
      for (final headers in [
        <String, String>{},
        {'date': 'ontem'},
      ]) {
        final cliente = _cliente(
          MockClient((_) async => http.Response('{}', 200, headers: headers)),
        );
        expect((await cliente.get('/x')).dataServidor, isNull);
      }
    });
  });

  group('providers', () {
    test('httpClientProvider fecha o client no dispose', () async {
      final container = ProviderContainer();
      final cliente = container.read(httpClientProvider);
      container.dispose();
      // Um IOClient fechado recusa novas requisições sem tocar a rede.
      await expectLater(
        cliente.get(Uri.parse('http://localhost:1/')),
        throwsA(isA<http.ClientException>()),
      );
    });

    test('apiClientProvider usa a base do AppConfig e o MockClient', () async {
      late Uri vista;
      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWithValue(
            AppConfig(
              mockMode: false,
              mockScenario: MockScenario.success,
              apiBaseUrl: Uri.parse('http://10.0.2.2:8090'),
            ),
          ),
          httpClientProvider.overrideWithValue(
            MockClient((req) async {
              vista = req.url;
              return _json({});
            }),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(apiClientProvider).get('/categorias');
      expect(vista.toString(), 'http://10.0.2.2:8090/categorias');
    });

    test('apiClientProvider sem base falha sem expor valores', () {
      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWithValue(
            const AppConfig(mockMode: true, mockScenario: MockScenario.success),
          ),
        ],
      );
      addTearDown(container.dispose);
      expect(() => container.read(apiClientProvider), throwsA(anything));
    });
  });
}
