import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:mocktail/mocktail.dart';

import 'package:repara/features/map/data/map_tile_source.dart';

import '../../../helpers/fakes/fake_tile_provider.dart';

class _MockHttpClient extends Mock implements HttpClient {}

class _FakeTileImage extends Fake implements TileImage {}

/// Cliente que só registra se foi fechado.
class _ClienteRastreado extends http.BaseClient {
  bool fechado = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      throw UnimplementedError();

  @override
  void close() => fechado = true;
}

/// [HttpOverrides] que conta cada cliente HTTP criado e faz toda conexão falhar
/// como se estivesse sem rede. Nenhum pedido sai do processo.
class _SemRede extends HttpOverrides {
  int clientesCriados = 0;
  int tentativasDeConexao = 0;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    clientesCriados++;
    final cliente = _MockHttpClient();
    when(() => cliente.openUrl(any(), any())).thenAnswer((_) {
      tentativasDeConexao++;
      throw const SocketException('sem rede (simulado)');
    });
    return cliente;
  }
}

/// Mapa mínimo só com a camada de tiles da [source].
Widget _mapa(MapTileSource source, VoidCallback onTileFailure) {
  return MaterialApp(
    home: SizedBox(
      width: 300,
      height: 300,
      child: FlutterMap(
        options: const MapOptions(
          initialCenter: LatLng(-30.0346, -51.2177),
          initialZoom: 16,
        ),
        children: [source.criarTileLayer(onTileFailure: onTileFailure)],
      ),
    ),
  );
}

/// Executa [corpo] capturando tudo o que passa por `debugPrint`. Restaura o
/// original antes de devolver (o flutter_test exige as variáveis de debug do
/// foundation intactas ao fim do teste).
Future<List<String>> _capturandoDebugPrint(
  Future<void> Function() corpo,
) async {
  final saidas = <String>[];
  final original = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {
    if (message != null) saidas.add(message);
  };
  try {
    await corpo();
  } finally {
    debugPrint = original;
  }
  return saidas;
}

void _expectSemUrlDeTile(List<String> saidas) {
  for (final saida in saidas) {
    expect(saida, isNot(contains('tile.openstreetmap.org')));
    expect(saida, isNot(contains('/{z}/')));
    expect(saida, isNot(contains('https://')));
  }
}

