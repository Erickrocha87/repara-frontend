import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/map/data/map_tile_source.dart';
import 'package:repara/features/map/presentation/latlng.dart';
import 'package:repara/features/map/presentation/widgets/map_marker.dart';
import 'package:repara/features/map/presentation/widgets/repara_map_view.dart';

import '../../../../helpers/fakes/fake_tile_provider.dart';
import '../../../../helpers/test_screen.dart';

const _origem = Coordenada(latitude: -30.0277, longitude: -51.2287);

/// Faixa ocupada simulada em 360 x 640: pill no topo e sheet + CTA na base.
const _ocupado = EdgeInsets.only(top: 130, bottom: 270);

DemandaProxima _demanda(String id, {double dLat = 0, double dLng = 0}) {
  final base = kFixturesDemandas.first;
  return DemandaProxima(
    id: id,
    categoria: base.categoria,
    tituloExibicao: base.tituloExibicao,
    enderecoFormatado: 'Local de demonstração',
    relatos: base.relatos,
    distanciaMetros: 10,
    status: base.status,
    posicaoMapa: Coordenada(
      latitude: _origem.latitude + dLat,
      longitude: _origem.longitude + dLng,
    ),
  );
}

/// Três pinos espalhados em torno da origem, dentro da tela em zoom 16.
List<DemandaProxima> _tresDemandas() => [
  _demanda('a', dLat: 0.0005, dLng: -0.0012),
  _demanda('b'),
  _demanda('c', dLat: -0.0006, dLng: 0.0015),
];

class _Harness {
  _Harness(this.controller);

  final ReparaMapController controller;

  /// Monta a página de teste com [origem], [ocupado] e [baseCoberta] (mesma
  /// estrutura, para o `State` do mapa ser reaproveitado ao mudar algum deles).
  late Widget Function(
    Coordenada origem, {
    EdgeInsets? ocupado,
    double? baseCoberta,
  })
  construir;
  int centralizar = 0;
  int prontos = 0;
  final List<String> toques = [];
}

Future<_Harness> _pump(
  WidgetTester tester, {
  MapTileSource? fonte,
  List<DemandaProxima> demandas = const [],
  String? selectedId,
  Coordenada? ultimaLeitura,
  double? precisao,
  Coordenada origem = _origem,
  double textScale = 1.0,
  EdgeInsets ocupado = _ocupado,
}) async {
  useTestScreen(tester, size: kSmallPhoneScreen, textScale: textScale);
  final controller = ReparaMapController();
  addTearDown(controller.dispose);
  final harness = _Harness(controller);
  final tileSource = fonte ?? fakeTileSource();
  final ocupadoInicial = ocupado;
  Widget app(
    Coordenada origemAtual, {
    EdgeInsets? ocupado,
    double? baseCoberta,
  }) {
    final faixa = ocupado ?? ocupadoInicial;
    return MaterialApp(
      theme: ThemeData.light(),
      home: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(
              child: ReparaMapView(
                tileSource: tileSource,
                origem: origemAtual,
                demandas: demandas,
                selectedId: selectedId,
                ultimaLeitura: ultimaLeitura,
                precisaoMetros: precisao,
                ocupado: faixa,
                baseCoberta: baseCoberta,
                controller: controller,
                onMarkerTap: harness.toques.add,
                onCentralizar: () => harness.centralizar++,
                onPronto: () => harness.prontos++,
              ),
            ),
            // Widgets da página que cobrem o mapa (pill e sheet + CTA).
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: faixa.top,
              child: const ColoredBox(color: Color(0x33000000)),
            ),
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              height: faixa.bottom,
              child: const ColoredBox(color: Color(0x33000000)),
            ),
          ],
        ),
      ),
    );
  }

  harness.construir = app;
  await tester.pumpWidget(app(origem));
  await tester.pump();
  return harness;
}

Offset _origemDoMapa(WidgetTester tester) =>
    tester.getTopLeft(find.byType(FlutterMap));

