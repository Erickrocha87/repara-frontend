// Testes de MapTilerGeocodingSource com http `MockClient`: nenhuma rede, chave
// falsa (`test-key-123`).
import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/map/data/maptiler_geocoding_source.dart';
import 'package:repara/features/map/domain/geocoding_source.dart';

const _chave = 'test-key-123';

const _corpoOk = '''
{
  "type": "FeatureCollection",
  "query": ["rua da praia"],
  "features": [
    {
      "id": "a",
      "type": "Feature",
      "text": "Rua da Praia",
      "place_name": "Rua da Praia, Centro Histórico, Porto Alegre, Brasil",
      "center": [-51.2301, -30.0301],
      "bbox": [-51.2330, -30.0320, -51.2270, -30.0290]
    },
    {
      "id": "b",
      "text": "Moinhos de Vento",
      "place_name": "Moinhos de Vento, Porto Alegre",
      "center": [-51.2, -30.025]
    },
    {"id": "sem-centro", "text": "X", "place_name": "X"},
    {"id": "fora", "text": "Y", "place_name": "Y", "center": [-251.0, 10.0]},
    {"id": "sem-nome", "center": [-51.0, -30.0]},
    "lixo"
  ],
  "attribution": "<a>MapTiler</a>"
}
''';

http.Response _json(String corpo, [int status = 200]) =>
    http.Response.bytes(utf8.encode(corpo), status);

({MapTilerGeocodingSource fonte, List<http.BaseRequest> pedidos}) _montar(
  Future<http.Response> Function(http.Request) resposta, {
  Duration timeout = const Duration(seconds: 2),
}) {
  final pedidos = <http.BaseRequest>[];
  final cliente = MockClient((r) {
    pedidos.add(r);
    return resposta(r);
  });
  addTearDown(cliente.close);
  return (
    fonte: MapTilerGeocodingSource(
      _chave,
      httpClient: cliente,
      timeout: timeout,
    ),
    pedidos: pedidos,
  );
}

