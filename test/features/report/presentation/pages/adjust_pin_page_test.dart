// Testes da tela Ajustar local (AC-14, AC-24; redesign AC-18). O rascunho vem
// pré-carregado e a navegação usa um GoRouter de teste: `/` -> captura ->
// Detalhes real -> Ajustar local real, sobre o mapa real com tiles falsos.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:repara/app/router/app_routes.dart';
import 'package:repara/app/theme/app_theme.dart';
import 'package:repara/core/widgets/primary_button.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/data/mock/mock_scenario.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/map/data/map_tile_source.dart';
import 'package:repara/features/map/domain/map_projection.dart';
import 'package:repara/features/map/presentation/widgets/repara_map_view.dart';
import 'package:repara/features/report/application/report_draft_controller.dart';
import 'package:repara/features/report/application/report_draft_state.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/domain/ajuste_pino.dart';
import 'package:repara/features/report/domain/origem_localizacao.dart';
import 'package:repara/features/report/presentation/pages/adjust_pin_page.dart';
import 'package:repara/features/report/presentation/pages/details_page.dart';
import 'package:repara/features/report/presentation/widgets/details_location_card.dart';

import '../../../../helpers/fakes/fake_tile_provider.dart';
import '../../../../helpers/test_screen.dart';

const _gps = Coordenada(latitude: -30.0346, longitude: -51.23);

final Uint8List _foto = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

class _PreloadedDraft extends ReportDraftController {
  _PreloadedDraft(this._initial);

  final ReportDraftState _initial;

  @override
  ReportDraftState build() => _initial;
}

ReportDraftState _draft({
  bool coordenada = true,
  Coordenada? atual,
  Coordenada? gps,
  OrigemLocalizacao origem = OrigemLocalizacao.gps,
}) {
  return ReportDraftState(
    fotos: [_foto],
    coordenada: coordenada ? (atual ?? _gps) : null,
    coordenadaGps: gps,
    precisaoMetros: 8.4,
    origemLocalizacao: origem,
  );
}

class _Harness {
  _Harness(this.container, this.router);

  final ProviderContainer container;
  final GoRouter router;

  ReportDraftState get draft => container.read(reportDraftControllerProvider);
}

/// Pilha `/ -> captura -> detalhes -> ajustar local` (como no app).
Future<_Harness> _open(
  WidgetTester tester, {
  required ReportDraftState draft,
  Size size = kPhoneScreen,
  double textScale = 1.0,
  String start = AppRoutes.reportAdjustPin,
}) async {
  useTestScreen(tester, size: size, textScale: textScale);
  final container = ProviderContainer(
    overrides: [
      reparaRepositoryProvider.overrideWithValue(
        MockReparaRepository(
          scenario: MockScenario.success,
          defaultDelay: Duration.zero,
        ),
      ),
      reportDraftControllerProvider.overrideWith(() => _PreloadedDraft(draft)),
      mapTileSourceProvider.overrideWithValue(fakeTileSource()),
    ],
  );
  addTearDown(container.dispose);

  Widget marker(String text) => Scaffold(body: Text(text));
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => marker('mapa')),
      GoRoute(
        path: AppRoutes.reportCapture,
        builder: (_, _) => marker('captura'),
      ),
      GoRoute(
        path: AppRoutes.reportDetails,
        builder: (_, _) => const DetailsPage(),
      ),
      GoRoute(
        path: AppRoutes.reportAdjustPin,
        builder: (_, _) => const AdjustPinPage(),
      ),
    ],
  );
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  router.push<void>(AppRoutes.reportCapture).ignore();
  await tester.pumpAndSettle();
  router.push<void>(AppRoutes.reportDetails).ignore();
  await tester.pumpAndSettle();
  if (start == AppRoutes.reportAdjustPin) {
    router.push<void>(AppRoutes.reportAdjustPin).ignore();
    await tester.pumpAndSettle();
  }
  return _Harness(container, router);
}

final _map = find.byType(FlutterMap);
final _confirm = find.byKey(AdjustPinPage.confirmKey);
final _recenter = find.byKey(AdjustPinPage.recenterKey);
final _warning = find.byKey(AdjustPinPage.limitWarningKey);

/// Distância mostrada na tela, em metros.
int _shownDistance(WidgetTester tester) {
  final text = tester
      .widgetList<Text>(find.textContaining('do ponto que o GPS marcou'))
      .where((t) => t.data!.startsWith('A '))
      .single
      .data!;
  return int.parse(
    RegExp(r'^A (\d+) m do ponto que o GPS marcou$')
        .firstMatch(text)!
        .group(1)!,
  );
}

