// Testes do shell (T6, AC-6): bottom nav "Mapa" / "Meus protocolos", estado dos
// ramos preservado e fluxo de registro / detalhe de protocolo em tela cheia.
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:repara/app/router/app_router.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/features/account/presentation/pages/account_page.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/data/mock/mock_scenario.dart';
import 'package:repara/features/demands/domain/entities/status_ocorrencia.dart';
import 'package:repara/features/map/application/map_origin_controller.dart';
import 'package:repara/features/map/application/map_origin_state.dart';
import 'package:repara/features/map/data/map_tile_source.dart';
import 'package:repara/features/map/presentation/pages/map_page.dart';
import 'package:repara/features/map/presentation/widgets/category_filter_chips.dart';
import 'package:repara/features/map/presentation/widgets/demand_marker.dart';
import 'package:repara/features/map/presentation/widgets/repara_map_view.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/data/location_service.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';
import 'package:repara/features/report/presentation/pages/capture_page.dart';
import 'package:repara/features/report/presentation/pages/success_page.dart';
import 'package:repara/features/tracking/presentation/pages/my_protocols_page.dart';
import 'package:repara/features/tracking/presentation/pages/protocol_detail_page.dart';

import '../helpers/acesso_overrides.dart';
import '../helpers/fakes/fake_location_service.dart';
import '../helpers/fakes/fake_tile_provider.dart';
import '../helpers/map_overrides.dart';
import '../helpers/map_pins.dart';
import '../helpers/test_screen.dart';

