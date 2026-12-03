// Testes da busca de endereço na MapPage (T17, AC-22): campo, resultados,
// câmera, estados, ficha e atribuição. Sem rede e sem chave real: fonte de
// busca falsa, tiles falsos, localização falsa.
import 'dart:ui' show AccessibilityFeatures;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/app/router/app_router.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/data/mock/mock_scenario.dart';
import 'package:repara/features/map/application/map_origin_controller.dart';
import 'package:repara/features/map/application/map_origin_state.dart';
import 'package:repara/features/map/application/map_search_controller.dart';
import 'package:repara/features/map/data/map_tile_source.dart';
import 'package:repara/features/map/data/maptiler_geocoding_source.dart';
import 'package:repara/features/map/domain/geocoding_source.dart';
import 'package:repara/features/map/presentation/latlng.dart';
import 'package:repara/features/map/presentation/pages/map_page.dart';
import 'package:repara/features/map/presentation/widgets/category_filter_chips.dart';
import 'package:repara/features/map/presentation/widgets/map_location_states.dart';
import 'package:repara/features/map/presentation/widgets/map_no_location_view.dart';
import 'package:repara/features/map/presentation/widgets/map_search_field.dart';
import 'package:repara/features/map/presentation/widgets/map_search_results.dart';
import 'package:repara/features/map/presentation/widgets/repara_map_view.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/data/location_service.dart';

import '../../../../helpers/fakes/fake_geocoding_source.dart';
import '../../../../helpers/fakes/fake_location_service.dart';
import '../../../../helpers/fakes/fake_tile_provider.dart';
import '../../../../helpers/map_overrides.dart';
import '../../../../helpers/test_screen.dart';

Future<ProviderContainer> _pumpMap(
  WidgetTester tester, {
  required GeocodingSource? busca,
  Size screen = kPhoneScreen,
  double textScale = 1.0,
  LocationState leitura = kLeituraDeTeste,
}) async {
  useTestScreen(
    tester,
    size: Size(screen.width, screen.height + ReparaSizes.bottomNavHeight),
    textScale: textScale,
  );
  final location = FakeLocationService(inicial: leitura);
  final container = ProviderContainer(
    overrides: [
      reparaRepositoryProvider.overrideWithValue(
        MockReparaRepository(
          scenario: MockScenario.success,
          defaultDelay: Duration.zero,
        ),
      ),
      mapTileSourceProvider.overrideWithValue(fakeTileSource()),
      locationServiceProvider.overrideWithValue(location),
      geocodingSourceProvider.overrideWithValue(busca),
    ],
  );
  addTearDown(() async {
    container.dispose();
    await location.fechar();
  });
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: buildAppRouter()),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

MapCamera _camera(WidgetTester tester) =>
    tester.widget<FlutterMap>(find.byType(FlutterMap)).mapController!.camera;

/// Digita [texto] e deixa o debounce e a resposta passarem.
Future<void> _buscar(WidgetTester tester, String texto) async {
  await tester.enterText(find.byKey(MapSearchField.fieldKey), texto);
  await tester.pump(kBuscaDebounce);
  await tester.pump();
}