void main() {
  setUpAll(() {
    registerFallbackValue(Uri());
  });

  group('MapTileSource.openStreetMap', () {
    const source = MapTileSource.openStreetMap;

    test('o template é HTTPS, sem subdomínio {s}, com z/x/y', () {
      expect(source.urlTemplate, startsWith('https://'));
      expect(source.urlTemplate, isNot(contains('{s}')));
      expect(
        source.urlTemplate,
        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      );
    });

    test('tem atribuição, id do app e limites de zoom de 4 a 19', () {
      expect(source.attribution, '© OpenStreetMap contributors');
      expect(source.userAgentPackageName, 'com.example.repara');
      expect(source.minZoom, 4);
      expect(source.maxZoom, 19);
      expect(source.maxNativeZoom, 19);
    });

    test('o provedor real é NetworkTileProvider com cache em disco desligado '
        'e exceções silenciadas', () {
      final provider = source.criarTileProvider(() {});
      addTearDown(provider.dispose);

      expect(provider, isA<NetworkTileProvider>());
      final rede = provider as NetworkTileProvider;
      expect(rede.cachingProvider, isA<DisabledMapCachingProvider>());
      expect(rede.cachingProvider!.isSupported, isFalse);
      expect(rede.silenceExceptions, isTrue);
    });

    test('cada chamada cria um provedor novo (o TileLayer faz dispose)', () {
      final a = source.criarTileProvider(() {});
      final b = source.criarTileProvider(() {});
      addTearDown(a.dispose);
      addTearDown(b.dispose);

      expect(identical(a, b), isFalse);
    });

    test('mapTileSourceProvider entrega a fonte do OSM por padrão', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(
        container.read(mapTileSourceProvider),
        same(MapTileSource.openStreetMap),
      );
    });

    testWidgets('o TileLayer leva o User-Agent com o id do app', (
      tester,
    ) async {
      final overrides = _SemRede();
      HttpOverrides.global = overrides;
      addTearDown(() => HttpOverrides.global = null);

      final camada = source.criarTileLayer(onTileFailure: () {});
      addTearDown(camada.tileProvider.dispose);

      expect(
        camada.tileProvider.headers['User-Agent'],
        'flutter_map (com.example.repara)',
      );
      expect(camada.urlTemplate, source.urlTemplate);
      expect(camada.maxNativeZoom, 19);
      expect(overrides.tentativasDeConexao, 0);
    });
  });

  group('aparência e carga dos tiles (AC-16)', () {
    const source = MapTileSource.openStreetMap;

    TileLayer camada({
      MapTileSource fonte = source,
      bool reduzirAnimacoes = false,
    }) {
      final layer = fonte.criarTileLayer(
        onTileFailure: () {},
        reduzirAnimacoes: reduzirAnimacoes,
      );
      addTearDown(layer.tileProvider.dispose);
      return layer;
    }

    test('os tiles aparecem com fade-in', () {
      expect(source.tileDisplay, isA<FadeInTileDisplay>());
      expect(camada().tileDisplay, isA<FadeInTileDisplay>());
    });

    test('reduzirAnimacoes troca o fade por exibição instantânea', () {
      expect(
        camada(reduzirAnimacoes: true).tileDisplay,
        isA<InstantaneousTileDisplay>(),
      );
    });

    test('sem pré-carga além da tela (panBuffer 0)', () {
      expect(source.panBuffer, 0);
      expect(camada().panBuffer, 0);
    });

    test('sem retina simulada', () {
      final layer = camada();
      expect(source.retina, isFalse);
      expect(layer.resolvedRetinaMode, RetinaMode.disabled);
      expect(layer.urlTemplate, isNot(contains('{r}')));
    });

    test('sem filtro de cor (tileFilter nulo) e o pedido não muda', () {
      expect(source.tileFilter, isNull);
      expect(MapTileSource.openStreetMap.tileFilter, isNull);
      expect(camada().urlTemplate, kOsmTileUrlTemplate);
    });

    test('fonte sem filtro não define tileBuilder', () {
      final layer = camada(fonte: fakeTileSource());
      expect(layer.tileBuilder, isNull);
    });

    testWidgets('o tileBuilder envolve o tile no filtro, sem tocar na imagem', (
      tester,
    ) async {
      const filtro = ColorFilter.matrix(<double>[
        1, 0, 0, 0, 0, //
        0, 1, 0, 0, 0, //
        0, 0, 1, 0, 0, //
        0, 0, 0, 1, 0, //
      ]);
      final layer = camada(
        fonte: MapTileSource(
          urlTemplate: kOsmTileUrlTemplate,
          userAgentPackageName: kMapUserAgentPackageName,
          attribution: kOsmAttribution,
          criarTileProvider: (_) => FakeTileProvider(),
          tileFilter: filtro,
        ),
      );
      expect(layer.tileBuilder, isNotNull);
      const filho = SizedBox(key: Key('tile'));
      late Widget resultado;
      await tester.pumpWidget(
        Builder(
          builder: (context) {
            resultado = layer.tileBuilder!(context, filho, _FakeTileImage());
            return resultado;
          },
        ),
      );

      final filtrado = resultado as ColorFiltered;
      expect(filtrado.colorFilter, filtro);
      expect(filtrado.child, same(filho));
    });

    testWidgets(
      'renderizado, o mapa desenha tiles com o filtro da fonte sem rede',
      (tester) async {
        const filtro = ColorFilter.matrix(<double>[
          1, 0, 0, 0, 0, //
          0, 1, 0, 0, 0, //
          0, 0, 1, 0, 0, //
          0, 0, 0, 1, 0, //
        ]);
        final fonte = MapTileSource(
          urlTemplate: kOsmTileUrlTemplate,
          userAgentPackageName: kMapUserAgentPackageName,
          attribution: kOsmAttribution,
          criarTileProvider: (_) => FakeTileProvider(),
          tileDisplay: const TileDisplay.instantaneous(),
          tileFilter: filtro,
        );
        await tester.pumpWidget(_mapa(fonte, () {}));
        await tester.pump();

        expect(
          find.byWidgetPredicate(
            (w) => w is ColorFiltered && w.colorFilter == filtro,
          ),
          findsWidgets,
        );
      },
    );
  });

  group('FakeTileProvider', () {
    testWidgets('renderiza tiles sem nenhuma conexão HTTP', (tester) async {
      final overrides = _SemRede();
      HttpOverrides.global = overrides;
      addTearDown(() => HttpOverrides.global = null);
      final provider = FakeTileProvider();
      var falhas = 0;

      await tester.pumpWidget(
        _mapa(fakeTileSource(criarTileProvider: () => provider), () {
          falhas++;
        }),
      );
      await tester.pumpAndSettle();

      expect(provider.pedidos, greaterThan(0));
      expect(falhas, 0);
      expect(overrides.tentativasDeConexao, 0);
      expect(tester.takeException(), isNull);
    });
  });

  group('errorTileCallback', () {
    testWidgets('com tiles que falham notifica a UI e não loga a URL', (
      tester,
    ) async {
      final provider = FakeFailingTileProvider();
      var falhas = 0;

      final saidas = await _capturandoDebugPrint(() async {
        await tester.pumpWidget(
          _mapa(fakeTileSource(criarTileProvider: () => provider), () {
            falhas++;
          }),
        );
        await tester.pumpAndSettle();
      });

      expect(provider.pedidos, greaterThan(0));
      expect(falhas, greaterThan(0));
      _expectSemUrlDeTile(saidas);
      expect(tester.takeException(), isNull);
    });

    testWidgets('o provedor real, sem rede, silencia o erro: sem log, sem '
        'exceção e sem URL', (tester) async {
      final overrides = _SemRede();
      HttpOverrides.global = overrides;
      addTearDown(() => HttpOverrides.global = null);

      var falhas = 0;

      // O cliente HTTP é criado junto com o provedor, já sob o override.
      final saidas = await _capturandoDebugPrint(() async {
        await tester.pumpWidget(
          _mapa(MapTileSource.openStreetMap, () {
            falhas++;
          }),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
      });

      expect(overrides.clientesCriados, greaterThan(0));
      expect(overrides.tentativasDeConexao, greaterThan(1));
      // Muitos tiles falharam, mas a UI é avisada uma única vez (debounce).
      expect(falhas, 1);
      _expectSemUrlDeTile(saidas);
      expect(tester.takeException(), isNull);
    });
  });

  group('ciclo de vida do cliente de tiles', () {
    http.Request pedido() => http.Request(
      'GET',
      Uri.parse('https://tile.openstreetmap.org/16/1/2.png'),
    );

    test('RequestAbortedException não avisa e é relançada', () async {
      var avisos = 0;
      final cliente = criarClienteDeTilesParaTeste(
        MockClient((_) async => throw http.RequestAbortedException()),
        () => avisos++,
        fechaOInterno: true,
      );

      await expectLater(
        cliente.send(pedido()),
        throwsA(isA<http.RequestAbortedException>()),
      );
      expect(avisos, 0);
    });

    test('falha real com texto "closed" ainda avisa (sem heurística de '
        'texto)', () async {
      var avisos = 0;
      final cliente = criarClienteDeTilesParaTeste(
        MockClient(
          (_) async => throw http.ClientException(
            'Connection closed before full header was received',
          ),
        ),
        () => avisos++,
        fechaOInterno: true,
      );

      await expectLater(
        cliente.send(pedido()),
        throwsA(isA<http.ClientException>()),
      );
      expect(avisos, 1);
    });

    test('close fecha o cliente interno só quando ele é do wrapper', () {
      final proprio = _ClienteRastreado();
      criarClienteDeTilesParaTeste(proprio, () {}, fechaOInterno: true).close();
      expect(proprio.fechado, isTrue);

      final injetado = _ClienteRastreado();
      criarClienteDeTilesParaTeste(
        injetado,
        () {},
        fechaOInterno: false,
      ).close();
      expect(injetado.fechado, isFalse);
    });

    test('depois do close as falhas não avisam', () async {
      var avisos = 0;
      final cliente = criarClienteDeTilesParaTeste(
        MockClient((_) async => http.Response('', 503)),
        () => avisos++,
        fechaOInterno: false,
      )..close();

      await cliente.send(pedido());
      expect(avisos, 0);

      final comErro = criarClienteDeTilesParaTeste(
        MockClient((_) async => throw const SocketException('falha')),
        () => avisos++,
        fechaOInterno: false,
      )..close();
      await expectLater(
        comErro.send(pedido()),
        throwsA(isA<http.ClientException>()),
      );
      expect(avisos, 0);
    });

    test('o erro relançado não carrega host nem URL', () async {
      final cliente = criarClienteDeTilesParaTeste(
        MockClient(
          (_) async => throw const SocketException(
            'Failed host lookup: tile.openstreetmap.org',
          ),
        ),
        () {},
        fechaOInterno: true,
      );

      Object? capturado;
      try {
        await cliente.send(pedido());
      } on Object catch (erro) {
        capturado = erro;
      }

      expect(capturado, isA<http.ClientException>());
      final texto = capturado.toString();
      final mensagem = (capturado! as http.ClientException).message;
      for (final t in [texto, mensagem]) {
        expect(t, isNot(contains('openstreetmap')));
        expect(t, isNot(contains('https://')));
        expect(t, isNot(contains('tile.')));
      }
    });
  });

  group('falhas reais do cliente HTTP (aviso de mapa sem internet)', () {
    var falhas = 0;
    final pedidos = <http.BaseRequest>[];
    void falhou() => falhas++;

    /// Monta o mapa com a fonte real e [cliente] injetado, espera o async real
    /// terminar e devolve o que passou por `debugPrint`.
    Future<List<String>> montar(WidgetTester tester, http.Client cliente) {
      final source = MapTileSource.openStreetMapComCliente(cliente);
      return _capturandoDebugPrint(() async {
        await tester.pumpWidget(_mapa(source, falhou));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
      });
    }

    setUp(() {
      // Tiles de um teste anterior (mesma URL) vêm do cache de imagens e não
      // chegariam ao cliente.
      TestWidgetsFlutterBinding.ensureInitialized();
      PaintingBinding.instance.imageCache.clear();
      falhas = 0;
      pedidos.clear();
    });

    testWidgets('SocketException avisa a UI uma vez, sem log, sem URL e sem '
        'exceção', (tester) async {
      final cliente = MockClient((request) async {
        pedidos.add(request);
        throw const SocketException('sem rede (simulado)');
      });

      final saidas = await montar(tester, cliente);

      expect(pedidos.length, greaterThan(1));
      expect(falhas, 1);
      _expectSemUrlDeTile(saidas);
      expect(tester.takeException(), isNull);
    });

    for (final status in [403, 503]) {
      testWidgets('status $status avisa a UI, sem log nem exceção', (
        tester,
      ) async {
        final cliente = MockClient((request) async {
          pedidos.add(request);
          return http.Response('', status);
        });

        final saidas = await montar(tester, cliente);

        expect(pedidos.length, greaterThan(1));
        expect(falhas, 1);
        _expectSemUrlDeTile(saidas);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('sucesso (200 com PNG) não avisa e o tile renderiza', (
      tester,
    ) async {
      final cliente = MockClient((request) async {
        pedidos.add(request);
        return http.Response.bytes(
          pngUmPixelParaTestes,
          200,
          headers: {'content-type': 'image/png'},
        );
      });

      final saidas = await montar(tester, cliente);

      expect(pedidos, isNotEmpty);
      expect(falhas, 0);
      expect(find.byType(RawImage), findsWidgets);
      _expectSemUrlDeTile(saidas);
      expect(tester.takeException(), isNull);
    });

    testWidgets('os pedidos levam o User-Agent do app e só vão ao host de '
        'tiles', (tester) async {
      final cliente = MockClient((request) async {
        pedidos.add(request);
        return http.Response('', 503);
      });

      await montar(tester, cliente);

      expect(pedidos, isNotEmpty);
      for (final pedido in pedidos) {
        expect(
          pedido.headers['User-Agent'],
          'flutter_map (com.example.repara)',
        );
        expect(pedido.url.scheme, 'https');
        expect(pedido.url.host, 'tile.openstreetmap.org');
      }
    });

    testWidgets(
      'depois de um sucesso o aviso volta a disparar numa nova falha',
      (tester) async {
        var status = 503;
        final cliente = MockClient((request) async {
          pedidos.add(request);
          if (status >= 400) return http.Response('', status);
          return http.Response.bytes(pngUmPixelParaTestes, 200);
        });
        final source = MapTileSource.openStreetMapComCliente(cliente);
        final camada = source.criarTileLayer(onTileFailure: falhou);
        addTearDown(camada.tileProvider.dispose);

        Future<void> carregar(int x) async {
          final imagem = camada.tileProvider.getImageWithCancelLoadingSupport(
            TileCoordinates(x, 1, 3),
            camada,
            Completer<void>().future,
          );
          final stream = imagem.resolve(ImageConfiguration.empty);
          final listener = ImageStreamListener((_, _) {}, onError: (_, _) {});
          stream.addListener(listener);
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 200)),
          );
          stream.removeListener(listener);
        }

        await carregar(1);
        await carregar(2);
        expect(falhas, 1); // segunda falha seguida: sem novo aviso

        status = 200;
        await carregar(3);
        expect(falhas, 1);

        status = 503;
        await carregar(4);
        expect(falhas, 2); // o sucesso reiniciou o ciclo
      },
    );
  });
}