void main() {
  group('pedido', () {
    test(
      'GET https, caminho com o texto codificado, parâmetros e chave',
      () async {
        final m = _montar((_) async => _json(_corpoOk));
        await m.fonte.buscar(
          'rua da praia',
          proximidade: const Coordenada(
            latitude: -30.03456,
            longitude: -51.23467,
          ),
        );

        final r = m.pedidos.single;
        expect(r.method, 'GET');
        expect(r.url.scheme, 'https');
        expect(r.url.host, 'api.maptiler.com');
        expect(r.url.pathSegments, ['geocoding', 'rua da praia.json']);
        expect(r.url.queryParameters, {
          'key': _chave,
          'language': 'pt',
          'country': 'br',
          'limit': '5',
          'autocomplete': 'true',
          // Arredondada a 3 casas (cerca de 100 m), na ordem lon,lat.
          'proximity': '-51.235,-30.035',
        });
        expect(r.followRedirects, isFalse);
      },
    );

    test('sem proximidade não envia o parâmetro', () async {
      final m = _montar((_) async => _json(_corpoOk));
      await m.fonte.buscar('rua');
      expect(
        m.pedidos.single.url.queryParameters.containsKey('proximity'),
        isFalse,
      );
    });

    test('caracteres de URL no texto ficam no segmento do caminho', () async {
      final m = _montar((_) async => _json(_corpoOk));
      await m.fonte.buscar('rua a/b?c=d&e#f');
      final r = m.pedidos.single;
      expect(r.url.pathSegments, ['geocoding', 'rua a/b?c=d&e#f.json']);
      expect(r.url.queryParameters.keys, isNot(contains('c')));
      expect(r.url.fragment, isEmpty);
    });

    test('texto vazio não faz pedido', () async {
      final m = _montar((_) async => _json(_corpoOk));
      expect(await m.fonte.buscar('   '), isEmpty);
      expect(m.pedidos, isEmpty);
    });

    test('texto muito longo é cortado', () async {
      final m = _montar((_) async => _json(_corpoOk));
      await m.fonte.buscar('a' * 500);
      expect(
        m.pedidos.single.url.pathSegments.last,
        '${'a' * kGeocodingTextoMaximo}.json',
      );
    });
  });

  group('limites', () {
    test('texto cortado por caracteres: emoji no corte não vira par '
        'substituto partido', () async {
      final m = _montar((_) async => _json(_corpoOk));
      // 199 letras + emoji (2 unidades UTF-16) + sobra: o corte em 200
      // unidades partiria o emoji.
      await m.fonte.buscar('${'a' * 199}😀zzz');

      final segmento = m.pedidos.single.url.pathSegments.last;
      expect(segmento, '${'a' * 199}😀.json');
      expect(m.pedidos.single.url.toString(), contains('%F0%9F%98%80'));
    });

    test('montarUri com texto de 200 caracteres exatos não corta', () {
      final fonte = MapTilerGeocodingSource(_chave);
      addTearDown(fonte.close);
      final uri = fonte.montarUri('😀' * kGeocodingTextoMaximo);
      expect(uri.pathSegments.last, '${'😀' * kGeocodingTextoMaximo}.json');
    });

    test('corpo acima de 256 KB vira indisponível', () async {
      final grande = List<int>.filled(kGeocodingCorpoMaximo + 1, 0x20);
      final cliente = MockClient.streaming((_, _) async {
        // Em pedaços de 16 KB, sem content-length.
        final pedacos = <List<int>>[
          for (var i = 0; i < grande.length; i += 16384)
            grande.sublist(i, (i + 16384).clamp(0, grande.length)),
        ];
        return http.StreamedResponse(Stream.fromIterable(pedacos), 200);
      });
      addTearDown(cliente.close);
      final fonte = MapTilerGeocodingSource(_chave, httpClient: cliente);

      await expectLater(
        fonte.buscar('rua'),
        throwsA(isA<GeocodingIndisponivel>()),
      );
    });

    test('content-length acima do teto vira indisponível', () async {
      final cliente = MockClient.streaming((_, _) async {
        return http.StreamedResponse(
          Stream<List<int>>.value(<int>[0x20]),
          200,
          contentLength: kGeocodingCorpoMaximo + 1,
        );
      });
      addTearDown(cliente.close);
      final fonte = MapTilerGeocodingSource(_chave, httpClient: cliente);

      await expectLater(
        fonte.buscar('rua'),
        throwsA(isA<GeocodingIndisponivel>()),
      );
    });

    test('corpo válido abaixo do teto ainda é lido', () async {
      final m = _montar((_) async => _json(_corpoOk));
      expect(await m.fonte.buscar('rua'), hasLength(2));
    });

    test('um só prazo: corpo que nunca termina estoura o timeout', () async {
      final parado = StreamController<List<int>>();
      addTearDown(parado.close);
      final cliente = MockClient.streaming((_, _) async {
        return http.StreamedResponse(parado.stream, 200);
      });
      addTearDown(cliente.close);
      final fonte = MapTilerGeocodingSource(
        _chave,
        httpClient: cliente,
        timeout: const Duration(milliseconds: 50),
      );

      await expectLater(fonte.buscar('rua'), throwsA(isA<GeocodingSemRede>()));
    });

    test('o prazo vale para pedido e corpo somados', () async {
      // Cada etapa leva 60 ms; com prazo de 100 ms por etapa passaria, com um
      // prazo único para as duas (120 ms) não.
      final cliente = MockClient.streaming((_, _) async {
        await Future<void>.delayed(const Duration(milliseconds: 60));
        return http.StreamedResponse(
          Stream<List<int>>.fromFuture(
            Future<List<int>>.delayed(
              const Duration(milliseconds: 60),
              () => utf8.encode(_corpoOk),
            ),
          ),
          200,
        );
      });
      addTearDown(cliente.close);
      final fonte = MapTilerGeocodingSource(
        _chave,
        httpClient: cliente,
        timeout: const Duration(milliseconds: 100),
      );

      await expectLater(fonte.buscar('rua'), throwsA(isA<GeocodingSemRede>()));
    });
  });

  group('resposta', () {
    test('mapeia features válidas e ignora as inválidas', () async {
      final m = _montar((_) async => _json(_corpoOk));
      final lugares = await m.fonte.buscar('rua da praia');

      expect(lugares, hasLength(2));
      expect(lugares[0].nome, 'Rua da Praia');
      expect(lugares[0].descricao, 'Centro Histórico, Porto Alegre, Brasil');
      expect(lugares[0].coordenada.latitude, -30.0301);
      expect(lugares[0].coordenada.longitude, -51.2301);
      expect(lugares[0].limites?.sul, -30.0320);
      expect(lugares[0].limites?.oeste, -51.2330);
      expect(lugares[0].limites?.norte, -30.0290);
      expect(lugares[0].limites?.leste, -51.2270);
      expect(lugares[1].nome, 'Moinhos de Vento');
      expect(lugares[1].descricao, 'Porto Alegre');
      expect(lugares[1].limites, isNull);
    });

    test('sem resultados devolve lista vazia', () async {
      final m = _montar(
        (_) async => _json('{"type":"FeatureCollection","features":[]}'),
      );
      expect(await m.fonte.buscar('zzzz'), isEmpty);
    });

    test('no máximo 5 resultados', () async {
      final features = List.generate(
        8,
        (i) => '{"text":"L$i","place_name":"L$i, X","center":[-51.$i,-30.$i]}',
      ).join(',');
      final m = _montar((_) async => _json('{"features":[$features]}'));
      expect(await m.fonte.buscar('l'), hasLength(5));
    });

    test('bbox invertido ou inválido é descartado, o lugar fica', () async {
      final m = _montar(
        (_) async => _json(
          '{"features":[{"text":"A","place_name":"A","center":[-51,-30],'
          '"bbox":[-50,-29,-52,-31]}]}',
        ),
      );
      final lugares = await m.fonte.buscar('a');
      expect(lugares.single.limites, isNull);
    });
  });

  group('falhas tipadas', () {
    Future<Object?> falhaDe(
      Future<http.Response> Function(http.Request) resposta, {
      Duration timeout = const Duration(seconds: 2),
    }) async {
      final m = _montar(resposta, timeout: timeout);
      try {
        await m.fonte.buscar('segredo-digitado');
      } on Object catch (e) {
        return e;
      }
      return null;
    }

    test('429 vira limite excedido', () async {
      expect(
        await falhaDe((_) async => _json('{}', 429)),
        isA<GeocodingLimiteExcedido>(),
      );
    });

    for (final status in [400, 403, 404, 500, 503, 302]) {
      test('$status vira indisponível', () async {
        expect(
          await falhaDe((_) async => _json('{}', status)),
          isA<GeocodingIndisponivel>(),
        );
      });
    }

    test('JSON malformado vira indisponível', () async {
      expect(
        await falhaDe((_) async => _json('{nao é json')),
        isA<GeocodingIndisponivel>(),
      );
    });

    test('formato inesperado (sem features) vira indisponível', () async {
      expect(
        await falhaDe((_) async => _json('{"features":"x"}')),
        isA<GeocodingIndisponivel>(),
      );
      expect(
        await falhaDe((_) async => _json('[1,2]')),
        isA<GeocodingIndisponivel>(),
      );
    });

    test('exceção de rede vira sem rede', () async {
      expect(
        await falhaDe((_) async => throw http.ClientException('x')),
        isA<GeocodingSemRede>(),
      );
    });

    test('tempo esgotado vira sem rede', () async {
      final parado = Completer<http.Response>();
      expect(
        await falhaDe(
          (_) => parado.future,
          timeout: const Duration(milliseconds: 20),
        ),
        isA<GeocodingSemRede>(),
      );
    });

    test('nenhuma falha, fonte ou lugar expõe chave, URL ou texto', () async {
      final casos = <Future<http.Response> Function(http.Request)>[
        (_) async => _json('{}', 429),
        (_) async => _json('{}', 403),
        (_) async => _json('x'),
        (r) async => throw http.ClientException('falha em ${r.url}', r.url),
      ];
      for (final caso in casos) {
        final falha = await falhaDe(caso);
        expect(falha, isA<GeocodingFailure>());
        final texto = falha.toString();
        expect(texto, isNot(contains(_chave)));
        expect(texto, isNot(contains('segredo-digitado')));
        expect(texto, isNot(contains('maptiler')));
      }
      final m = _montar((_) async => _json(_corpoOk));
      expect(m.fonte.toString(), isNot(contains(_chave)));
      final lugares = await m.fonte.buscar('rua');
      expect(lugares.first.toString(), isNot(contains('Rua')));
      expect(lugares.first.toString(), isNot(contains('-30')));
      expect(lugares.first.coordenada.toString(), isNot(contains('-30')));
    });
  });
}