Offset _pontaEsperada(WidgetTester tester, _Harness h, Coordenada c) =>
    _origemDoMapa(tester) +
    h.controller.camera.latLngToScreenOffset(c.toLatLng());

Finder _pino(String id) =>
    find.byWidgetPredicate((w) => w is MapMarker && w.demand.id == id);

void _esperaPontaNaCoordenada(
  WidgetTester tester,
  _Harness h,
  DemandaProxima d,
) {
  final ponta = tester.getRect(_pino(d.id)).bottomCenter;
  final esperada = _pontaEsperada(tester, h, d.posicaoMapa);
  expect(
    (ponta - esperada).distance,
    lessThanOrEqualTo(1.0),
    reason: 'ponta do pino ${d.id} deve cair na coordenada projetada',
  );
}

void main() {
  group('mapa e câmera', () {
    testWidgets('renderiza tiles falsos sem rede', (tester) async {
      late FakeTileProvider provider;
      await _pump(
        tester,
        fonte: fakeTileSource(
          criarTileProvider: () => provider = FakeTileProvider(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(TileLayer), findsOneWidget);
      expect(provider.pedidos, greaterThan(0));
      expect(tester.takeException(), isNull);
    });

    testWidgets('começa em zoom 16 com a origem no centro da faixa visível', (
      tester,
    ) async {
      final h = await _pump(tester);

      final camera = h.controller.camera;
      expect(camera.zoom, ReparaMapView.zoomInicial);
      expect(camera.rotation, 0);
      final tela = camera.latLngToScreenOffset(_origem.toLatLng());
      // Faixa: de y=130 a y=640-270=370, centro em y=250; x no meio.
      expect(tela.dx, closeTo(180, 1));
      expect(tela.dy, closeTo(250, 1));
    });

    testWidgets('rotação desligada e zoom de 4 a 19', (tester) async {
      await _pump(tester);

      final opcoes = tester.widget<FlutterMap>(find.byType(FlutterMap)).options;
      final flags = opcoes.interactionOptions.flags;
      expect(flags & InteractiveFlag.rotate, 0);
      expect(flags & InteractiveFlag.drag, isNot(0));
      expect(flags & InteractiveFlag.pinchZoom, isNot(0));
      expect(flags & InteractiveFlag.doubleTapZoom, isNot(0));
      expect(opcoes.minZoom, 4);
      expect(opcoes.maxZoom, 19);
    });

    testWidgets('arrastar muda o centro da câmera', (tester) async {
      final h = await _pump(tester);
      final antes = h.controller.camera.center;

      await tester.dragFrom(const Offset(180, 250), const Offset(-80, 0));
      await tester.pumpAndSettle();

      final depois = h.controller.camera.center;
      expect(depois.longitude, greaterThan(antes.longitude));
      expect(depois.latitude, closeTo(antes.latitude, 1e-6));
      expect(h.controller.camera.zoom, 16);
    });

    testWidgets('pinça aumenta o zoom e a rotação continua 0', (tester) async {
      final h = await _pump(tester);

      final g1 = await tester.startGesture(const Offset(150, 250));
      final g2 = await tester.startGesture(const Offset(210, 250));
      for (var i = 0; i < 10; i++) {
        await g1.moveBy(const Offset(-8, -2));
        await g2.moveBy(const Offset(8, 2));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await g1.up();
      await g2.up();
      await tester.pumpAndSettle();

      expect(h.controller.camera.zoom, greaterThan(16));
      expect(h.controller.camera.rotation, 0);
    });

    testWidgets('duplo toque aproxima o mapa', (tester) async {
      final h = await _pump(tester);

      await tester.tapAt(const Offset(180, 250));
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tapAt(const Offset(180, 250));
      await tester.pumpAndSettle();

      expect(h.controller.camera.zoom, greaterThan(16));
    });

    testWidgets('mudar a origem leva a câmera até ela em zoom 16', (
      tester,
    ) async {
      final h = await _pump(tester);
      await tester.tap(find.byTooltip('Aproximar'));
      await tester.pumpAndSettle();
      expect(h.controller.camera.zoom, 17);

      const nova = Coordenada(latitude: -23.55, longitude: -46.63);
      await tester.pumpWidget(h.construir(nova));
      await tester.pumpAndSettle();

      final camera = h.controller.camera;
      expect(camera.zoom, 16);
      final tela = camera.latLngToScreenOffset(nova.toLatLng());
      expect(tela.dx, closeTo(180, 1));
      expect(tela.dy, closeTo(250, 1));
    });
  });

  group('controles', () {
    testWidgets('têm tooltip em pt-BR e alvo de pelo menos 48 dp', (
      tester,
    ) async {
      await _pump(tester);

      for (final dica in ['Aproximar', 'Afastar', 'Centralizar no meu local']) {
        final botao = find.byTooltip(dica);
        expect(botao, findsOneWidget, reason: dica);
        final tamanho = tester.getSize(botao);
        expect(tamanho.width, greaterThanOrEqualTo(48), reason: dica);
        expect(tamanho.height, greaterThanOrEqualTo(48), reason: dica);
      }
    });

    testWidgets('anunciam o rótulo para leitores de tela', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester);

      expect(find.bySemanticsLabel('Aproximar'), findsOneWidget);
      expect(find.bySemanticsLabel('Afastar'), findsOneWidget);
      expect(find.bySemanticsLabel('Centralizar no meu local'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('Aproximar e Afastar mudam o zoom e respeitam 4 a 19', (
      tester,
    ) async {
      final h = await _pump(tester);

      await tester.tap(find.byTooltip('Aproximar'));
      await tester.pumpAndSettle();
      expect(h.controller.camera.zoom, 17);

      await tester.tap(find.byTooltip('Afastar'));
      await tester.pumpAndSettle();
      expect(h.controller.camera.zoom, 16);

      for (var i = 0; i < 5; i++) {
        await tester.tap(find.byTooltip('Aproximar'));
        await tester.pumpAndSettle();
      }
      expect(h.controller.camera.zoom, 19);

      for (var i = 0; i < 20; i++) {
        await tester.tap(find.byTooltip('Afastar'));
        await tester.pumpAndSettle();
      }
      expect(h.controller.camera.zoom, 4);
    });

    testWidgets('Centralizar chama o callback sem mexer na câmera', (
      tester,
    ) async {
      final h = await _pump(tester);
      final antes = h.controller.camera.center;

      await tester.tap(find.byTooltip('Centralizar no meu local'));
      await tester.pumpAndSettle();

      expect(h.centralizar, 1);
      expect(h.controller.camera.center, antes);
    });
  });

  group('pinos', () {
    testWidgets('a ponta fica na coordenada e acompanha pan e zoom', (
      tester,
    ) async {
      final demandas = _tresDemandas();
      final h = await _pump(tester, demandas: demandas);
      expect(find.byType(MapMarker), findsNWidgets(3));
      for (final d in demandas) {
        _esperaPontaNaCoordenada(tester, h, d);
      }

      // Pan (num ponto sem pino).
      final centroAntes = h.controller.camera.center;
      await tester.dragFrom(const Offset(40, 330), const Offset(30, -20));
      await tester.pumpAndSettle();
      expect(h.controller.camera.center, isNot(centroAntes));
      expect(find.byType(MapMarker), findsNWidgets(3));
      for (final d in demandas) {
        _esperaPontaNaCoordenada(tester, h, d);
      }

      // Zoom.
      await tester.tap(find.byTooltip('Afastar'));
      await tester.pumpAndSettle();
      expect(h.controller.camera.zoom, 15);
      expect(find.byType(MapMarker), findsNWidgets(3));
      for (final d in demandas) {
        _esperaPontaNaCoordenada(tester, h, d);
      }
    });

    testWidgets('o selecionado é desenhado por último', (tester) async {
      await _pump(tester, demandas: _tresDemandas(), selectedId: 'a');

      final ordem = tester
          .widgetList<MapMarker>(find.byType(MapMarker))
          .map((m) => m.demand.id)
          .toList();
      expect(ordem.last, 'a');
      expect(ordem, hasLength(3));
      expect(tester.widget<MapMarker>(_pino('a')).selected, isTrue);
      expect(tester.widget<MapMarker>(_pino('b')).selected, isFalse);
    });

    testWidgets('tocar no pino chama onMarkerTap com o id', (tester) async {
      final h = await _pump(tester, demandas: _tresDemandas());

      await tester.tap(_pino('b'));
      await tester.pump();

      expect(h.toques, ['b']);
    });

    testWidgets('rótulo semântico termina em "; Demonstração" e não tem '
        'coordenadas', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(
        tester,
        demandas: _tresDemandas(),
        ultimaLeitura: const Coordenada(
          latitude: -30.027712,
          longitude: -51.228734,
        ),
        precisao: 20,
      );

      final rotulo = tester.getSemantics(_pino('b')).label;
      expect(rotulo, endsWith('; Demonstração'));

      // Nenhum nó semântico da árvore traz coordenadas (do usuário ou dos
      // pinos).
      expect(rotulo, isNot(matches(RegExp(r'\d{1,3}[.,]\d{3,}'))));
      expect(
        find.bySemanticsLabel(RegExp(r'-?\d{1,3}[.,]\d{3,}')),
        findsNothing,
      );
      expect(find.bySemanticsLabel(RegExp(r'-30\.0|-51\.2')), findsNothing);
      handle.dispose();
    });
  });

  group('ponto do usuário', () {
    testWidgets('não aparece sem leitura', (tester) async {
      await _pump(tester);

      expect(find.byType(CircleLayer), findsNothing);
    });

    testWidgets('aparece com leitura: halo em metros, anel e ponto', (
      tester,
    ) async {
      await _pump(tester, ultimaLeitura: _origem, precisao: 35);

      final camada = tester.widget<CircleLayer>(find.byType(CircleLayer));
      final emMetros = camada.circles.where((c) => c.useRadiusInMeter);
      expect(emMetros, hasLength(1));
      expect(emMetros.single.radius, 35);
      expect(camada.circles, hasLength(4));
    });

    testWidgets('sem precisão só há o ponto e seu halo fixo', (tester) async {
      await _pump(tester, ultimaLeitura: _origem);

      final camada = tester.widget<CircleLayer>(find.byType(CircleLayer));
      expect(camada.circles.where((c) => c.useRadiusInMeter), isEmpty);
      expect(camada.circles, hasLength(3));
    });
  });

  group('atribuição', () {
    for (final escala in [1.0, 1.3, 2.0]) {
      testWidgets('visível e sem sobreposição em 360x640 (texto x$escala)', (
        tester,
      ) async {
        await _pump(tester, textScale: escala);

        final atribuicao = find.text(kOsmAttribution);
        expect(atribuicao, findsOneWidget);
        final rect = tester.getRect(atribuicao);
        final tela = tester.getRect(find.byType(FlutterMap));

        // Dentro do mapa, acima do sheet colapsado + CTA e abaixo do topo.
        expect(rect.left, greaterThanOrEqualTo(tela.left));
        expect(rect.right, lessThanOrEqualTo(tela.right));
        expect(rect.bottom, lessThanOrEqualTo(tela.bottom - _ocupado.bottom));
        expect(rect.top, greaterThanOrEqualTo(_ocupado.top));

        for (final dica in [
          'Aproximar',
          'Afastar',
          'Centralizar no meu local',
        ]) {
          final controle = tester.getRect(find.byTooltip(dica));
          expect(
            controle.overlaps(rect),
            isFalse,
            reason: 'atribuição não pode ser coberta por "$dica"',
          );
          // Os controles também ficam dentro da faixa visível.
          expect(controle.top, greaterThanOrEqualTo(_ocupado.top));
          expect(
            controle.bottom,
            lessThanOrEqualTo(tela.bottom - _ocupado.bottom),
          );
        }
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('segue visível mesmo com o aviso de tiles e pinos', (
      tester,
    ) async {
      await _pump(
        tester,
        fonte: fakeFailingTileSource(),
        demandas: _tresDemandas(),
        textScale: 2.0,
      );
      await tester.pumpAndSettle();

      expect(find.text(kOsmAttribution), findsOneWidget);
      expect(find.text(ReparaMapView.avisoTilesIndisponiveis), findsOneWidget);
      final aviso = tester.getRect(
        find.text(ReparaMapView.avisoTilesIndisponiveis),
      );
      expect(
        aviso.overlaps(tester.getRect(find.text(kOsmAttribution))),
        isFalse,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('falha de tiles', () {
    testWidgets('mostra um aviso discreto e o mapa segue de pé', (
      tester,
    ) async {
      await _pump(
        tester,
        fonte: fakeFailingTileSource(),
        demandas: _tresDemandas(),
        ultimaLeitura: _origem,
        precisao: 20,
      );
      await tester.pumpAndSettle();

      expect(find.text(ReparaMapView.avisoTilesIndisponiveis), findsOneWidget);
      expect(find.byType(MapMarker), findsNWidgets(3));
      expect(find.byType(CircleLayer), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('o aviso some ao ser dispensado e não se repete sem novas '
        'falhas', (tester) async {
      await _pump(tester, fonte: fakeFailingTileSource());
      await tester.pumpAndSettle();
      final aviso = find.text(ReparaMapView.avisoTilesIndisponiveis);
      expect(aviso, findsOneWidget);

      await tester.tap(aviso);
      await tester.pumpAndSettle();
      expect(aviso, findsNothing);

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(aviso, findsNothing);
    });

    testWidgets('com tiles normais não há aviso', (tester) async {
      await _pump(tester);
      await tester.pumpAndSettle();

      expect(find.text(ReparaMapView.avisoTilesIndisponiveis), findsNothing);
    });
  });

  group('enquadramento por controller', () {
    testWidgets('mostrarPino deixa o pino inteiro na faixa visível', (
      tester,
    ) async {
      final longe = _demanda('longe', dLat: 0.002, dLng: 0.003);
      final h = await _pump(tester, demandas: [longe]);

      h.controller.mostrarPino(longe.posicaoMapa);
      await tester.pumpAndSettle();

      final ponta = tester.getRect(_pino('longe')).bottomCenter;
      final caixa = tester.getRect(_pino('longe'));
      expect(caixa.top, greaterThanOrEqualTo(_ocupado.top));
      expect(ponta.dy, lessThanOrEqualTo(640 - _ocupado.bottom));
      _esperaPontaNaCoordenada(tester, h, longe);
      // Caixa centralizada na faixa (130 a 370): centro em y=250.
      expect(caixa.center.dy, closeTo(250, 1));
      expect(ponta.dx, closeTo(180, 1));
    });

    testWidgets('centralizarEm sem animação salta e mantém o zoom', (
      tester,
    ) async {
      final h = await _pump(tester);
      await tester.tap(find.byTooltip('Aproximar'));
      await tester.pumpAndSettle();

      const alvo = Coordenada(latitude: -30.03, longitude: -51.22);
      h.controller.centralizarEm(alvo, animado: false);
      await tester.pump();

      final camera = h.controller.camera;
      expect(camera.zoom, 17);
      final tela = camera.latLngToScreenOffset(alvo.toLatLng());
      expect(tela.dy, closeTo(250, 1));
      expect(tela.dx, closeTo(180, 1));
    });

    testWidgets('faixa simétrica enquadra a origem no centro do widget', (
      tester,
    ) async {
      final h = await _pump(
        tester,
        ocupado: const EdgeInsets.only(top: 100, bottom: 100),
      );

      final tela = h.controller.camera.latLngToScreenOffset(_origem.toLatLng());
      // Faixa simétrica: centro do widget.
      expect(tela.dy, closeTo(320, 1));
      expect(tela.dx, closeTo(180, 1));
    });
  });

  group('zoom pelos botões em torno do centro da faixa (M1)', () {
    // Centro da faixa de `_ocupado` em 360 x 640: (180, 250). O centro do
    // widget seria (180, 320): um zoom em torno dele moveria o ponto da faixa.
    const centroDaFaixa = Offset(180, 250);

    for (final botao in ['Aproximar', 'Afastar']) {
      testWidgets('$botao não move o ponto que está no centro da faixa', (
        tester,
      ) async {
        final h = await _pump(tester);
        // Arrasta para o ponto do centro não ser a origem.
        await tester.dragFrom(const Offset(60, 330), const Offset(-70, 25));
        await tester.pumpAndSettle();
        final ponto = h.controller.camera.screenOffsetToLatLng(centroDaFaixa);
        final zoomAntes = h.controller.camera.zoom;

        await tester.tap(find.byTooltip(botao));
        await tester.pumpAndSettle();

        final camera = h.controller.camera;
        expect(camera.zoom, zoomAntes + (botao == 'Aproximar' ? 1 : -1));
        final tela = camera.latLngToScreenOffset(ponto);
        expect(tela.dx, closeTo(centroDaFaixa.dx, 1));
        expect(tela.dy, closeTo(centroDaFaixa.dy, 1));
      });
    }

    testWidgets('toques rápidos somam sobre o zoom-alvo e mantêm o ponto', (
      tester,
    ) async {
      final h = await _pump(tester);
      final ponto = h.controller.camera.screenOffsetToLatLng(centroDaFaixa);

      // Três toques antes de a primeira animação acabar (280 ms).
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byTooltip('Aproximar'));
        await tester.pump(const Duration(milliseconds: 60));
      }
      await tester.pumpAndSettle();

      final camera = h.controller.camera;
      expect(camera.zoom, 19);
      final tela = camera.latLngToScreenOffset(ponto);
      expect(tela.dx, closeTo(centroDaFaixa.dx, 1));
      expect(tela.dy, closeTo(centroDaFaixa.dy, 1));
    });

    testWidgets('toques rápidos de Afastar somam sobre o alvo (16 para 13)', (
      tester,
    ) async {
      final h = await _pump(tester);

      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byTooltip('Afastar'));
        await tester.pump(const Duration(milliseconds: 60));
      }
      await tester.pumpAndSettle();

      expect(h.controller.camera.zoom, 13);
    });
  });

  group('animação ou salto da câmera (M2)', () {
    // ~2,2 km ao norte: muito mais que uma tela em zoom 16.
    const longe = Coordenada(latitude: -30.0077, longitude: -51.2287);
    // ~220 m ao norte: ~110 px em zoom 16.
    const perto = Coordenada(latitude: -30.0257, longitude: -51.2287);

    testWidgets('alvo a mais de uma tela salta, sem animar', (tester) async {
      final h = await _pump(tester);

      h.controller.centralizarEm(longe);
      // Um único frame, sem avançar o relógio: já está no destino.
      await tester.pump();

      final tela = h.controller.camera.latLngToScreenOffset(longe.toLatLng());
      expect(tela.dx, closeTo(180, 1));
      expect(tela.dy, closeTo(250, 1));
    });

    testWidgets('alvo a menos de uma tela anima até o destino', (tester) async {
      final h = await _pump(tester);

      h.controller.centralizarEm(perto);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));

      var tela = h.controller.camera.latLngToScreenOffset(perto.toLatLng());
      // Ainda a caminho.
      expect((tela - const Offset(180, 250)).distance, greaterThan(5));

      await tester.pumpAndSettle();
      tela = h.controller.camera.latLngToScreenOffset(perto.toLatLng());
      expect(tela.dx, closeTo(180, 1));
      expect(tela.dy, closeTo(250, 1));
    });

    testWidgets('origem nova salta de uma vez (sem passar pelo caminho)', (
      tester,
    ) async {
      final h = await _pump(tester);

      await tester.pumpWidget(h.construir(longe));
      // Um único frame, sem avançar o relógio: já está no destino (animado, o
      // primeiro frame ainda estaria na origem antiga).
      await tester.pump();

      final tela = h.controller.camera.latLngToScreenOffset(longe.toLatLng());
      expect(tela.dx, closeTo(180, 1));
      expect(tela.dy, closeTo(250, 1));
      expect(h.controller.camera.zoom, 16);
    });

    testWidgets('origem nova perto também salta (troca de estado, sem '
        'animação)', (tester) async {
      final h = await _pump(tester);

      await tester.pumpWidget(h.construir(perto));
      await tester.pump();

      final tela = h.controller.camera.latLngToScreenOffset(perto.toLatLng());
      expect(tela.dx, closeTo(180, 1));
      expect(tela.dy, closeTo(250, 1));
    });
  });

  group('faixa visível que muda (H1)', () {
    testWidgets('mudar ocupado reenquadra sem animar: o ponto no centro da '
        'faixa continua nele', (tester) async {
      final h = await _pump(tester);
      // O usuário arrastou: o centro da faixa não é mais a origem.
      await tester.dragFrom(const Offset(60, 330), const Offset(-70, 25));
      await tester.pumpAndSettle();
      final ponto = h.controller.camera.screenOffsetToLatLng(
        const Offset(180, 250),
      );
      final zoom = h.controller.camera.zoom;

      // Faixa nova: de 200 a 540, centro em y=370.
      await tester.pumpWidget(
        h.construir(
          _origem,
          ocupado: const EdgeInsets.only(top: 200, bottom: 100),
        ),
      );
      await tester.pump();

      final tela = h.controller.camera.latLngToScreenOffset(ponto);
      expect(tela.dx, closeTo(180, 1));
      expect(tela.dy, closeTo(370, 1));
      expect(h.controller.camera.zoom, zoom);
    });

    testWidgets('com animação em andamento a faixa nova vale também para o '
        'destino', (tester) async {
      final h = await _pump(tester);
      const perto = Coordenada(latitude: -30.0257, longitude: -51.2287);
      h.controller.centralizarEm(perto);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));

      await tester.pumpWidget(
        h.construir(
          _origem,
          ocupado: const EdgeInsets.only(top: 200, bottom: 100),
        ),
      );
      await tester.pumpAndSettle();

      final tela = h.controller.camera.latLngToScreenOffset(perto.toLatLng());
      expect(tela.dx, closeTo(180, 1));
      expect(tela.dy, closeTo(370, 1));
    });
  });

  group('atribuição acima do sheet atual (M3)', () {
    testWidgets('baseCoberta maior que a faixa sobe a atribuição', (
      tester,
    ) async {
      final h = await _pump(tester);
      final colapsada = tester.getRect(find.text(kOsmAttribution));
      expect(colapsada.bottom, lessThanOrEqualTo(640 - _ocupado.bottom));

      // Sheet expandido: cobre 420 dp da base (mais que os 270 colapsados).
      await tester.pumpWidget(h.construir(_origem, baseCoberta: 420));
      await tester.pumpAndSettle();

      final expandida = tester.getRect(find.text(kOsmAttribution));
      expect(expandida.bottom, lessThanOrEqualTo(640 - 420));
      expect(expandida.top, greaterThanOrEqualTo(_ocupado.top));
    });
  });

  group('ciclo de vida', () {
    testWidgets('descartar o mapa com a animação em andamento não falha e não '
        'deixa ticker ativo', (tester) async {
      final h = await _pump(tester);
      await tester.tap(find.byTooltip('Aproximar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      // A animação de zoom ainda corre.
      expect(h.controller.camera.zoom, greaterThan(16));
      expect(h.controller.camera.zoom, lessThan(17));

      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await tester.pump(const Duration(seconds: 1));

      expect(tester.takeException(), isNull);
      expect(find.byType(FlutterMap), findsNothing);
    });

    testWidgets('o mapa avisa quando fica pronto', (tester) async {
      final h = await _pump(tester);

      expect(h.prontos, 1);
    });
  });
}
