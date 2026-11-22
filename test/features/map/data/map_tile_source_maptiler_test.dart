import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:repara/features/map/data/map_tile_source.dart';

/// Chave falsa: nenhuma chave real entra no repositório.
const String _chave = 'test-key-123';

String _url(TileLayer camada, {int x = 5, int y = 7, int z = 12}) =>
    camada.tileProvider.getTileUrl(TileCoordinates(x, y, z), camada);

void main() {
  group('MapTileSource.maptiler', () {
    final source = MapTileSource.maptiler(_chave);

    TileLayer camada({double pixelRatio = 1.0, MapTileSource? fonte}) {
      final layer = (fonte ?? source).criarTileLayer(
        onTileFailure: () {},
        pixelRatio: pixelRatio,
      );
      addTearDown(layer.tileProvider.dispose);
      return layer;
    }

    test('URL 1x: HTTPS, estilo streets-v2, tile 256, com a chave', () {
      expect(
        _url(camada()),
        'https://api.maptiler.com/maps/streets-v2/256/12/5/7.png'
        '?key=$_chave',
      );
    });

    test('URL @2x em tela densa (>= 2), 1x abaixo disso', () {
      expect(
        _url(camada(pixelRatio: 2.0)),
        'https://api.maptiler.com/maps/streets-v2/256/12/5/7@2x.png'
        '?key=$_chave',
      );
      expect(_url(camada(pixelRatio: 3.0)), contains('@2x.png'));
      expect(_url(camada(pixelRatio: 1.99)), isNot(contains('@2x')));
      expect(_url(camada(pixelRatio: 1.3)), isNot(contains('@2x')));
      expect(camada(pixelRatio: 2.0).resolvedRetinaMode, RetinaMode.server);
      // Nunca retina simulada (4 pedidos por tile).
      expect(camada(pixelRatio: 1.3).resolvedRetinaMode, RetinaMode.disabled);
    });

    test('usaRetinaEm só vale para fontes que servem @2x', () {
      expect(source.usaRetinaEm(2.0), isTrue);
      expect(source.usaRetinaEm(1.5), isFalse);
      expect(MapTileSource.openStreetMap.usaRetinaEm(3.0), isFalse);
    });

    test('o template e o toString não contêm a chave', () {
      expect(source.urlTemplate, isNot(contains(_chave)));
      expect(source.urlTemplate, contains('{key}'));
      expect(source.toString(), isNot(contains(_chave)));
      expect(source.toString(), isNot(contains('api.maptiler.com')));
    });

    test('atribuição do MapTiler com os dois créditos, sem filtro de cor', () {
      expect(source.attribution, '© MapTiler © OpenStreetMap contributors');
      expect(kMapTilerCopyrightUrl, startsWith('https://'));
      expect(kOsmCopyrightUrl, startsWith('https://'));
      expect(source.tileFilter, isNull);
      expect(camada().tileBuilder, isNull);
    });

    test('sem pré-carga, sem cache em disco, exceções silenciadas', () {
      final layer = camada();
      expect(layer.panBuffer, 0);
      final rede = layer.tileProvider as NetworkTileProvider;
      expect(rede.cachingProvider, isA<DisabledMapCachingProvider>());
      // Ambos protegem a chave: sem silenceExceptions e sem fallbackUrl o
      // flutter_map imprimiria a URL do tile (com a chave) via debugPrint.
      expect(rede.silenceExceptions, isTrue);
      expect(layer.fallbackUrl, isNull);
      expect(layer.tileProvider.headers['User-Agent'], isNotNull);
      expect(layer.tileProvider.headers.values.join(), isNot(contains(_chave)));
    });

    test('cada chamada cria um provedor novo', () {
      final a = camada();
      final b = camada();
      expect(identical(a.tileProvider, b.tileProvider), isFalse);
    });

    test('a chave é codificada na URL (defesa extra)', () {
      final fonte = MapTileSource.maptiler('a b');
      expect(_url(camada(fonte: fonte)), endsWith('?key=a+b'));
    });

    test('falha de rede avisa a UI sem expor URL nem chave', () async {
      var avisos = 0;
      final erros = <Object>[];
      final cliente = criarClienteDeTilesParaTeste(
        MockClient(
          (request) async =>
              throw http.ClientException('falhou ${request.url}', request.url),
        ),
        () => avisos++,
        fechaOInterno: true,
      );
      addTearDown(cliente.close);
      try {
        await cliente.get(
          Uri.parse('https://api.maptiler.com/maps/x/1/1/1.png?key=$_chave'),
        );
      } on Object catch (e) {
        erros.add(e);
      }

      expect(avisos, 1);
      expect(erros, hasLength(1));
      expect(erros.single.toString(), isNot(contains(_chave)));
      expect(erros.single.toString(), isNot(contains('maptiler')));
    });

    test('status 403 avisa a UI (chave recusada) sem registrar log', () async {
      var avisos = 0;
      final saidas = <String>[];
      final original = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {
        if (message != null) saidas.add(message);
      };
      addTearDown(() => debugPrint = original);
      final cliente = criarClienteDeTilesParaTeste(
        MockClient((request) async => http.Response('', 403)),
        () => avisos++,
        fechaOInterno: true,
      );
      addTearDown(cliente.close);

      await cliente.get(Uri.parse('https://api.maptiler.com/x?key=$_chave'));

      expect(avisos, 1);
      expect(saidas.join(), isNot(contains(_chave)));
    });

    test('redirecionamento 302 não é seguido e conta como falha', () async {
      var avisos = 0;
      final seguiu = <bool>[];
      final cliente = criarClienteDeTilesParaTeste(
        MockClient((request) async {
          seguiu.add(request.followRedirects);
          return http.Response(
            '',
            302,
            headers: {'location': 'https://outro.example/tile.png'},
          );
        }),
        () => avisos++,
        fechaOInterno: true,
      );
      addTearDown(cliente.close);

      final resposta = await cliente.get(
        Uri.parse('https://api.maptiler.com/x?key=$_chave'),
      );

      expect(seguiu, [false]);
      expect(resposta.statusCode, 302);
      expect(avisos, 1);
    });
  });

  group('MapTileSource.paraChave e mapTileSourceProvider', () {
    test('sem chave (nula ou vazia) cai no OSM de demonstração', () {
      expect(MapTileSource.paraChave(null), same(MapTileSource.openStreetMap));
      expect(MapTileSource.paraChave(''), same(MapTileSource.openStreetMap));
      expect(
        MapTileSource.openStreetMap.attribution,
        '© OpenStreetMap contributors',
      );
    });

    test('com chave entrega o MapTiler', () {
      final fonte = MapTileSource.paraChave(_chave);
      expect(fonte.urlTemplate, kMapTilerTileUrlTemplate);
      expect(fonte.attribution, kMapTilerAttribution);
      expect(fonte.retina, isTrue);
    });

    test('o provider usa o OSM quando MAP_TILE_KEY não foi definido', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(
        container.read(mapTileSourceProvider),
        same(MapTileSource.openStreetMap),
      );
    });
  });
}
