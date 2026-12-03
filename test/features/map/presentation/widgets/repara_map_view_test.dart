import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/map/data/map_tile_source.dart';
import 'package:repara/features/map/domain/agrupamento.dart';
import 'package:repara/features/map/domain/resumo_de_grupo.dart';
import 'package:repara/features/map/presentation/latlng.dart';
import 'package:repara/features/map/presentation/widgets/cluster_marker.dart';
import 'package:repara/features/map/presentation/widgets/demand_marker.dart';
import 'package:repara/features/map/presentation/widgets/fan_overlay.dart';
import 'package:repara/features/map/presentation/widgets/repara_map_view.dart';
import 'package:repara/features/map/presentation/widgets/user_location_puck.dart';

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
    criadoEm: base.criadoEm,
    historico: base.historico,
  );
}

/// Três pinos espalhados em torno da origem, dentro da tela em zoom 16.
List<DemandaProxima> _tresDemandas() => [
  _demanda('a', dLat: 0.0005, dLng: -0.0016),
  _demanda('b'),
  _demanda('c', dLat: -0.0006, dLng: 0.0018),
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
    List<DemandaProxima>? demandas,
    String? selectedId,
  })
  construir;
  int centralizar = 0;
  int prontos = 0;
  int agrupamentos = 0;
  final List<int> pontosAgrupados = [];
  final List<String> toques = [];
  final List<({List<String> ids, bool zoomMaximo})> clusters = [];
  final List<List<String>?> leques = [];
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
  bool disableAnimations = false,
}) async {
  useTestScreen(tester, size: kSmallPhoneScreen, textScale: textScale);
  if (disableAnimations) {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }
  final controller = ReparaMapController();
  addTearDown(controller.dispose);
  final harness = _Harness(controller);
  final tileSource = fonte ?? fakeTileSource();
  final ocupadoInicial = ocupado;
  final demandasIniciais = demandas;
  final selecionadaInicial = selectedId;
  Widget app(
    Coordenada origemAtual, {
    EdgeInsets? ocupado,
    double? baseCoberta,
    List<DemandaProxima>? demandas,
    String? selectedId,
  }) {
    final faixa = ocupado ?? ocupadoInicial;
    final demandasAtuais = demandas ?? demandasIniciais;
    final selecionada = selectedId ?? selecionadaInicial;
    return MaterialApp(
      theme: ThemeData.light(),
      home: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(
              child: ReparaMapView(
                tileSource: tileSource,
                origem: origemAtual,
                demandas: demandasAtuais,
                selectedId: selecionada,
                ultimaLeitura: ultimaLeitura,
                precisaoMetros: precisao,
                ocupado: faixa,
                baseCoberta: baseCoberta,
                controller: controller,
                onDemandTap: harness.toques.add,
                onClusterTap: (ids, {required zoomMaximo}) =>
                    harness.clusters.add((ids: ids, zoomMaximo: zoomMaximo)),
                onLequeMudou: harness.leques.add,
                agrupador: (pontos, {config = const ConfigAgrupamento()}) {
                  harness.agrupamentos++;
                  harness.pontosAgrupados.add(pontos.length);
                  return agruparPinos(pontos, config: config);
                },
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

Finder _pino(String id) => find.descendant(
  of: find.byKey(ValueKey('pino-$id')),
  matching: find.byType(DemandMarker),
);

/// Câmera com a qual os membros foram enquadrados: os pontos, em pixels de
/// tela, de cada demanda.
Offset _ponta(_Harness h, DemandaProxima d) =>
    h.controller.camera.latLngToScreenOffset(d.posicaoMapa.toLatLng());

/// Caixa visual (sem os 4 dp extras de toque no topo) de um pino.
Rect _caixaVisual(WidgetTester tester, Finder f) {
  final r = tester.getRect(f);
  return Rect.fromLTRB(
    r.left,
    r.bottom - DemandMarker.visualSize.height,
    r.right,
    r.bottom,
  );
}

Future<void> _afastar(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Afastar'));
  await tester.pumpAndSettle();
}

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

      for (final dica in [
        'Aproximar',
        'Afastar',
        'Centralizar na minha localização',
      ]) {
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
      expect(
        find.bySemanticsLabel('Centralizar na minha localização'),
        findsOneWidget,
      );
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

      await tester.tap(find.byTooltip('Centralizar na minha localização'));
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
      expect(find.byType(DemandMarker), findsNWidgets(3));
      expect(find.byType(ClusterMarker), findsNothing);
      for (final d in demandas) {
        _esperaPontaNaCoordenada(tester, h, d);
      }

      // Pan (num ponto sem pino).
      final centroAntes = h.controller.camera.center;
      await tester.dragFrom(const Offset(40, 330), const Offset(30, -20));
      await tester.pumpAndSettle();
      expect(h.controller.camera.center, isNot(centroAntes));
      expect(find.byType(DemandMarker), findsNWidgets(3));
      for (final d in demandas) {
        _esperaPontaNaCoordenada(tester, h, d);
      }

      // Zoom: em 17 os pinos seguem isolados e ancorados (os que cabem na
      // tela; o resto sai do mapa).
      await tester.tap(find.byTooltip('Aproximar'));
      await tester.pumpAndSettle();
      expect(h.controller.camera.zoom, 17);
      expect(find.byType(ClusterMarker), findsNothing);
      final visiveis = demandas.where((d) => _pino(d.id).evaluate().isNotEmpty);
      expect(visiveis, isNotEmpty);
      for (final d in visiveis) {
        _esperaPontaNaCoordenada(tester, h, d);
      }
    });

    testWidgets('o selecionado é desenhado por último e como selecionado', (
      tester,
    ) async {
      await _pump(tester, demandas: _tresDemandas(), selectedId: 'a');

      final marcadores = tester
          .widgetList<DemandMarker>(find.byType(DemandMarker))
          .toList();
      expect(marcadores, hasLength(3));
      expect(marcadores.last.selected, isTrue);
      expect(marcadores.where((m) => m.selected), hasLength(1));
      expect(tester.widget<DemandMarker>(_pino('a')).selected, isTrue);
      expect(tester.widget<DemandMarker>(_pino('b')).selected, isFalse);
      expect(marcadores.last, same(tester.widget<DemandMarker>(_pino('a'))));
    });

    testWidgets('o selecionado nunca entra num cluster', (tester) async {
      final h = await _pump(tester, demandas: _tresDemandas(), selectedId: 'a');
      await _afastar(tester); // zoom 15: os outros dois se fundem.

      expect(h.controller.camera.zoom, 15);
      expect(tester.widget<DemandMarker>(_pino('a')).selected, isTrue);
      final clusters = tester.widgetList<ClusterMarker>(
        find.byType(ClusterMarker),
      );
      expect(clusters.single.count, 2);
    });

    testWidgets('tocar no pino chama onDemandTap com o id', (tester) async {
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

  group('agrupamento por zoom', () {
    testWidgets('aparecem clusters ao afastar e somem ao aproximar', (
      tester,
    ) async {
      final h = await _pump(tester, demandas: _tresDemandas());
      expect(find.byType(ClusterMarker), findsNothing);
      expect(find.byType(DemandMarker), findsNWidgets(3));

      await _afastar(tester);
      expect(h.controller.camera.zoom, 15);
      expect(find.byType(ClusterMarker), findsAtLeastNWidgets(1));
      final pinos = find.byType(DemandMarker).evaluate().length;
      expect(pinos, lessThan(3));
      final agrupados = tester
          .widgetList<ClusterMarker>(find.byType(ClusterMarker))
          .fold<int>(0, (soma, c) => soma + c.count);
      // Nenhuma demanda se perde: cada uma é pino ou membro de cluster.
      expect(agrupados + pinos, 3);

      await tester.tap(find.byTooltip('Aproximar'));
      await tester.pumpAndSettle();
      expect(h.controller.camera.zoom, 16);
      expect(find.byType(ClusterMarker), findsNothing);
      expect(find.byType(DemandMarker), findsNWidgets(3));
    });

    testWidgets('nenhuma caixa desenhada se sobrepõe a outra (zoom 15)', (
      tester,
    ) async {
      await _pump(tester, demandas: _tresDemandas());
      await _afastar(tester);

      final caixas = <Rect>[
        for (final e in find.byType(DemandMarker).evaluate())
          _caixaVisual(tester, find.byWidget(e.widget)),
        for (final e
            in find.byKey(const ValueKey('cluster-marker-circle')).evaluate())
          tester.getRect(find.byWidget(e.widget)),
      ];
      expect(caixas, isNotEmpty);
      for (var i = 0; i < caixas.length; i++) {
        for (var j = i + 1; j < caixas.length; j++) {
          expect(caixas[i].overlaps(caixas[j]), isFalse, reason: '$i x $j');
        }
      }
    });

    testWidgets('cluster tem semântica "N demandas nesta região: <categorias>. '
        'Aproximar"', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, demandas: _tresDemandas());
      await _afastar(tester);

      final cluster = tester
          .widgetList<ClusterMarker>(find.byType(ClusterMarker))
          .first;
      final n = cluster.count;
      final categoria = kFixturesDemandas.first.categoria;
      expect(cluster.segmentos, [
        ParcelaDeCategoria(
          codigo: categoria.codigo,
          nome: categoria.nome,
          quantidade: n,
        ),
      ]);
      expect(
        find.bySemanticsLabel(
          '$n demandas nesta região: ${categoria.nome.toLowerCase()}. '
          'Aproximar',
        ),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('não recalcula a cada frame: só no fim do movimento', (
      tester,
    ) async {
      final h = await _pump(tester, demandas: _tresDemandas());
      await tester.pumpAndSettle();
      final antes = h.agrupamentos;
      expect(antes, greaterThan(0));

      // Arrasto em muitos frames, sem soltar.
      final gesto = await tester.startGesture(const Offset(40, 330));
      for (var i = 0; i < 20; i++) {
        await gesto.moveBy(const Offset(3, -2));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(
        h.agrupamentos,
        antes,
        reason: 'nenhum recálculo durante o arrasto',
      );

      await gesto.up();
      await tester.pumpAndSettle();
      expect(h.agrupamentos, greaterThan(antes));
      expect(h.agrupamentos - antes, lessThanOrEqualTo(3));

      // Frames sem movimento não recalculam.
      final depois = h.agrupamentos;
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(h.agrupamentos, depois);
    });

    testWidgets('mudança de zoom inteiro recalcula', (tester) async {
      final h = await _pump(tester, demandas: _tresDemandas());
      await tester.pumpAndSettle();
      final antes = h.agrupamentos;

      await tester.tap(find.byTooltip('Aproximar'));
      await tester.pumpAndSettle();

      expect(h.agrupamentos, greaterThan(antes));
    });

    testWidgets('só os pontos da área visível entram no agrupamento', (
      tester,
    ) async {
      final longe = _demanda('longe', dLat: 0.5, dLng: 0.5);
      final h = await _pump(tester, demandas: [..._tresDemandas(), longe]);
      await tester.pumpAndSettle();

      expect(h.agrupamentos, greaterThan(0));
      expect(h.pontosAgrupados.every((n) => n == 3), isTrue);
      expect(find.byType(DemandMarker), findsNWidgets(3));
    });
  });

  group('toque no cluster', () {
    testWidgets('enquadra todos os membros na faixa visível', (tester) async {
      final demandas = _tresDemandas();
      final h = await _pump(tester, demandas: demandas);
      await _afastar(tester);
      final cluster = tester
          .widgetList<ClusterMarker>(find.byType(ClusterMarker))
          .reduce((a, b) => a.count >= b.count ? a : b);
      final zoomAntes = h.controller.camera.zoom;

      await tester.tap(find.byWidget(cluster));
      await tester.pumpAndSettle();

      expect(h.clusters, hasLength(1));
      expect(h.clusters.single.zoomMaximo, isFalse);
      final ids = h.clusters.single.ids;
      expect(ids.length, cluster.count);
      expect(ids, [...ids]..sort());

      final camera = h.controller.camera;
      expect(camera.zoom, greaterThan(zoomAntes));
      final membros = demandas.where((d) => ids.contains(d.id));
      for (final d in membros) {
        expect(camera.visibleBounds.contains(d.posicaoMapa.toLatLng()), isTrue);
        final p = _ponta(h, d);
        // Dentro da faixa visível (entre o topo e a base ocupados), com a caixa
        // do pino inteira na tela e fora da coluna de controles.
        expect(
          p.dy - DemandMarker.boxSize.height,
          greaterThanOrEqualTo(_ocupado.top),
        );
        expect(p.dy, lessThanOrEqualTo(640 - _ocupado.bottom));
        expect(p.dx - 28, greaterThanOrEqualTo(0));
        expect(
          p.dx + 28,
          lessThanOrEqualTo(360 - ReparaMapView.reservaControles),
        );
      }
    });

    testWidgets('mais de 8 membros que não se separam: avisa a página '
        '(zoomMaximo) e não move a câmera nem abre o leque', (tester) async {
      final ids = [for (var i = 1; i <= 9; i++) 'm$i'];
      final h = await _pump(
        tester,
        demandas: [for (final id in ids) _demanda(id)],
      );
      final antes = h.controller.camera;
      expect(find.byType(ClusterMarker), findsOneWidget);

      await tester.tap(find.byType(ClusterMarker));
      await tester.pumpAndSettle();

      expect(h.clusters, hasLength(1));
      expect(h.clusters.single.zoomMaximo, isTrue);
      expect(h.clusters.single.ids, ids);
      expect(h.leques, isEmpty);
      expect(find.byType(FanOverlay), findsNothing);
      expect(h.controller.camera.zoom, antes.zoom);
      expect(h.controller.camera.center, antes.center);
    });

    testWidgets('exatamente 8 membros que não se separam: abre o leque com '
        'os 8, sem avisar onClusterTap', (tester) async {
      final ids = [for (var i = 1; i <= 8; i++) 'm$i'];
      final h = await _pump(
        tester,
        demandas: [for (final id in ids) _demanda(id)],
      );
      final antes = h.controller.camera;
      expect(find.byType(ClusterMarker), findsOneWidget);

      await tester.tap(find.byType(ClusterMarker));
      await tester.pumpAndSettle();

      expect(h.clusters, isEmpty);
      expect(h.leques.single, hasLength(8));
      expect(h.leques.single, ids);
      expect(find.byType(FanOverlay), findsOneWidget);
      expect(h.controller.camera.zoom, antes.zoom);
      expect(h.controller.camera.center, antes.center);
    });

    testWidgets('até 8 membros que não se separam: abre o leque, sem avisar '
        'onClusterTap e sem mover a câmera', (tester) async {
      final h = await _pump(tester, demandas: [_demanda('x'), _demanda('y')]);
      final antes = h.controller.camera;

      await tester.tap(find.byType(ClusterMarker));
      await tester.pumpAndSettle();

      expect(h.clusters, isEmpty);
      expect(h.leques, [
        ['x', 'y'],
      ]);
      expect(find.byType(FanOverlay), findsOneWidget);
      expect(h.controller.camera.zoom, antes.zoom);
      expect(h.controller.camera.center, antes.center);
    });

    testWidgets('tocar no mapa com uma animação em andamento a interrompe e '
        'reagrupa onde a câmera parou (L4)', (tester) async {
      final h = await _pump(tester);
      await tester.pumpAndSettle();
      final zoomAntes = h.controller.camera.zoom;

      await tester.tap(find.byTooltip(ReparaMapView.rotuloAproximar));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      // Animação em andamento, ainda no mesmo zoom inteiro.
      final meio = h.controller.camera.zoom;
      expect(meio, greaterThan(zoomAntes));
      expect(meio.round(), zoomAntes.round());
      final antes = h.agrupamentos;

      await tester.tapAt(const Offset(30, 320));
      await tester.pump();
      await tester.pump();
      await tester.pumpAndSettle();

      expect(h.agrupamentos, greaterThan(antes));
      // Parou onde estava: não terminou o zoom.
      expect(h.controller.camera.zoom, lessThan(zoomAntes + 1));
    });

    testWidgets('já no zoom 19 com pinos quase juntos: abre o leque', (
      tester,
    ) async {
      final h = await _pump(
        tester,
        demandas: [_demanda('x'), _demanda('y', dLng: 0.000002)],
      );
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byTooltip('Aproximar'));
        await tester.pumpAndSettle();
      }
      expect(h.controller.camera.zoom, 19);

      await tester.tap(find.byType(ClusterMarker));
      await tester.pumpAndSettle();

      expect(h.clusters, isEmpty);
      expect(h.leques.single, ['x', 'y']);
      expect(h.controller.camera.zoom, 19);
    });

    testWidgets('com disableAnimations a câmera chega no mesmo frame', (
      tester,
    ) async {
      final h = await _pump(
        tester,
        demandas: _tresDemandas(),
        disableAnimations: true,
      );
      await _afastar(tester);
      final zoomAntes = h.controller.camera.zoom;

      await tester.tap(find.byType(ClusterMarker).first);
      // Um único frame, sem avançar o relógio.
      await tester.pump();

      expect(h.clusters.single.zoomMaximo, isFalse);
      expect(h.controller.camera.zoom, greaterThan(zoomAntes));
    });

    testWidgets('sem disableAnimations a câmera anima (não chega logo)', (
      tester,
    ) async {
      final h = await _pump(tester, demandas: _tresDemandas());
      await _afastar(tester);
      final zoomAntes = h.controller.camera.zoom;

      await tester.tap(find.byType(ClusterMarker).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      final meio = h.controller.camera.zoom;
      await tester.pumpAndSettle();

      expect(meio, lessThan(h.controller.camera.zoom));
      expect(meio, greaterThanOrEqualTo(zoomAntes));
    });
  });

  group('leque (AC-13 a AC-17)', () {
    List<DemandaProxima> noMesmoPonto(int n) => [
      for (var i = 1; i <= n; i++) _demanda('p$i'),
    ];

    /// Faixa como a da página com o mapa livre: chips no topo e CTA na base.
    const faixaDaPagina = EdgeInsets.only(top: 110, bottom: 80);

    Future<_Harness> abrir(WidgetTester tester, {int n = 3}) async {
      final h = await _pump(
        tester,
        demandas: noMesmoPonto(n),
        ocupado: faixaDaPagina,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(ClusterMarker));
      await tester.pumpAndSettle();
      expect(find.byType(FanOverlay), findsOneWidget);
      return h;
    }

    void expectFechado(_Harness h) {
      expect(find.byType(FanOverlay), findsNothing);
      expect(find.byKey(ReparaMapView.lequeVeuKey), findsNothing);
      expect(h.leques.last, isNull);
      expect(find.byTooltip(ReparaMapView.rotuloAproximar), findsOneWidget);
    }

    testWidgets('cluster inseparável tem rótulo "no mesmo ponto ... Abrir"', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, demandas: noMesmoPonto(2));
      await tester.pumpAndSettle();

      final cluster = tester.widget<ClusterMarker>(find.byType(ClusterMarker));
      expect(cluster.abreLeque, isTrue);
      final nome = kFixturesDemandas.first.categoria.nome.toLowerCase();
      expect(
        find.bySemanticsLabel('2 demandas no mesmo ponto: $nome. Abrir'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('8 pílulas cabem em 360 dp sem sobreposição; atribuição '
        'visível e livre', (tester) async {
      await abrir(tester, n: 8);

      final botao = tester.getRect(find.byKey(FanOverlay.fecharKey));
      final pilulas = [
        for (var i = 1; i <= 8; i++)
          tester.getRect(find.byKey(FanOverlay.pilulaKey('p$i'))),
      ];
      final atribuicao = tester.getRect(find.text(kOsmAttribution));
      for (var i = 0; i < pilulas.length; i++) {
        final p = pilulas[i];
        expect(p.left, greaterThanOrEqualTo(0), reason: 'p${i + 1}');
        expect(p.right, lessThanOrEqualTo(360), reason: 'p${i + 1}');
        expect(p.overlaps(botao), isFalse, reason: 'p${i + 1} x botão');
        expect(p.overlaps(atribuicao), isFalse, reason: 'p${i + 1} x atrib.');
        for (var j = i + 1; j < pilulas.length; j++) {
          expect(p.overlaps(pilulas[j]), isFalse, reason: '$i x $j');
        }
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('pílula: fecha o leque e chama onDemandTap', (tester) async {
      final h = await abrir(tester);

      await tester.tap(find.byKey(FanOverlay.pilulaKey('p2')));
      await tester.pumpAndSettle();

      expect(h.toques, ['p2']);
      expectFechado(h);
    });

    testWidgets('botão central fecha', (tester) async {
      final h = await abrir(tester);

      await tester.tap(find.byKey(FanOverlay.fecharKey));
      await tester.pumpAndSettle();

      expectFechado(h);
      expect(h.toques, isEmpty);
    });

    testWidgets('toque no véu fecha e o arrasto segue para o mapa', (
      tester,
    ) async {
      final h = await abrir(tester);
      final antes = h.controller.camera.center;

      await tester.dragFrom(const Offset(20, 150), const Offset(40, 40));
      await tester.pumpAndSettle();

      expectFechado(h);
      expect(h.controller.camera.center, isNot(antes));
    });

    testWidgets('ReparaMapController.fecharLeque fecha', (tester) async {
      final h = await abrir(tester);

      h.controller.fecharLeque();
      await tester.pumpAndSettle();

      expectFechado(h);
    });

    testWidgets('mover a câmera pelo controle fecha', (tester) async {
      final h = await abrir(tester);

      h.controller.centralizarEm(
        const Coordenada(latitude: -30.03, longitude: -51.23),
      );
      await tester.pumpAndSettle();

      expectFechado(h);
    });

    testWidgets('demandas novas sem um membro fecham; com todos não', (
      tester,
    ) async {
      final h = await abrir(tester);

      await tester.pumpWidget(
        h.construir(_origem, demandas: [...noMesmoPonto(3)]),
      );
      await tester.pumpAndSettle();
      expect(find.byType(FanOverlay), findsOneWidget);

      await tester.pumpWidget(h.construir(_origem, demandas: noMesmoPonto(2)));
      await tester.pumpAndSettle();
      expectFechado(h);
      expect(tester.takeException(), isNull);
    });

    testWidgets('uma seleção fecha', (tester) async {
      final h = await abrir(tester);

      await tester.pumpWidget(h.construir(_origem, selectedId: 'p1'));
      await tester.pumpAndSettle();

      expectFechado(h);
      expect(tester.takeException(), isNull);
    });

    testWidgets('aba oculta (TickerMode desligado) fecha', (tester) async {
      final h = await abrir(tester);

      await tester.pumpWidget(
        TickerMode(enabled: false, child: h.construir(_origem)),
      );
      await tester.pumpAndSettle();

      expect(find.byType(FanOverlay), findsNothing);
      expect(h.leques.last, isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('mudar `ocupado` (reenquadrar) não fecha', (tester) async {
      final h = await abrir(tester);

      await tester.pumpWidget(
        h.construir(
          _origem,
          ocupado: faixaDaPagina.copyWith(bottom: faixaDaPagina.bottom + 40),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(FanOverlay), findsOneWidget);
      expect(h.leques.last, isNotNull);
    });
  });

  group('TileLayer', () {
    testWidgets('é criado uma vez e não muda em pan, zoom e reagrupamento', (
      tester,
    ) async {
      var provedores = 0;
      final h = await _pump(
        tester,
        demandas: _tresDemandas(),
        fonte: fakeTileSource(
          criarTileProvider: () {
            provedores++;
            return FakeTileProvider();
          },
        ),
      );
      final camada = tester.widget<TileLayer>(find.byType(TileLayer));
      expect(provedores, 1);

      await tester.dragFrom(const Offset(40, 330), const Offset(30, -20));
      await tester.pumpAndSettle();
      await _afastar(tester);
      await tester.tap(find.byType(ClusterMarker).first);
      await tester.pumpAndSettle();

      expect(h.controller.camera.zoom, isNot(16));
      expect(tester.widget<TileLayer>(find.byType(TileLayer)), same(camada));
      expect(provedores, 1);
    });

    testWidgets('disableAnimations troca o fade-in por tiles instantâneos', (
      tester,
    ) async {
      MapTileSource comFade() => MapTileSource(
        urlTemplate: kOsmTileUrlTemplate,
        userAgentPackageName: kMapUserAgentPackageName,
        attribution: kOsmAttribution,
        criarTileProvider: (_) => FakeTileProvider(),
      );

      await _pump(tester, fonte: comFade());
      expect(
        tester.widget<TileLayer>(find.byType(TileLayer)).tileDisplay,
        isA<FadeInTileDisplay>(),
      );
    });

    testWidgets('com disableAnimations os tiles são instantâneos', (
      tester,
    ) async {
      await _pump(
        tester,
        fonte: MapTileSource(
          urlTemplate: kOsmTileUrlTemplate,
          userAgentPackageName: kMapUserAgentPackageName,
          attribution: kOsmAttribution,
          criarTileProvider: (_) => FakeTileProvider(),
        ),
        disableAnimations: true,
      );
      expect(
        tester.widget<TileLayer>(find.byType(TileLayer)).tileDisplay,
        isA<InstantaneousTileDisplay>(),
      );
    });
  });

  group('tiles @2x por densidade (T14)', () {
    MapTileSource maptiler() => MapTileSource(
      urlTemplate: kMapTilerTileUrlTemplate,
      userAgentPackageName: kMapUserAgentPackageName,
      attribution: kMapTilerAttribution,
      chave: 'test-key-123',
      retina: true,
      criarTileProvider: (_) => FakeTileProvider(),
    );

    testWidgets('1x em tela comum, @2x em tela densa e atribuição do '
        'provedor sempre visível', (tester) async {
      final h = await _pump(tester, fonte: maptiler());
      final camada1x = tester.widget<TileLayer>(find.byType(TileLayer));
      expect(camada1x.resolvedRetinaMode, RetinaMode.disabled);
      expect(find.text(kMapTilerAttribution), findsOneWidget);

      tester.view.devicePixelRatio = 2.0;
      await tester.pumpWidget(h.construir(_origem));
      await tester.pump();

      final camada2x = tester.widget<TileLayer>(find.byType(TileLayer));
      expect(camada2x.resolvedRetinaMode, RetinaMode.server);
      expect(find.text(kMapTilerAttribution), findsOneWidget);

      // Sem mudar a densidade a camada é a mesma (não recria em pan/zoom).
      await tester.pump();
      expect(tester.widget<TileLayer>(find.byType(TileLayer)), same(camada2x));
    });

    testWidgets('fonte sem @2x (OSM) nunca pede retina, mesmo em tela densa', (
      tester,
    ) async {
      await _pump(tester);
      tester.view.devicePixelRatio = 3.0;
      await tester.pump();

      expect(
        tester.widget<TileLayer>(find.byType(TileLayer)).resolvedRetinaMode,
        RetinaMode.disabled,
      );
    });
  });

  group('ponto do usuário', () {
    testWidgets('não aparece sem leitura', (tester) async {
      await _pump(tester);

      expect(find.byType(CircleLayer), findsNothing);
      expect(find.byType(UserLocationPuck), findsNothing);
    });

    testWidgets('com leitura: puck na coordenada e círculo de precisão em '
        'metros', (tester) async {
      final h = await _pump(tester, ultimaLeitura: _origem, precisao: 35);

      final camada = tester.widget<CircleLayer>(find.byType(CircleLayer));
      expect(camada.circles, hasLength(1));
      expect(camada.circles.single.useRadiusInMeter, isTrue);
      expect(camada.circles.single.radius, 35);

      final centro = tester.getCenter(find.byType(UserLocationPuck));
      final esperado = _pontaEsperada(tester, h, _origem);
      expect((centro - esperado).distance, lessThanOrEqualTo(1.0));
    });

    testWidgets('sem precisão só há o puck', (tester) async {
      await _pump(tester, ultimaLeitura: _origem);

      expect(find.byType(CircleLayer), findsNothing);
      expect(find.byType(UserLocationPuck), findsOneWidget);
    });

    testWidgets('a semântica do puck não traz coordenadas', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(
        tester,
        ultimaLeitura: const Coordenada(
          latitude: -30.027712,
          longitude: -51.228734,
        ),
        precisao: 20,
      );

      expect(
        find.bySemanticsLabel(UserLocationPuck.semanticLabel),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(RegExp(r'-?\d{1,3}[.,]\d{3,}')),
        findsNothing,
      );
      handle.dispose();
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
          'Centralizar na minha localização',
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
      expect(find.byType(DemandMarker), findsNWidgets(3));
      expect(find.byType(CircleLayer), findsOneWidget);
      expect(find.byType(UserLocationPuck), findsOneWidget);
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

  group('modo seleção (Ajustar local)', () {
    const gps = Coordenada(latitude: -30.0346, longitude: -51.23);

    Future<({ReparaMapController controller, List<Coordenada> centros})>
    pumpSelecao(
      WidgetTester tester, {
      Coordenada? leitura = gps,
      double? precisao = 12,
      bool disableAnimations = false,
      Coordenada centro = gps,
      double? zoom,
    }) async {
      useTestScreen(tester, size: kSmallPhoneScreen);
      if (disableAnimations) {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
      }
      final controller = ReparaMapController();
      addTearDown(controller.dispose);
      final centros = <Coordenada>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: Scaffold(
            body: ReparaMapView.selecao(
              tileSource: fakeTileSource(),
              centroInicial: centro,
              ultimaLeitura: leitura,
              precisaoMetros: precisao,
              controller: controller,
              onCentroMudou: centros.add,
              zoom: zoom ?? ReparaMapView.zoomSelecao,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return (controller: controller, centros: centros);
    }

    testWidgets('não desenha pinos nem clusters e não agrupa; só o zoom fica '
        'nos controles', (tester) async {
      await pumpSelecao(tester);

      expect(find.byType(DemandMarker), findsNothing);
      expect(find.byType(ClusterMarker), findsNothing);
      expect(find.byTooltip(ReparaMapView.rotuloCentralizar), findsNothing);
      expect(find.byTooltip(ReparaMapView.rotuloAproximar), findsOneWidget);
      expect(find.byTooltip(ReparaMapView.rotuloAfastar), findsOneWidget);
    });

    testWidgets('desenha o ponto rotulado GPS e o círculo de precisão', (
      tester,
    ) async {
      await pumpSelecao(tester);

      expect(find.text(ReparaMapView.rotuloGps), findsOneWidget);
      expect(find.byType(UserLocationPuck), findsOneWidget);
      expect(find.byType(CircleLayer), findsOneWidget);
    });

    testWidgets('sem leitura não há ponto, rótulo nem círculo', (tester) async {
      await pumpSelecao(tester, leitura: null, precisao: null);

      expect(find.text(ReparaMapView.rotuloGps), findsNothing);
      expect(find.byType(UserLocationPuck), findsNothing);
      expect(find.byType(CircleLayer), findsNothing);
    });

    testWidgets('a ponta do pino fica no centro exato do mapa', (tester) async {
      await pumpSelecao(tester);

      final pino = tester.getRect(
        find.byWidgetPredicate(
          (w) =>
              w is Semantics &&
              w.properties.label == ReparaMapView.rotuloPinoCentral,
        ),
      );
      final mapa = tester.getRect(find.byType(FlutterMap));
      expect(pino.bottomCenter.dx, closeTo(mapa.center.dx, 0.01));
      expect(pino.bottomCenter.dy, closeTo(mapa.center.dy, 0.01));
    });

    testWidgets('não informa o centro só por montar', (tester) async {
      final h = await pumpSelecao(tester);

      expect(h.centros, isEmpty);
    });

    testWidgets('arrastar o mapa informa o centro da câmera', (tester) async {
      final h = await pumpSelecao(tester);

      // Arrastar para a esquerda leva o centro para leste.
      await tester.drag(find.byType(FlutterMap), const Offset(-100, 0));
      await tester.pumpAndSettle();

      expect(h.centros, isNotEmpty);
      final ultimo = h.centros.last;
      expect(ultimo.longitude, greaterThan(gps.longitude));
      expect(ultimo.latitude, closeTo(gps.latitude, 1e-6));
      final camera = h.controller.camera.center;
      expect(ultimo.latitude, camera.latitude);
      expect(ultimo.longitude, camera.longitude);
    });

    testWidgets('arrastar além do antimeridiano informa a longitude dentro de '
        '[-180, 180]', (tester) async {
      const perto = Coordenada(latitude: 0, longitude: 179.9);
      final h = await pumpSelecao(
        tester,
        leitura: null,
        precisao: null,
        centro: perto,
        zoom: 4,
      );

      // Arrastar para a esquerda leva o centro para leste, além do
      // antimeridiano.
      await tester.drag(find.byType(FlutterMap), const Offset(-300, 0));
      await tester.pumpAndSettle();

      expect(h.centros, isNotEmpty);
      for (final c in h.centros) {
        expect(c.longitude, inInclusiveRange(-180, 180));
        expect(c.latitude, inInclusiveRange(-90, 90));
      }
      expect(h.centros.last.longitude, lessThan(0));
    });

    testWidgets('o controller leva a câmera a um ponto e o centro é informado '
        'com a coordenada exata', (tester) async {
      final h = await pumpSelecao(tester);
      const alvo = Coordenada(latitude: -30.0340, longitude: -51.2290);

      h.controller.centralizarEm(alvo, animado: false);
      await tester.pumpAndSettle();

      expect(h.centros.last, alvo);
    });

    testWidgets('com disableAnimations a câmera salta, mesmo animado', (
      tester,
    ) async {
      final h = await pumpSelecao(tester, disableAnimations: true);
      const alvo = Coordenada(latitude: -30.0340, longitude: -51.2290);

      h.controller.centralizarEm(alvo);
      await tester.pump();

      expect(h.centros.last, alvo);
    });

    testWidgets('a coordenada não vai para a semântica', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpSelecao(tester);

      expect(find.bySemanticsLabel(RegExp(r'30[.,]0')), findsNothing);
      expect(find.bySemanticsLabel(RegExp(r'51[.,]2')), findsNothing);
      expect(
        find.bySemanticsLabel(ReparaMapView.rotuloPinoCentral),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('a atribuição fica visível dentro do mapa', (tester) async {
      await pumpSelecao(tester);

      final atribuicao = tester.getRect(find.text(kOsmAttribution));
      final mapa = tester.getRect(find.byType(FlutterMap));
      expect(mapa.contains(atribuicao.bottomLeft), isTrue);
      expect(atribuicao.bottom, lessThanOrEqualTo(mapa.bottom));
    });
  });
}