void main() {
  testWidgets('sem chave de busca o campo não existe (nem desabilitado)', (
    tester,
  ) async {
    await _pumpMap(tester, busca: null);

    expect(find.byKey(MapSearchField.fieldKey), findsNothing);
    expect(find.byType(MapSearchField), findsNothing);
    expect(find.text(MapSearchField.rotulo), findsNothing);
    // O resto do topo continua.
    expect(find.byKey(CategoryFilterChips.todasKey), findsOneWidget);
  });

  testWidgets('com chave: campo de 52 dp acima dos chips', (tester) async {
    await _pumpMap(tester, busca: FakeGeocodingSource());

    final campo = tester.getRect(find.byType(MapSearchField));
    final chips = tester.getRect(find.byType(CategoryFilterChips));
    expect(campo.height, ReparaSizes.floatingControlSize);
    expect(campo.bottom, lessThanOrEqualTo(chips.top));
    expect(find.text(MapSearchField.rotulo), findsOneWidget);
  });

  testWidgets('digitar busca com debounce, viés no centro do mapa e lista até '
      '5 lugares', (tester) async {
    final fonte = FakeGeocodingSource();
    await _pumpMap(tester, busca: fonte);

    await tester.enterText(find.byKey(MapSearchField.fieldKey), 'rua da');
    await tester.pump(const Duration(milliseconds: 100));
    expect(fonte.chamadas, isEmpty);
    expect(find.text(MapSearchTexts.buscando), findsOneWidget);

    await tester.pump(kBuscaDebounce);
    await tester.pump();

    expect(fonte.chamadas, hasLength(1));
    expect(fonte.chamadas.single.texto, 'rua da');
    final centro = _camera(tester).center;
    final proximidade = fonte.chamadas.single.proximidade;
    expect(proximidade, isNotNull);
    // Com o campo em foco o CTA e os chips saem e a faixa visível se ajusta
    // um instante depois do pedido: a tolerância (~100 m) é a precisão com
    // que a proximidade é enviada ao provedor.
    expect(proximidade!.latitude, closeTo(centro.latitude, 1e-3));
    expect(proximidade.longitude, closeTo(centro.longitude, 1e-3));
    expect(find.byKey(MapSearchResults.itemKey(0)), findsOneWidget);
    expect(find.byKey(MapSearchResults.itemKey(1)), findsOneWidget);
  });

  testWidgets('menos de 3 letras não busca', (tester) async {
    final fonte = FakeGeocodingSource();
    await _pumpMap(tester, busca: fonte);

    await _buscar(tester, 'ru');

    expect(fonte.chamadas, isEmpty);
    expect(find.byKey(MapSearchResults.itemKey(0)), findsNothing);
  });

  testWidgets('escolher um lugar com limites enquadra o lugar, fecha a lista e '
      'põe o nome no campo', (tester) async {
    await _pumpMap(tester, busca: FakeGeocodingSource());
    await _buscar(tester, 'rua da praia');
    final antes = _camera(tester).center;

    await tester.tap(find.byKey(MapSearchResults.itemKey(0)));
    await tester.pumpAndSettle();

    final lugar = kLugaresDeTeste.first;
    final camera = _camera(tester);
    expect(camera.center, isNot(antes));
    // O lugar fica à vista, na faixa livre entre o topo e o CTA.
    final ponto = camera.latLngToScreenOffset(lugar.coordenada.toLatLng());
    final mapa = tester.getTopLeft(find.byType(FlutterMap));
    final chips = tester.getRect(find.byType(CategoryFilterChips));
    final cta = tester.getRect(find.byKey(MapPage.registerCtaKey));
    expect(ponto.dy + mapa.dy, greaterThan(chips.bottom));
    expect(ponto.dy + mapa.dy, lessThan(cta.top));
    expect(camera.zoom, lessThanOrEqualTo(ReparaMapView.zoomMaximoLugar));
    expect(find.byKey(MapSearchResults.itemKey(0)), findsNothing);
    expect(
      tester
          .widget<TextField>(find.byKey(MapSearchField.fieldKey))
          .controller!
          .text,
      lugar.nome,
    );
  });

  testWidgets('escolher um lugar sem limites aproxima no zoom de rua', (
    tester,
  ) async {
    await _pumpMap(tester, busca: FakeGeocodingSource());
    await _buscar(tester, 'moinhos');

    await tester.tap(find.byKey(MapSearchResults.itemKey(1)));
    await tester.pumpAndSettle();

    final lugar = kLugaresDeTeste[1];
    final camera = _camera(tester);
    expect(camera.zoom, ReparaMapView.zoomLugar);
    final ponto = camera.latLngToScreenOffset(lugar.coordenada.toLatLng());
    final mapa = tester.getTopLeft(find.byType(FlutterMap));
    final largura = tester.view.physicalSize.width;
    // O lugar fica na faixa visível (acima do CTA e longe dos controles).
    expect(
      ponto.dy + mapa.dy,
      lessThan(tester.getRect(find.byKey(MapPage.registerCtaKey)).top),
    );
    expect(ponto.dx, lessThan(largura - ReparaMapView.reservaControles));
  });

  testWidgets('com animações desligadas a câmera salta na hora', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const _SemAnimacoes();
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await _pumpMap(tester, busca: FakeGeocodingSource());
    await _buscar(tester, 'moinhos');
    final antes = _camera(tester).center;

    await tester.tap(find.byKey(MapSearchResults.itemKey(1)));
    await tester.pump();

    expect(_camera(tester).center, isNot(antes));
    expect(_camera(tester).zoom, ReparaMapView.zoomLugar);
  });

  testWidgets('sem resultados: "Nenhum lugar encontrado"', (tester) async {
    await _pumpMap(
      tester,
      busca: FakeGeocodingSource(aoBuscar: (_) async => const []),
    );
    await _buscar(tester, 'zzzzz');

    expect(find.text('Nenhum lugar encontrado'), findsOneWidget);
  });

  testWidgets('erro mostra a mensagem e "Tentar de novo" busca outra vez', (
    tester,
  ) async {
    var falhar = true;
    final fonte = FakeGeocodingSource(
      aoBuscar: (_) async {
        if (falhar) throw const GeocodingSemRede();
        return kLugaresDeTeste;
      },
    );
    await _pumpMap(tester, busca: fonte);
    await _buscar(tester, 'rua da praia');

    expect(find.text(MapSearchTexts.semRede), findsOneWidget);

    falhar = false;
    await tester.tap(find.byKey(MapSearchResults.retryKey));
    await tester.pump();

    expect(fonte.chamadas, hasLength(2));
    expect(find.byKey(MapSearchResults.itemKey(0)), findsOneWidget);
    expect(find.text(MapSearchTexts.semRede), findsNothing);
  });

  testWidgets('limpar fecha a lista e esvazia o campo', (tester) async {
    await _pumpMap(tester, busca: FakeGeocodingSource());
    await _buscar(tester, 'rua da praia');
    expect(find.byKey(MapSearchResults.itemKey(0)), findsOneWidget);

    await tester.tap(find.byKey(MapSearchField.clearKey));
    await tester.pump();

    expect(find.byKey(MapSearchResults.itemKey(0)), findsNothing);
    expect(
      tester
          .widget<TextField>(find.byKey(MapSearchField.fieldKey))
          .controller!
          .text,
      isEmpty,
    );
  });

  testWidgets('abrir a ficha fecha a busca (lista e foco)', (tester) async {
    final container = await _pumpMap(tester, busca: FakeGeocodingSource());
    await _buscar(tester, 'rua da praia');
    expect(find.byKey(MapSearchResults.itemKey(0)), findsOneWidget);

    container
        .read(nearbyDemandsControllerProvider.notifier)
        .selectDemanda(kFixturesDemandas.first.id);
    await tester.pumpAndSettle();

    expect(find.byKey(MapSearchResults.itemKey(0)), findsNothing);
    expect(container.read(mapSearchControllerProvider), isA<BuscaInativa>());
    expect(
      tester
          .widget<TextField>(find.byKey(MapSearchField.fieldKey))
          .focusNode!
          .hasFocus,
      isFalse,
    );
  });

  testWidgets('os resultados terminam acima da atribuição; com o campo em '
      'foco o CTA sai do caminho', (tester) async {
    await _pumpMap(tester, busca: FakeGeocodingSource());
    await _buscar(tester, 'rua da praia');
    await tester.pumpAndSettle();

    final cartao = tester.getRect(find.byType(MapSearchResults));
    final atribuicao = tester.getRect(find.text(kOsmAttribution));
    expect(cartao.bottom, lessThanOrEqualTo(atribuicao.top));
    expect(find.byKey(MapPage.registerCtaKey), findsNothing);
  });

  testWidgets('semântica: campo rotulado e lugares como botões', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pumpMap(tester, busca: FakeGeocodingSource());
    await _buscar(tester, 'rua da praia');

    expect(
      tester.getSemantics(find.byKey(MapSearchField.fieldKey)).label.trim(),
      MapSearchField.rotulo,
    );
    expect(
      tester.getSemantics(find.byKey(MapSearchResults.itemKey(0))).label,
      'Rua da Praia, Centro Histórico, Porto Alegre, Rio Grande do Sul',
    );
    expect(
      tester.getSemantics(find.byKey(MapSearchField.clearKey)).label,
      MapSearchField.rotuloLimpar,
    );
    handle.dispose();
  });

  for (final escala in [1.3, 2.0]) {
    testWidgets('360x640 com texto $escala x: sem overflow, resultados acima '
        'da atribuição', (tester) async {
      await _pumpMap(
        tester,
        busca: FakeGeocodingSource(),
        screen: kSmallPhoneScreen,
        textScale: escala,
      );
      await _buscar(tester, 'rua da praia');
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text(kOsmAttribution), findsOneWidget);
      final atribuicao = tester.getRect(find.text(kOsmAttribution));
      final resultados = find.byType(MapSearchResults);
      if (resultados.evaluate().isNotEmpty) {
        expect(
          tester.getRect(resultados).bottom,
          lessThanOrEqualTo(atribuicao.top),
        );
      }
    });
  }

  for (final escala in [1.3, 2.0]) {
    testWidgets('360x640, texto $escala x e teclado de 280 dp: o cartão de '
        'resultados tem ao menos uma linha de 48 dp, sem CTA nem chips, com '
        'a atribuição visível', (tester) async {
      await _pumpMap(
        tester,
        busca: FakeGeocodingSource(),
        screen: kSmallPhoneScreen,
        textScale: escala,
      );
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      addTearDown(tester.view.resetViewInsets);
      await _buscar(tester, 'rua da praia');
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      // CTA e chips saem do caminho com o campo em foco.
      expect(find.byKey(MapPage.registerCtaKey), findsNothing);
      expect(find.byType(CategoryFilterChips), findsNothing);
      // O cartão existe e tem pelo menos uma linha de 48 dp.
      expect(find.byType(MapSearchResults), findsOneWidget);
      final cartao = tester.getRect(find.byType(MapSearchResults));
      expect(cartao.height, greaterThanOrEqualTo(ReparaSizes.minTouchTarget));
      expect(find.byKey(MapSearchResults.itemKey(0)), findsOneWidget);
      // A atribuição continua à vista e livre do cartão.
      final atribuicao = tester.getRect(find.text(kOsmAttribution));
      expect(cartao.bottom, lessThanOrEqualTo(atribuicao.top));
      expect(
        atribuicao.bottom,
        lessThanOrEqualTo(tester.view.physicalSize.height - 280 + 1),
      );
    });
  }

  testWidgets('baixar o teclado devolve o CTA e os chips', (tester) async {
    await _pumpMap(tester, busca: FakeGeocodingSource());
    await tester.enterText(find.byKey(MapSearchField.fieldKey), 'rua');
    await tester.pump();
    expect(find.byKey(MapPage.registerCtaKey), findsNothing);

    tester.testTextInput.hide();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();

    expect(find.byKey(MapPage.registerCtaKey), findsOneWidget);
    expect(find.byKey(CategoryFilterChips.todasKey), findsOneWidget);
  });

  testWidgets('sair da página descarta a busca (provider autoDispose)', (
    tester,
  ) async {
    final fonte = FakeGeocodingSource();
    final container = await _pumpMap(tester, busca: fonte);
    await tester.enterText(find.byKey(MapSearchField.fieldKey), 'rua da praia');
    expect(container.read(mapSearchControllerProvider.exists), isTrue);

    // Troca só a página: o escopo do Riverpod segue montado (é ele quem
    // agenda o descarte a cada quadro).
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const SizedBox.shrink(),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();

    expect(container.read(mapSearchControllerProvider.exists), isFalse);
    expect(fonte.chamadas, isEmpty);
  });

  group('m13 "Sem localização" (AC-7)', () {
    Future<ProviderContainer> abrirM13(
      WidgetTester tester, {
      GeocodingSource? busca,
    }) => _pumpMap(
      tester,
      busca: busca ?? FakeGeocodingSource(),
      leitura: const LocationPermissaoNegada(),
    );

    testWidgets('campo "Endereço ou bairro" de 54 dp, sem chips nem campo do '
        'topo', (tester) async {
      await abrirM13(tester);

      expect(find.byType(MapNoLocationView), findsOneWidget);
      expect(find.byType(MapSearchField), findsOneWidget);
      expect(find.text(MapLocationTexts.campoEndereco), findsOneWidget);
      expect(find.text(MapSearchField.rotulo), findsNothing);
      expect(
        tester.getRect(find.byType(MapSearchField)).height,
        MapSearchField.alturaContornado,
      );
      expect(find.byType(CategoryFilterChips), findsNothing);
    });

    testWidgets('busca sem proximidade: carregando, resultados', (
      tester,
    ) async {
      final fonte = FakeGeocodingSource();
      await abrirM13(tester, busca: fonte);

      await tester.enterText(find.byKey(MapSearchField.fieldKey), 'rua da');
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text(MapSearchTexts.buscando), findsOneWidget);
      expect(fonte.chamadas, isEmpty);

      await tester.pump(kBuscaDebounce);
      await tester.pump();

      expect(fonte.chamadas, hasLength(1));
      expect(fonte.chamadas.single.proximidade, isNull);
      expect(find.byKey(MapSearchResults.itemKey(0)), findsOneWidget);
      expect(find.byKey(MapSearchResults.itemKey(1)), findsOneWidget);
    });

    testWidgets('menos de 3 letras não busca', (tester) async {
      final fonte = FakeGeocodingSource();
      await abrirM13(tester, busca: fonte);

      await _buscar(tester, 'ru');

      expect(fonte.chamadas, isEmpty);
      expect(find.byType(MapSearchResults), findsNothing);
    });

    testWidgets('vazio: "Nenhum lugar encontrado"', (tester) async {
      await abrirM13(
        tester,
        busca: FakeGeocodingSource(aoBuscar: (_) async => const []),
      );
      await _buscar(tester, 'zzzzz');

      expect(find.text(MapSearchTexts.vazio), findsOneWidget);
      expect(find.byType(MapNoLocationView), findsOneWidget);
    });

    testWidgets('erro com "Tentar de novo"', (tester) async {
      var falhar = true;
      final fonte = FakeGeocodingSource(
        aoBuscar: (_) async {
          if (falhar) throw const GeocodingSemRede();
          return kLugaresDeTeste;
        },
      );
      await abrirM13(tester, busca: fonte);
      await _buscar(tester, 'rua da praia');
      expect(find.text(MapSearchTexts.semRede), findsOneWidget);

      falhar = false;
      await tester.tap(find.byKey(MapSearchResults.retryKey));
      await tester.pump();

      expect(fonte.chamadas, hasLength(2));
      expect(find.byKey(MapSearchResults.itemKey(0)), findsOneWidget);
    });

    testWidgets('escolher um lugar com limites abre o mapa nele, enquadrado, '
        'sem ponto do usuário, com as demandas ao redor', (tester) async {
      final container = await abrirM13(tester);
      await _buscar(tester, 'rua da praia');

      await tester.tap(find.byKey(MapSearchResults.itemKey(0)));
      await tester.pumpAndSettle();

      final lugar = kLugaresDeTeste.first;
      expect(find.byType(MapNoLocationView), findsNothing);
      final mapa = tester.widget<ReparaMapView>(find.byType(ReparaMapView));
      expect(mapa.ultimaLeitura, isNull);
      expect(mapa.origem, lugar.coordenada);
      final origem = container.read(mapOriginControllerProvider);
      expect(origem, isA<MapNoLugar>());
      expect((origem as MapNoLugar).centro, lugar.coordenada);
      // Os limites foram enquadrados (zoom de lugar, não o inicial).
      final camera = _camera(tester);
      expect(camera.zoom, lessThanOrEqualTo(ReparaMapView.zoomMaximoLugar));
      expect(camera.zoom, isNot(ReparaMapView.zoomInicial));
      final ponto = camera.latLngToScreenOffset(lugar.coordenada.toLatLng());
      final topo = tester.getRect(find.byType(CategoryFilterChips)).bottom;
      final cta = tester.getRect(find.byKey(MapPage.registerCtaKey));
      expect(ponto.dy, greaterThan(topo));
      expect(ponto.dy, lessThan(cta.top));
      // A busca do topo continua, com o nome do lugar (AC-8).
      expect(
        tester
            .widget<TextField>(find.byKey(MapSearchField.fieldKey))
            .controller!
            .text,
        lugar.nome,
      );
      expect(container.read(mapSearchControllerProvider), isA<BuscaInativa>());
    });

    testWidgets('no lugar, escolher outro lugar move a câmera e muda a origem '
        '(AC-8)', (tester) async {
      final container = await abrirM13(tester);
      await _buscar(tester, 'rua da praia');
      await tester.tap(find.byKey(MapSearchResults.itemKey(0)));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(MapSearchField.fieldKey), 'moinhos');
      await tester.pump(kBuscaDebounce);
      await tester.pump();
      await tester.tap(find.byKey(MapSearchResults.itemKey(1)));
      await tester.pumpAndSettle();

      final outro = kLugaresDeTeste[1];
      final origem = container.read(mapOriginControllerProvider) as MapNoLugar;
      expect(origem.centro, outro.coordenada);
      final camera = _camera(tester);
      expect(camera.zoom, ReparaMapView.zoomLugar);
      expect(camera.center.latitude, closeTo(outro.coordenada.latitude, 0.01));
    });

    testWidgets('a coordenada do lugar não vai para a semântica nem para o '
        'toString da origem', (tester) async {
      final handle = tester.ensureSemantics();
      final container = await abrirM13(tester);
      await _buscar(tester, 'rua da praia');
      await tester.tap(find.byKey(MapSearchResults.itemKey(0)));
      await tester.pumpAndSettle();

      final lat = kLugaresDeTeste.first.coordenada.latitude.toString();
      expect(find.bySemanticsLabel(RegExp(RegExp.escape(lat))), findsNothing);
      expect(
        container.read(mapOriginControllerProvider).toString(),
        isNot(contains(lat)),
      );
      handle.dispose();
    });

    for (final escala in [1.3, 2.0]) {
      testWidgets('360x640, texto $escala x, com resultados: sem overflow', (
        tester,
      ) async {
        await _pumpMap(
          tester,
          busca: FakeGeocodingSource(),
          leitura: const LocationPermissaoNegada(),
          screen: kSmallPhoneScreen,
          textScale: escala,
        );
        await _buscar(tester, 'rua da praia');
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(MapSearchResults), findsOneWidget);
      });
    }

    testWidgets('sem chave de busca a m13 mostra o campo desabilitado com a '
        'explicação e mantém "Usar minha localização"', (tester) async {
      await _pumpMap(
        tester,
        busca: null,
        leitura: const LocationPermissaoNegada(),
      );

      final handle = tester.ensureSemantics();

      expect(find.byType(MapNoLocationView), findsOneWidget);
      expect(find.byType(MapSearchField), findsNothing);
      expect(find.byKey(MapSearchField.fieldKey), findsNothing);
      expect(find.text(MapNoLocationView.buscaIndisponivel), findsOneWidget);
      // Anunciado como desabilitado, com o rótulo do campo.
      final campo = tester.getSemantics(
        find.bySemanticsLabel(MapLocationTexts.campoEndereco),
      );
      expect(
        campo,
        matchesSemantics(
          label: MapLocationTexts.campoEndereco,
          hasEnabledState: true,
          isEnabled: false,
        ),
      );
      expect(
        find.byKey(MapNoLocationView.usarMinhaLocalizacaoKey),
        findsOneWidget,
      );
      handle.dispose();
    });
  });
}

class _SemAnimacoes implements AccessibilityFeatures {
  const _SemAnimacoes();

  @override
  bool get disableAnimations => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => false;
}