Future<void> _pump(
  WidgetTester tester, {
  String initialLocation = AppRoutes.map,
  Size screen = kPhoneScreen,
  double textScale = 1.0,
  List<Override> overrides = const <Override>[],
  FakeLocationService? location,
  LocationState? leitura = kLeituraDeTeste,
  MapTileSource? tileSource,
}) async {
  useTestScreen(tester, size: screen, textScale: textScale);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        // Sem rede nem plugin de localização (AC-20): tiles e GPS falsos.
        ...overridesDoMapa(
          leitura: leitura,
          location: location,
          tileSource: tileSource,
        ),
        ...overrides,
        reparaRepositoryProvider.overrideWithValue(
          MockReparaRepository(
            scenario: MockScenario.success,
            defaultDelay: Duration.zero,
          ),
        ),
      ],
      child: MaterialApp.router(
        routerConfig: buildAppRouter(initialLocation: initialLocation),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Se a aba [tab] anuncia "selecionado" na árvore de semântica.
bool _isSelected(WidgetTester tester, Finder tab) =>
    tester.getSemantics(tab).getSemanticsData().flagsCollection.isSelected ==
    Tristate.isTrue;

/// Toca num pino que está inteiro na faixa livre do mapa (abaixo do pill,
/// acima do CTA e do sheet, fora da coluna de controles) e devolve o id da
/// demanda. O mapa só desenha os pinos que cabem na tela, então nem todos
/// existem na árvore.
Future<String> _selecionarUmPino(WidgetTester tester) async {
  final topoBottom = tester.getRect(find.byType(CategoryFilterChips)).bottom;
  final cta = tester.getRect(find.byKey(MapPage.registerCtaKey));
  final screenWidth = tester.view.physicalSize.width;
  final livres = pinosNoMapa(tester).where((m) {
    final r = tester.getRect(m.finder);
    return r.top >= topoBottom &&
        r.bottom <= cta.top &&
        r.right <= screenWidth - 72 &&
        !r.overlaps(cta);
  });
  expect(livres, isNotEmpty);
  final marker = livres.first;
  await tester.tapAt(tester.getRect(marker.finder).center);
  await tester.pumpAndSettle();
  return marker.id;
}

/// Câmera do mapa da tela.
MapCamera _camera(WidgetTester tester) =>
    tester.widget<FlutterMap>(find.byType(FlutterMap)).mapController!.camera;

final _nav = find.byType(NavigationBar);
final _mapTab = find.widgetWithText(NavigationDestination, 'Mapa');
final _protocolsTab = find.widgetWithText(
  NavigationDestination,
  'Meus protocolos',
);
final _contaTab = find.widgetWithText(NavigationDestination, 'Conta');

void main() {
  testWidgets('abre no mapa com a bottom nav e a aba Mapa selecionada', (
    WidgetTester tester,
  ) async {
    await _pump(tester);

    expect(find.byType(MapPage), findsOneWidget);
    expect(_nav, findsOneWidget);
    expect(_mapTab, findsOneWidget);
    expect(_protocolsTab, findsOneWidget);
    expect(_isSelected(tester, _mapTab), isTrue);
    expect(_isSelected(tester, _protocolsTab), isFalse);
  });

  testWidgets('trocar para Meus protocolos seleciona a aba e mostra o vazio', (
    WidgetTester tester,
  ) async {
    await _pump(tester);

    await tester.tap(_protocolsTab);
    await tester.pumpAndSettle();

    expect(find.byType(MyProtocolsPage), findsOneWidget);
    expect(find.text('Nenhum protocolo ainda'), findsOneWidget);
    expect(_nav, findsOneWidget);
    expect(_isSelected(tester, _protocolsTab), isTrue);
    expect(_isSelected(tester, _mapTab), isFalse);
  });

  testWidgets('abas têm alvo de toque de pelo menos 48 dp', (
    WidgetTester tester,
  ) async {
    await _pump(tester);

    for (final tab in [_mapTab, _protocolsTab, _contaTab]) {
      final size = tester.getSize(tab);
      expect(size.width, greaterThanOrEqualTo(ReparaSizes.minTouchTarget));
      expect(size.height, greaterThanOrEqualTo(ReparaSizes.minTouchTarget));
    }
  });

  testWidgets('a bottom nav tem 3 abas: Mapa, Meus protocolos e Conta', (
    WidgetTester tester,
  ) async {
    await _pump(tester);

    expect(find.byType(NavigationDestination), findsNWidgets(3));
    expect(_contaTab, findsOneWidget);
    expect(_isSelected(tester, _contaTab), isFalse);
  });

  testWidgets('trocar para Conta seleciona a aba e mostra o estado anônimo', (
    WidgetTester tester,
  ) async {
    await _pump(tester, overrides: [acessoOverride()]);

    await tester.tap(_contaTab);
    await tester.pumpAndSettle();

    expect(find.byType(AccountPage), findsOneWidget);
    expect(find.text('Você está sem conta'), findsOneWidget);
    expect(_nav, findsOneWidget);
    expect(_isSelected(tester, _contaTab), isTrue);
    expect(_isSelected(tester, _mapTab), isFalse);

    // Voltar ao mapa retoma a aba do mapa.
    await tester.tap(_mapTab);
    await tester.pumpAndSettle();
    expect(find.byType(MapPage), findsOneWidget);
    expect(_isSelected(tester, _mapTab), isTrue);
  });

  testWidgets('trocar de aba e voltar preserva a origem e a seleção do mapa', (
    WidgetTester tester,
  ) async {
    await _pump(tester);
    // Com a posição do usuário o mapa é montado (sem ela, só o aguardo).
    expect(find.byType(ReparaMapView), findsOneWidget);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MapPage)),
    );
    final origemAntes = container.read(mapOriginControllerProvider);
    expect(origemAntes, isA<MapNoUsuario>());
    expect((origemAntes as MapNoUsuario).origem, kLeituraDeTeste.coordenada);

    final id = await _selecionarUmPino(tester);
    bool isSelected() => tester
        .widget<DemandMarker>(pinoDaDemanda(id, skipOffstage: false))
        .selected;
    expect(isSelected(), isTrue);
    final cameraAntes = _camera(tester);

    await tester.tap(_protocolsTab);
    await tester.pumpAndSettle();
    expect(find.byType(MyProtocolsPage), findsOneWidget);

    await tester.tap(_mapTab);
    await tester.pumpAndSettle();

    // A origem é a mesma (não voltou a "aguardando" nem foi relida) e a
    // câmera ficou onde estava.
    expect(container.read(mapOriginControllerProvider), origemAntes);
    expect(_camera(tester).center, cameraAntes.center);
    expect(_camera(tester).zoom, cameraAntes.zoom);
    expect(find.byType(ReparaMapView), findsOneWidget);
    expect(isSelected(), isTrue);
  });

  group('leitura da localização ao trocar de aba (Security M1)', () {
    testWidgets('sair da aba do mapa para a leitura e voltar a retoma', (
      WidgetTester tester,
    ) async {
      final location = FakeLocationService();
      addTearDown(location.fechar);
      await _pump(tester, location: location, leitura: null);
      expect(location.ouvintesAtivos, 1);

      await tester.tap(_protocolsTab);
      await tester.pumpAndSettle();
      expect(find.byType(MyProtocolsPage), findsOneWidget);
      // A MapPage segue montada (indexedStack), mas sem GPS.
      expect(find.byType(MapPage, skipOffstage: false), findsOneWidget);
      expect(location.ouvintesAtivos, 0);

      await tester.tap(_mapTab);
      await tester.pumpAndSettle();
      expect(location.ouvintesAtivos, 1);
      expect(location.pedidosDePermissaoRecebidos, [false, false]);

      // A posição que chega depois da volta tira o mapa do aguardo.
      location.emitir(kLeituraDeTeste);
      await tester.pumpAndSettle();
      expect(find.byType(ReparaMapView), findsOneWidget);
    });

    testWidgets('com o usuário posicionado a volta não assina de novo', (
      WidgetTester tester,
    ) async {
      final location = FakeLocationService(inicial: kLeituraDeTeste);
      addTearDown(location.fechar);
      await _pump(tester, location: location);
      expect(location.ouvintesAtivos, 0);

      await tester.tap(_protocolsTab);
      await tester.pumpAndSettle();
      await tester.tap(_mapTab);
      await tester.pumpAndSettle();

      expect(location.ouvintesAtivos, 0);
      expect(location.pedidosDePermissaoRecebidos, [false]);
    });

    testWidgets('quem disse "Agora não" continua sem leitura na volta', (
      WidgetTester tester,
    ) async {
      final location = FakeLocationService(
        inicial: const LocationPermissaoNegada(),
      );
      addTearDown(location.fechar);
      await _pump(tester, location: location);
      // "Agora não" agora é da m12; aqui a recusa vem direto do controller.
      ProviderScope.containerOf(tester.element(find.byType(MapPage)))
          .read(mapOriginControllerProvider.notifier)
          .recusar();
      await tester.pumpAndSettle();
      expect(location.ouvintesAtivos, 0);

      await tester.tap(_protocolsTab);
      await tester.pumpAndSettle();
      await tester.tap(_mapTab);
      await tester.pumpAndSettle();

      expect(location.ouvintesAtivos, 0);
      expect(location.pedidosDePermissaoRecebidos, [false]);
    });

    testWidgets('"Registrar ocorrência" em Meus protocolos mantém o mapa sem '
        'leitura por baixo do fluxo e a volta ao mapa retoma (Security M-1)', (
      WidgetTester tester,
    ) async {
      final location = FakeLocationService();
      addTearDown(location.fechar);
      await _pump(tester, location: location, leitura: null);
      await tester.tap(_protocolsTab);
      await tester.pumpAndSettle();
      expect(location.ouvintesAtivos, 0);

      await tester.tap(find.byKey(MyProtocolsPage.registerKey));
      await tester.pumpAndSettle();

      // A aba do mapa voltou a ser a ativa por baixo do fluxo, sem GPS.
      expect(find.byType(CapturePage), findsOneWidget);
      expect(location.ouvintesAtivos, 0);
      expect(location.pedidosDePermissaoRecebidos, [false]);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(find.byType(MapPage), findsOneWidget);
      expect(location.ouvintesAtivos, 1);
      expect(location.pedidosDePermissaoRecebidos, [false, false]);
    });

    testWidgets('registro, depois /protocolos e a aba Mapa: retoma uma vez só '
        '(L-1)', (WidgetTester tester) async {
      final location = FakeLocationService();
      addTearDown(location.fechar);
      await _pump(tester, location: location, leitura: null);

      await tester.tap(find.byKey(MapPage.registerCtaKey));
      await tester.pumpAndSettle();
      expect(location.ouvintesAtivos, 0);

      GoRouter.of(tester.element(find.byType(CapturePage)))
          .go(AppRoutes.protocolos);
      await tester.pumpAndSettle();
      expect(find.byType(MyProtocolsPage), findsOneWidget);
      expect(location.ouvintesAtivos, 0);

      await tester.tap(_mapTab);
      await tester.pumpAndSettle();

      expect(location.ouvintesAtivos, 1);
      expect(location.pedidosDePermissaoRecebidos, [false, false]);
    });

    testWidgets(
      'app em /protocolos: "Registrar" antes de o ramo do mapa existir '
      'mantém a leitura desligada e a volta retoma (M-1)',
      (WidgetTester tester) async {
        final location = FakeLocationService();
        addTearDown(location.fechar);
        await _pump(
          tester,
          initialLocation: AppRoutes.protocolos,
          location: location,
          leitura: null,
        );
        expect(location.ouvintesAtivos, 0);

        await tester.tap(find.byKey(MyProtocolsPage.registerKey));
        await tester.pumpAndSettle();

        // O ramo do mapa nasce por baixo da captura, mas não liga o GPS.
        expect(find.byType(CapturePage), findsOneWidget);
        expect(location.ouvintesAtivos, 0);

        await tester.tap(find.text('Cancelar'));
        await tester.pumpAndSettle();

        expect(find.byType(MapPage), findsOneWidget);
        expect(location.ouvintesAtivos, 1);
      },
    );

    testWidgets('cold start em /report/capture: o mapa não liga o GPS por '
        'baixo da captura e a saída do fluxo retoma (L1)', (
      WidgetTester tester,
    ) async {
      final location = FakeLocationService();
      addTearDown(location.fechar);
      await _pump(
        tester,
        initialLocation: AppRoutes.reportCapture,
        location: location,
        leitura: null,
      );

      expect(find.byType(CapturePage), findsOneWidget);
      expect(location.ouvintesAtivos, 0);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(find.byType(MapPage), findsOneWidget);
      expect(location.ouvintesAtivos, 1);
    });

    testWidgets('flag presa: suspender sem navegar ao fluxo e mudar de rota '
        'libera a retomada (L2)', (WidgetTester tester) async {
      final location = FakeLocationService();
      addTearDown(location.fechar);
      await _pump(tester, location: location, leitura: null);
      expect(location.ouvintesAtivos, 1);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(MapPage)),
      );
      final origem = container.read(mapOriginControllerProvider.notifier);

      origem.suspenderParaRegistro();
      expect(origem.emRegistro, isTrue);
      expect(location.ouvintesAtivos, 0);

      GoRouter.of(tester.element(find.byType(MapPage)))
          .go(AppRoutes.protocolos);
      await tester.pumpAndSettle();
      expect(origem.emRegistro, isFalse);

      await tester.tap(_mapTab);
      await tester.pumpAndSettle();
      expect(location.ouvintesAtivos, 1);
    });

    testWidgets(
      'flag presa: "Usar minha localização" (indisponível) na m13 limpa a '
      'flag e '
      'volta a ler (L2)',
      (WidgetTester tester) async {
        final location = FakeLocationService(
          inicial: const LocationIndisponivel(),
        );
        addTearDown(location.fechar);
        await _pump(tester, location: location, leitura: null);
        final container = ProviderScope.containerOf(
          tester.element(find.byType(MapPage)),
        );
        final origem = container.read(mapOriginControllerProvider.notifier);
        origem.suspenderParaRegistro();
        expect(origem.emRegistro, isTrue);

        final tentar = find.text('Usar minha localização');
        await tester.ensureVisible(tentar);
        await tester.pumpAndSettle();
        await tester.tap(tentar);
        await tester.pump();

        expect(origem.emRegistro, isFalse);
        // A leitura recomeçou (o fake devolve "indisponível" na hora).
        expect(location.pedidosDePermissaoRecebidos, [false, false]);
      },
    );

    testWidgets('tocar na aba atual não mexe na leitura', (
      WidgetTester tester,
    ) async {
      final location = FakeLocationService();
      addTearDown(location.fechar);
      await _pump(tester, location: location, leitura: null);
      expect(location.ouvintesAtivos, 1);

      await tester.tap(_mapTab);
      await tester.pumpAndSettle();

      expect(location.ouvintesAtivos, 1);
      expect(location.pedidosDePermissaoRecebidos, [false]);
    });
  });

  testWidgets('com a aba do mapa oculta, girar a tela não pede tiles (Security '
      'L-3)', (WidgetTester tester) async {
    final provedores = <FakeTileProvider>[];
    int pedidos() => provedores.fold(0, (soma, p) => soma + p.pedidos);
    await _pump(
      tester,
      tileSource: fakeTileSource(
        criarTileProvider: () {
          final provider = FakeTileProvider();
          provedores.add(provider);
          return provider;
        },
      ),
    );
    expect(pedidos(), greaterThan(0));

    await tester.tap(_protocolsTab);
    await tester.pumpAndSettle();
    final antes = pedidos();

    // Rotação com o mapa oculto (indexedStack).
    useTestScreen(tester, size: Size(kPhoneScreen.height, kPhoneScreen.width));
    await tester.pumpAndSettle();

    expect(find.byType(MyProtocolsPage), findsOneWidget);
    expect(pedidos(), antes);
  });

  testWidgets('voltar à aba do mapa depois de girar a tela: sem overflow e o '
      'mapa no novo tamanho', (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(_protocolsTab);
    await tester.pumpAndSettle();

    final paisagem = Size(kPhoneScreen.height, kPhoneScreen.width);
    useTestScreen(tester, size: paisagem);
    await tester.pumpAndSettle();

    await tester.tap(_mapTab);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(FlutterMap)).width, paisagem.width);
  });

  testWidgets('com o registro aberto por cima, girar a tela não pede tiles ao '
      'mapa congelado', (WidgetTester tester) async {
    final provedores = <FakeTileProvider>[];
    int pedidos() => provedores.fold(0, (soma, p) => soma + p.pedidos);
    await _pump(
      tester,
      tileSource: fakeTileSource(
        criarTileProvider: () {
          final provider = FakeTileProvider();
          provedores.add(provider);
          return provider;
        },
      ),
    );
    await tester.tap(find.byKey(MapPage.registerCtaKey));
    await tester.pumpAndSettle();
    expect(find.byType(CapturePage), findsOneWidget);
    final antes = pedidos();

    useTestScreen(tester, size: Size(kPhoneScreen.height, kPhoneScreen.width));
    await tester.pumpAndSettle();

    expect(find.byType(CapturePage), findsOneWidget);
    expect(pedidos(), antes);
  });

  testWidgets('tocar na aba atual mantém a origem e a seleção do mapa', (
    WidgetTester tester,
  ) async {
    await _pump(tester);

    final id = await _selecionarUmPino(tester);
    bool isSelected() => tester
        .widget<DemandMarker>(pinoDaDemanda(id, skipOffstage: false))
        .selected;
    expect(isSelected(), isTrue);

    await tester.tap(_mapTab);
    await tester.pumpAndSettle();

    expect(find.byType(MapPage), findsOneWidget);
    expect(_isSelected(tester, _mapTab), isTrue);
    expect(find.byType(ReparaMapView), findsOneWidget);
    expect(isSelected(), isTrue);
  });

  testWidgets('tocar na aba Meus protocolos já ativa permanece nela', (
    WidgetTester tester,
  ) async {
    await _pump(tester, initialLocation: AppRoutes.protocolos);

    await tester.tap(_protocolsTab);
    await tester.pumpAndSettle();

    expect(find.byType(MyProtocolsPage), findsOneWidget);
    expect(_isSelected(tester, _protocolsTab), isTrue);
  });

  testWidgets(
    'captura abre em tela cheia, sem a nav, e voltar restaura o mapa',
    (WidgetTester tester) async {
      await _pump(tester);

      await tester.tap(find.byKey(MapPage.registerCtaKey));
      await tester.pumpAndSettle();

      expect(find.byType(CapturePage), findsOneWidget);
      expect(_nav, findsNothing);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(find.byType(CapturePage), findsNothing);
      expect(find.byType(MapPage), findsOneWidget);
      expect(_nav, findsOneWidget);
    },
  );

  for (final route in [
    AppRoutes.reportCapture,
    AppRoutes.reportDetails,
    AppRoutes.reportSimilar,
  ]) {
    testWidgets('rota $route não mostra a bottom nav', (
      WidgetTester tester,
    ) async {
      await _pump(tester, initialLocation: route);

      expect(_nav, findsNothing);
    });
  }

  testWidgets(
    'rota ${AppRoutes.reportSuccess} com resultado não mostra a nav',
    (WidgetTester tester) async {
      await _pump(
        tester,
        initialLocation: AppRoutes.reportSuccess,
        overrides: [
          resultadoEnvioProvider.overrideWithValue(
            ResultadoEnvio(
              codigoRastreio: '00000001',
              statusOcorrencia: StatusOcorrencia.recebida,
              registradoEm: DateTime(2026, 11, 17),
            ),
          ),
        ],
      );

      expect(find.byType(SuccessPage), findsOneWidget);
      expect(_nav, findsNothing);
    },
  );

  testWidgets('/protocolos/:codigo abre em tela cheia, sem a nav', (
    WidgetTester tester,
  ) async {
    await _pump(tester, initialLocation: AppRoutes.protocolo('RP-123'));

    expect(find.byType(ProtocolDetailPage), findsOneWidget);
    // A tela 06 real (T17) substitui o placeholder da T6: o código não existe
    // no mock, então mostra o erro curado, sempre em tela cheia.
    expect(find.text('Acompanhamento'), findsOneWidget);
    expect(
      find.textContaining('Não encontramos um protocolo com este código'),
      findsOneWidget,
    );
    expect(_nav, findsNothing);
  });

  testWidgets('/protocolos abre a aba Meus protocolos com a nav', (
    WidgetTester tester,
  ) async {
    await _pump(tester, initialLocation: AppRoutes.protocolos);

    expect(find.byType(MyProtocolsPage), findsOneWidget);
    expect(_nav, findsOneWidget);
    expect(_isSelected(tester, _protocolsTab), isTrue);
  });

  group('360x640, textScale 1.0', () {
    testWidgets('mapa com a nav: chips e CTA inteiros acima da nav', (
      WidgetTester tester,
    ) async {
      await _pump(tester, screen: kSmallPhoneScreen);

      expect(tester.takeException(), isNull);
      final nav = tester.getRect(_nav);
      final cta = tester.getRect(find.byKey(MapPage.registerCtaKey));
      expect(cta.bottom, lessThanOrEqualTo(nav.top));
      expect(find.byType(CategoryFilterChips), findsOneWidget);
      expect(
        tester.getRect(find.byType(CategoryFilterChips)).bottom,
        lessThanOrEqualTo(cta.top),
      );
    });
  });

  group('360x640, textScale 1.3', () {
    testWidgets('mapa: sem overflow e CTA acima da nav', (
      WidgetTester tester,
    ) async {
      await _pump(tester, screen: kSmallPhoneScreen, textScale: 1.3);

      expect(tester.takeException(), isNull);
      final nav = tester.getRect(_nav);
      expect(nav.bottom, kSmallPhoneScreen.height);
      expect(nav.height, ReparaSizes.bottomNavHeight);

      // Sem dupla subtração nem CTA escondido atrás da nav: o CTA fica acima
      // dela, com a folga da base.
      final cta = tester.getRect(find.byKey(MapPage.registerCtaKey));
      expect(cta.bottom, lessThanOrEqualTo(nav.top));
      expect(nav.top - cta.bottom, lessThan(ReparaSpacing.xl));
    });

    testWidgets('Meus protocolos: sem overflow', (WidgetTester tester) async {
      await _pump(
        tester,
        initialLocation: AppRoutes.protocolos,
        screen: kSmallPhoneScreen,
        textScale: 1.3,
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Nenhum protocolo ainda'), findsOneWidget);
    });
  });

  group('barra de abas (T12, AC-20)', () {
    testWidgets(
      '360x640 com escala 2.0: sem overflow e abas com alvo de 48 dp',
      (WidgetTester tester) async {
        await _pump(tester, screen: kSmallPhoneScreen, textScale: 2.0);

        expect(tester.takeException(), isNull);
        final nav = tester.getRect(_nav);
        expect(nav.width, kSmallPhoneScreen.width);
        for (final tab in [_mapTab, _protocolsTab, _contaTab]) {
          final size = tester.getSize(tab);
          expect(size.width, greaterThanOrEqualTo(ReparaSizes.minTouchTarget));
          expect(size.height, greaterThanOrEqualTo(ReparaSizes.minTouchTarget));
        }
      },
    );

    testWidgets('área segura inferior: a barra cresce por baixo e o conteúdo '
        'fica acima do indicador da casa', (WidgetTester tester) async {
      await _pump(tester);
      tester.view.viewPadding = const FakeViewPadding(bottom: 34);
      tester.view.padding = const FakeViewPadding(bottom: 34);
      addTearDown(tester.view.resetPadding);
      await tester.pumpAndSettle();

      // A barra (64 dp) fica acima da área segura; a superfície branca desce
      // até a borda da tela, por baixo do indicador da casa.
      final nav = tester.getRect(_nav);
      expect(nav.height, ReparaSizes.bottomNavHeight);
      expect(nav.bottom, kPhoneScreen.height - 34);
      final superficie = tester.getRect(
        find.ancestor(of: _nav, matching: find.byType(SafeArea)),
      );
      expect(superficie.bottom, kPhoneScreen.height);
      final rotulo = tester.getRect(find.text('Mapa'));
      expect(rotulo.bottom, lessThanOrEqualTo(nav.bottom));
    });

    testWidgets(
      'aba ativa usa o token de marca; a inativa usa o token de texto '
      'secundário',
      (WidgetTester tester) async {
        await _pump(tester);

        Color? corDoRotulo(Finder aba, String texto) => tester
            .widget<Text>(find.descendant(of: aba, matching: find.text(texto)))
            .style
            ?.color;

        expect(corDoRotulo(_mapTab, 'Mapa'), ReparaColors.brandInk);
        expect(
          corDoRotulo(_protocolsTab, 'Meus protocolos'),
          ReparaColors.inkFaint,
        );
      },
    );
  });
}