double _draftDistance(_Harness h) => distanceMeters(_gps, h.draft.coordenada!);

bool _confirmEnabled(WidgetTester tester) =>
    tester.widget<PrimaryButton>(_confirm).onPressed != null;

/// Arrasta o mapa (o pino fica parado no centro).
Future<void> _dragMap(WidgetTester tester, Offset delta) async {
  await tester.drag(_map, delta);
  await tester.pumpAndSettle();
}

void _expectMinTouchTarget(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48), reason: '$finder largura');
  expect(size.height, greaterThanOrEqualTo(48), reason: '$finder altura');
}

void main() {
  group('layout e acessibilidade (AC-14, AC-24, AC-18)', () {
    testWidgets('mostra o mapa real, o texto de distância 0 m e os botões', (
      tester,
    ) async {
      await _open(tester, draft: _draft());

      expect(_map, findsOneWidget);
      expect(find.text(AdjustPinPage.instruction), findsOneWidget);
      expect(find.text(AdjustPinPage.confirmLabel), findsOneWidget);
      expect(find.text(AdjustPinPage.recenterLabel), findsOneWidget);
      expect(find.text(ReparaMapView.rotuloGps), findsOneWidget);
      expect(find.byType(CircleLayer), findsOneWidget);
      expect(_shownDistance(tester), 0);
      expect(_warning, findsNothing);
      expect(_confirmEnabled(tester), isTrue);
    });

    testWidgets('alvos de toque de pelo menos 48 dp', (tester) async {
      await _open(tester, draft: _draft());

      _expectMinTouchTarget(tester, find.byTooltip('Voltar'));
      _expectMinTouchTarget(tester, _confirm);
      _expectMinTouchTarget(tester, _recenter);
      _expectMinTouchTarget(
        tester,
        find.byTooltip(ReparaMapView.rotuloAproximar),
      );
      _expectMinTouchTarget(
        tester,
        find.byTooltip(ReparaMapView.rotuloAfastar),
      );
    });

    testWidgets('a ponta do pino fica no centro do mapa e não se move', (
      tester,
    ) async {
      await _open(tester, draft: _draft());
      final pino = find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            w.properties.label == ReparaMapView.rotuloPinoCentral,
      );

      final antes = tester.getRect(pino).bottomCenter;
      expect(antes.dx, closeTo(tester.getRect(_map).center.dx, 0.01));
      expect(antes.dy, closeTo(tester.getRect(_map).center.dy, 0.01));

      await _dragMap(tester, const Offset(-60, 40));
      expect(tester.getRect(pino).bottomCenter, antes);
    });

    testWidgets('a coordenada não aparece na semântica nem em textos', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _open(tester, draft: _draft());
      await _dragMap(tester, const Offset(-30, 0));

      expect(find.bySemanticsLabel(RegExp(r'30[.,]0')), findsNothing);
      expect(find.bySemanticsLabel(RegExp(r'51[.,]2')), findsNothing);
      expect(find.textContaining('-30.0'), findsNothing);
      expect(find.textContaining('-51.2'), findsNothing);
      expect(
        find.bySemanticsLabel(ReparaMapView.rotuloPinoCentral),
        findsOneWidget,
      );
      handle.dispose();
    });

    for (final scale in [1.3, 2.0]) {
      testWidgets('360x640 com texto x$scale: sem estouro e atribuição '
          'visível acima dos botões', (tester) async {
        await _open(
          tester,
          draft: _draft(),
          size: kSmallPhoneScreen,
          textScale: scale,
        );
        expect(tester.takeException(), isNull);

        final atribuicao = tester.getRect(find.text(kOsmAttribution));
        final mapa = tester.getRect(_map);
        expect(atribuicao.bottom, lessThanOrEqualTo(mapa.bottom));
        expect(atribuicao.top, greaterThanOrEqualTo(mapa.top));
        expect(atribuicao.left, greaterThanOrEqualTo(0));
        expect(atribuicao.right, lessThanOrEqualTo(360));
        // O mapa ainda tem espaço útil.
        expect(mapa.height, greaterThan(150));

        // Com o aviso do limite o painel cresce e continua sem estouro.
        await _dragMap(tester, const Offset(-300, 0));
        expect(_warning, findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('arrasto, distância e limite de 90 m', () {
    testWidgets('arrastar o mapa muda a distância mostrada', (tester) async {
      await _open(tester, draft: _draft());

      await _dragMap(tester, const Offset(-100, 0));

      // ~0,52 m por pixel em zoom 18 nesta latitude.
      expect(_shownDistance(tester), inInclusiveRange(40, 65));
    });

    testWidgets('a distância acompanha o movimento do mapa', (tester) async {
      await _open(tester, draft: _draft());

      await _dragMap(tester, const Offset(-60, 0));
      final perto = _shownDistance(tester);
      await _dragMap(tester, const Offset(-60, 0));
      final longe = _shownDistance(tester);

      expect(perto, greaterThan(0));
      expect(longe, greaterThan(perto));
    });

    testWidgets('arrastar para a esquerda e para baixo leva ao leste e ao '
        'norte do GPS', (tester) async {
      final h = await _open(tester, draft: _draft());

      await _dragMap(tester, const Offset(-40, 40));
      await tester.tap(_confirm);
      await tester.pumpAndSettle();

      final o = offsetMeters(origin: _gps, target: h.draft.coordenada!);
      expect(o.east, greaterThan(0));
      expect(o.north, greaterThan(0));
    });

    testWidgets('dentro de 90 m o botão confirmar fica habilitado, sem '
        'aviso', (tester) async {
      await _open(tester, draft: _draft());

      await _dragMap(tester, const Offset(-100, 0));

      expect(_confirmEnabled(tester), isTrue);
      expect(_warning, findsNothing);
    });

    testWidgets('além de 90 m desabilita confirmar e mostra o aviso', (
      tester,
    ) async {
      final h = await _open(tester, draft: _draft());

      await _dragMap(tester, const Offset(-300, 0));

      expect(_shownDistance(tester), greaterThan(limiteAjustePinoMetros));
      expect(_confirmEnabled(tester), isFalse);
      expect(_warning, findsOneWidget);
      expect(find.text(AdjustPinPage.limitWarning()), findsOneWidget);
      expect(find.textContaining('90 m'), findsWidgets);
      expect(find.textContaining('100 m'), findsNothing);

      // Tocar no botão desabilitado não confirma nem fecha a tela.
      await tester.tap(_confirm, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(AdjustPinPage), findsOneWidget);
      expect(h.draft.coordenada, _gps);
    });

    testWidgets('voltar ao limite reabilita confirmar e some o aviso', (
      tester,
    ) async {
      await _open(tester, draft: _draft());
      await _dragMap(tester, const Offset(-300, 0));
      expect(_confirmEnabled(tester), isFalse);

      await _dragMap(tester, const Offset(250, 0));

      expect(_confirmEnabled(tester), isTrue);
      expect(_warning, findsNothing);
    });

    testWidgets('o limite é relativo ao GPS original, não ao ajuste anterior', (
      tester,
    ) async {
      // Já ajustado 90 m a leste da leitura original.
      final ajustada = coordinateAtOffset(
        origin: _gps,
        eastMeters: 90,
        northMeters: 0,
      );
      await _open(
        tester,
        draft: _draft(
          atual: ajustada,
          gps: _gps,
          origem: OrigemLocalizacao.ajustada,
        ),
      );
      expect(_shownDistance(tester), 90);
      expect(_confirmEnabled(tester), isTrue);

      // Mais ~52 m a leste passa de 90 m do GPS original.
      await _dragMap(tester, const Offset(-100, 0));

      expect(_shownDistance(tester), greaterThan(limiteAjustePinoMetros));
      expect(_confirmEnabled(tester), isFalse);
      expect(_warning, findsOneWidget);
    });
  });

  group('botões de passo N/S/L/O (alternativa ao arrasto)', () {
    final north = find.byKey(AdjustPinPage.stepNorthKey);
    final south = find.byKey(AdjustPinPage.stepSouthKey);
    final east = find.byKey(AdjustPinPage.stepEastKey);
    final west = find.byKey(AdjustPinPage.stepWestKey);

    Future<void> press(
      WidgetTester tester,
      Finder button, [
      int times = 1,
    ]) async {
      for (var i = 0; i < times; i++) {
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
      }
    }

    testWidgets('rótulos em pt-BR e alvos de pelo menos 48 dp', (tester) async {
      await _open(tester, draft: _draft());

      for (final (finder, direcao) in [
        (north, 'norte'),
        (south, 'sul'),
        (east, 'leste'),
        (west, 'oeste'),
      ]) {
        expect(finder, findsOneWidget);
        expect(
          find.byTooltip('Mover 10 metros para o $direcao'),
          findsOneWidget,
        );
        _expectMinTouchTarget(tester, finder);
      }
      expect(find.text(AdjustPinPage.stepsHint), findsOneWidget);
    });

    testWidgets('cada passo move 10 m e a distância mostrada acompanha', (
      tester,
    ) async {
      await _open(tester, draft: _draft());

      await press(tester, north);
      expect(_shownDistance(tester), 10);
      await press(tester, east);
      // sqrt(10^2 + 10^2) = 14,1
      expect(_shownDistance(tester), 14);
      await press(tester, south);
      await press(tester, west);
      expect(_shownDistance(tester), 0);
      expect(_confirmEnabled(tester), isTrue);
    });

    for (final (nome, button, leste, norte) in [
      ('norte', north, 0, 1),
      ('sul', south, 0, -1),
      ('leste', east, 1, 0),
      ('oeste', west, -1, 0),
    ]) {
      testWidgets('3 passos para o $nome levam 30 m nessa direção', (
        tester,
      ) async {
        final h = await _open(tester, draft: _draft());
        await press(tester, button, 3);
        await tester.tap(_confirm);
        await tester.pumpAndSettle();

        final o = offsetMeters(origin: _gps, target: h.draft.coordenada!);
        expect(o.east, closeTo(30.0 * leste, 0.5));
        expect(o.north, closeTo(30.0 * norte, 0.5));
        expect(h.draft.origemLocalizacao, OrigemLocalizacao.ajustada);
      });
    }

    testWidgets('o passo não leva para fora de 90 m: para no limite, com '
        'confirmar habilitado e sem aviso', (tester) async {
      final h = await _open(tester, draft: _draft());

      await press(tester, east, 12);

      expect(_shownDistance(tester), 90);
      expect(_confirmEnabled(tester), isTrue);
      expect(_warning, findsNothing);

      await tester.tap(_confirm);
      await tester.pumpAndSettle();
      expect(
        _draftDistance(h),
        lessThanOrEqualTo(limiteAjustePinoMetros + 0.05),
      );
    });

    testWidgets('quem arrastou para fora do limite pode voltar passo a passo', (
      tester,
    ) async {
      await _open(tester, draft: _draft());
      await _dragMap(tester, const Offset(-300, 0));
      final fora = _shownDistance(tester);
      expect(_confirmEnabled(tester), isFalse);

      await press(tester, west);

      expect(_shownDistance(tester), lessThan(fora));
      expect(_shownDistance(tester), closeTo(fora - 10, 1.5));
    });

    testWidgets('depois de um passo o arrasto continua a partir dele', (
      tester,
    ) async {
      await _open(tester, draft: _draft());
      await press(tester, north, 2);
      expect(_shownDistance(tester), 20);

      await _dragMap(tester, const Offset(-60, 0));

      expect(_shownDistance(tester), greaterThan(20));
    });

    for (final scale in [1.3, 2.0]) {
      testWidgets('360x640 com texto x$scale: sem estouro, passos acessíveis '
          'e atribuição fora do painel', (tester) async {
        await _open(
          tester,
          draft: _draft(),
          size: kSmallPhoneScreen,
          textScale: scale,
        );
        expect(tester.takeException(), isNull);

        for (final button in [north, south, east, west]) {
          await tester.ensureVisible(button);
          await tester.pumpAndSettle();
          _expectMinTouchTarget(tester, button);
          final r = tester.getRect(button);
          expect(r.left, greaterThanOrEqualTo(0));
          expect(r.right, lessThanOrEqualTo(360));
        }
        await press(tester, north, 2);
        expect(_shownDistance(tester), 20);

        final atribuicao = tester.getRect(find.text(kOsmAttribution));
        final mapa = tester.getRect(_map);
        expect(atribuicao.bottom, lessThanOrEqualTo(mapa.bottom));
        expect(mapa.height, greaterThan(150));

        // Com o aviso do limite o painel cresce e continua sem estouro.
        await _dragMap(tester, const Offset(-300, 0));
        expect(_warning, findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('distância e acessibilidade do texto (L2, L3)', () {
    test('distanciaMostrada arredonda para cima acima do limite', () {
      expect(AdjustPinPage.distanciaMostrada(90.4), 91);
      expect(AdjustPinPage.distanciaMostrada(90.02), 91);
      expect(AdjustPinPage.distanciaMostrada(90), 90);
      // Dentro da folga numérica do limite não conta como acima.
      expect(AdjustPinPage.distanciaMostrada(90.005), 90);
      expect(AdjustPinPage.distanciaMostrada(89.6), 90);
      expect(AdjustPinPage.distanciaMostrada(42.4), 42);
    });

    testWidgets('a 90,4 m não diz "A 90 m": diz 91 m, desabilita o botão e '
        'mostra o aviso', (tester) async {
      final longe = coordinateAtOffset(
        origin: _gps,
        eastMeters: 90.4,
        northMeters: 0,
      );
      await _open(
        tester,
        draft: _draft(
          atual: longe,
          gps: _gps,
          origem: OrigemLocalizacao.ajustada,
        ),
      );

      expect(_shownDistance(tester), 91);
      expect(find.text('A 90 m do ponto que o GPS marcou'), findsNothing);
      expect(_confirmEnabled(tester), isFalse);
      expect(_warning, findsOneWidget);
    });

    testWidgets('a 89,6 m mostra 90 m com o botão habilitado', (tester) async {
      final quase = coordinateAtOffset(
        origin: _gps,
        eastMeters: 89.6,
        northMeters: 0,
      );
      await _open(
        tester,
        draft: _draft(
          atual: quase,
          gps: _gps,
          origem: OrigemLocalizacao.ajustada,
        ),
      );

      expect(_shownDistance(tester), 90);
      expect(_confirmEnabled(tester), isTrue);
      expect(_warning, findsNothing);
    });

    testWidgets('o texto da distância não é região viva (não anuncia a cada '
        'quadro do arrasto); o aviso do limite é', (tester) async {
      final handle = tester.ensureSemantics();
      await _open(tester, draft: _draft());

      final distancia = find.textContaining(
        RegExp(r'^A \d+ m do ponto que o GPS marcou$'),
      );
      expect(
        tester.getSemantics(distancia).flagsCollection.isLiveRegion,
        isFalse,
      );

      await _dragMap(tester, const Offset(-300, 0));
      expect(
        tester.getSemantics(distancia).flagsCollection.isLiveRegion,
        isFalse,
      );
      expect(
        tester
            .getSemantics(find.text(AdjustPinPage.limitWarning()))
            .flagsCollection
            .isLiveRegion,
        isTrue,
      );
      handle.dispose();
    });
  });

  group('Voltar para a posição do GPS', () {
    testWidgets('recentra na leitura: distância 0 m, aviso some e confirmar '
        'volta a valer', (tester) async {
      await _open(tester, draft: _draft());
      await _dragMap(tester, const Offset(-300, 0));
      expect(_confirmEnabled(tester), isFalse);

      await tester.tap(_recenter);
      await tester.pumpAndSettle();

      expect(_shownDistance(tester), 0);
      expect(_warning, findsNothing);
      expect(_confirmEnabled(tester), isTrue);
    });

    testWidgets('o mapa vai de fato até o GPS (a câmera termina na leitura)', (
      tester,
    ) async {
      final h = await _open(tester, draft: _draft());
      await _dragMap(tester, const Offset(-120, 80));

      await tester.tap(_recenter);
      await tester.pumpAndSettle();
      await tester.tap(_confirm);
      await tester.pumpAndSettle();

      expect(_draftDistance(h), lessThan(0.5));
    });

    testWidgets('com disableAnimations o mapa salta para o GPS', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await _open(tester, draft: _draft());
      await _dragMap(tester, const Offset(-120, 0));
      expect(_shownDistance(tester), greaterThan(0));

      await tester.tap(_recenter);
      await tester.pump();

      expect(_shownDistance(tester), 0);
    });
  });

  group('confirmar e voltar', () {
    testWidgets('confirmar grava a coordenada escolhida, mantém a precisão e '
        'volta', (tester) async {
      final h = await _open(tester, draft: _draft());
      await _dragMap(tester, const Offset(-40, 0));
      final mostrado = _shownDistance(tester);

      await tester.tap(_confirm);
      await tester.pumpAndSettle();

      expect(find.byType(AdjustPinPage), findsNothing);
      expect(find.byType(DetailsPage), findsOneWidget);
      expect(h.draft.origemLocalizacao, OrigemLocalizacao.ajustada);
      expect(h.draft.precisaoMetros, 8.4);
      expect(h.draft.coordenada, isNot(_gps));
      expect(h.draft.coordenadaGps, _gps);
      expect(_draftDistance(h), closeTo(mostrado, 0.5));
      expect(_draftDistance(h), lessThanOrEqualTo(limiteAjustePinoMetros));
    });

    testWidgets('arrastar e voltar ao GPS antes de confirmar não marca '
        '"ajustada manualmente" (L1)', (tester) async {
      final h = await _open(tester, draft: _draft());
      await _dragMap(tester, const Offset(-120, 80));
      expect(_shownDistance(tester), greaterThan(0));

      await tester.tap(_recenter);
      await tester.pumpAndSettle();
      await tester.tap(_confirm);
      await tester.pumpAndSettle();

      expect(find.byType(AdjustPinPage), findsNothing);
      expect(h.draft.origemLocalizacao, OrigemLocalizacao.gps);
      expect(h.draft.coordenada, _gps);
    });

    testWidgets('só dar zoom e confirmar não marca "ajustada manualmente" '
        '(L1)', (tester) async {
      final h = await _open(tester, draft: _draft());

      await tester.tap(find.byTooltip(ReparaMapView.rotuloAproximar));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(ReparaMapView.rotuloAfastar));
      await tester.pumpAndSettle();
      await tester.tap(_confirm);
      await tester.pumpAndSettle();

      expect(h.draft.origemLocalizacao, OrigemLocalizacao.gps);
      expect(h.draft.coordenada, _gps);
    });

    testWidgets('um deslocamento real ainda marca "ajustada manualmente" '
        '(L1)', (tester) async {
      final h = await _open(tester, draft: _draft());
      await _dragMap(tester, const Offset(-20, 0));
      expect(_shownDistance(tester), greaterThanOrEqualTo(5));

      await tester.tap(_confirm);
      await tester.pumpAndSettle();

      expect(h.draft.origemLocalizacao, OrigemLocalizacao.ajustada);
      expect(h.draft.coordenada, isNot(_gps));
    });

    testWidgets('confirmar sem mover não altera o rascunho', (tester) async {
      final h = await _open(tester, draft: _draft());

      await tester.tap(_confirm);
      await tester.pumpAndSettle();

      expect(find.byType(AdjustPinPage), findsNothing);
      expect(h.draft.origemLocalizacao, OrigemLocalizacao.gps);
      expect(h.draft.coordenada, _gps);
    });

    testWidgets('voltar descarta o arrasto e não altera nada', (tester) async {
      final h = await _open(tester, draft: _draft());
      await _dragMap(tester, const Offset(-60, 30));

      await tester.tap(find.byTooltip('Voltar'));
      await tester.pumpAndSettle();

      expect(find.byType(AdjustPinPage), findsNothing);
      expect(h.draft.coordenada, _gps);
      expect(h.draft.origemLocalizacao, OrigemLocalizacao.gps);
    });

    testWidgets('Detalhes mostra "ajustado manualmente" após confirmar', (
      tester,
    ) async {
      await _open(tester, draft: _draft(), start: AppRoutes.reportDetails);
      expect(find.textContaining('GPS do aparelho'), findsOneWidget);

      await tester.ensureVisible(
        find.byKey(DetailsLocationCard.ajustarPinoKey),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(DetailsLocationCard.ajustarPinoKey));
      await tester.pumpAndSettle();
      expect(find.byType(AdjustPinPage), findsOneWidget);

      await _dragMap(tester, const Offset(-40, 0));
      await tester.tap(_confirm);
      await tester.pumpAndSettle();

      expect(find.text('ajustado manualmente'), findsOneWidget);
    });
  });

  group('guarda', () {
    testWidgets('sem localização no rascunho troca a tela pela captura', (
      tester,
    ) async {
      final h = await _open(
        tester,
        draft: _draft(coordenada: false),
        start: AppRoutes.reportDetails,
      );
      // Detalhes também redireciona sem localização; empilha o ajuste direto.
      h.router.push<void>(AppRoutes.reportAdjustPin).ignore();
      await tester.pumpAndSettle();

      expect(find.byType(AdjustPinPage), findsNothing);
      expect(find.text('captura'), findsOneWidget);
    });
  });

  test('toString do rascunho não expõe a leitura do GPS', () {
    final texto = _draft(gps: _gps).toString();
    expect(texto, isNot(contains('-30.0346')));
    expect(texto, isNot(contains('-51.23')));
  });
}
