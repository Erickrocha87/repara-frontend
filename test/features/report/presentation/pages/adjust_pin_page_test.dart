// Testes da tela Ajustar pino (T12, AC-14, AC-24). O rascunho vem
// pré-carregado e a navegação usa um GoRouter de teste: `/` -> Detalhes real
// -> Ajustar pino real.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:repara/app/router/app_routes.dart';
import 'package:repara/app/theme/app_theme.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/data/mock/mock_scenario.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/map/domain/map_projection.dart';
import 'package:repara/features/report/application/report_draft_controller.dart';
import 'package:repara/features/report/application/report_draft_state.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/domain/ajuste_pino.dart';
import 'package:repara/features/report/domain/origem_localizacao.dart';
import 'package:repara/features/report/presentation/pages/adjust_pin_page.dart';
import 'package:repara/features/report/presentation/pages/details_page.dart';
import 'package:repara/features/report/presentation/widgets/details_location_card.dart';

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
    foto: _foto,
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

/// Pilha `/ -> captura -> detalhes -> ajustar pino` (como no app).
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

final _pin = find.byKey(AdjustPinPage.pinKey);

/// Deslocamento mostrado na tela, em metros.
int _shownShift(WidgetTester tester) {
  final text = tester
      .widgetList<Text>(find.textContaining('Deslocamento:'))
      .single
      .data!;
  return int.parse(
    RegExp(r'Deslocamento: (\d+) m').firstMatch(text)!.group(1)!,
  );
}

double _draftShift(_Harness h) => distanceMeters(_gps, h.draft.coordenada!);

void _expectMinTouchTarget(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48), reason: '$finder largura');
  expect(size.height, greaterThanOrEqualTo(48), reason: '$finder altura');
}

void main() {
  group('layout e acessibilidade (AC-14, AC-24)', () {
    testWidgets('mostra instrução, deslocamento 0 m e alvos de 48 dp', (
      tester,
    ) async {
      await _open(tester, draft: _draft());

      expect(find.text(AdjustPinPage.instruction), findsOneWidget);
      expect(_shownShift(tester), 0);
      _expectMinTouchTarget(tester, find.byTooltip('Voltar'));
      _expectMinTouchTarget(tester, _pin);
      for (final key in [
        AdjustPinPage.stepNorthKey,
        AdjustPinPage.stepSouthKey,
        AdjustPinPage.stepEastKey,
        AdjustPinPage.stepWestKey,
        AdjustPinPage.confirmKey,
        AdjustPinPage.cancelKey,
      ]) {
        _expectMinTouchTarget(tester, find.byKey(key));
      }
    });

    testWidgets('o pino tem rótulo e valor "deslocado N metros"', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _open(tester, draft: _draft());

      expect(
        tester.getSemantics(find.bySemanticsLabel('Pino da ocorrência')),
        isSemantics(label: 'Pino da ocorrência', value: 'deslocado 0 metros'),
      );

      await tester.tap(find.byKey(AdjustPinPage.stepEastKey));
      await tester.pump();
      expect(
        tester.getSemantics(find.bySemanticsLabel('Pino da ocorrência')),
        isSemantics(label: 'Pino da ocorrência', value: 'deslocado 10 metros'),
      );
      handle.dispose();
    });

    for (final scale in [1.0, 1.3]) {
      testWidgets('360x640 com texto x$scale não estoura o layout', (
        tester,
      ) async {
        await _open(
          tester,
          draft: _draft(),
          size: kSmallPhoneScreen,
          textScale: scale,
        );
        expect(tester.takeException(), isNull);
        expect(find.byKey(AdjustPinPage.confirmKey), findsOneWidget);
        expect(tester.getSize(_pin).height, greaterThanOrEqualTo(48));
        // O mapa ainda tem espaço útil.
        expect(
          tester.getSize(find.byType(CustomPaint).first).height,
          greaterThan(150),
        );
      });
    }
  });

  group('arrasto e limite de 100 m', () {
    testWidgets('arrastar para leste move o pino e o deslocamento', (
      tester,
    ) async {
      await _open(tester, draft: _draft());
      final before = tester.getCenter(_pin);

      await tester.drag(_pin, const Offset(40, 0));
      await tester.pump();

      final after = tester.getCenter(_pin);
      expect(after.dx, greaterThan(before.dx));
      expect(after.dy, closeTo(before.dy, 0.001));
      expect(_shownShift(tester), greaterThan(0));
    });

    testWidgets('arrastar para cima vai ao norte (latitude maior)', (
      tester,
    ) async {
      final h = await _open(tester, draft: _draft());

      await tester.drag(_pin, const Offset(0, -40));
      await tester.pump();
      await tester.tap(find.byKey(AdjustPinPage.confirmKey));
      await tester.pumpAndSettle();

      expect(h.draft.coordenada!.latitude, greaterThan(_gps.latitude));
    });

    testWidgets('arrastar além do limite fica em 100 m (clamp radial)', (
      tester,
    ) async {
      final h = await _open(tester, draft: _draft());

      await tester.drag(_pin, const Offset(300, 300));
      await tester.pump();

      expect(_shownShift(tester), 100);
      await tester.tap(find.byKey(AdjustPinPage.confirmKey));
      await tester.pumpAndSettle();
      expect(_draftShift(h), lessThanOrEqualTo(limiteAjustePinoMetros + 1e-6));
      expect(_draftShift(h), closeTo(limiteAjustePinoMetros, 0.5));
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
      final h = await _open(
        tester,
        draft: _draft(
          atual: ajustada,
          gps: _gps,
          origem: OrigemLocalizacao.ajustada,
        ),
      );
      expect(_shownShift(tester), 90);

      // Mais 50 m a leste (por passos) não passa de 100 m do GPS original.
      for (var i = 0; i < 5; i++) {
        await tester.tap(find.byKey(AdjustPinPage.stepEastKey));
        await tester.pump();
      }
      expect(_shownShift(tester), 100);

      await tester.tap(find.byKey(AdjustPinPage.confirmKey));
      await tester.pumpAndSettle();
      expect(_draftShift(h), lessThanOrEqualTo(limiteAjustePinoMetros + 1e-6));
      expect(h.draft.coordenadaGps, _gps);
    });
  });

  group('botões de passo', () {
    testWidgets('cada direção move 10 m e o deslocamento acompanha', (
      tester,
    ) async {
      final h = await _open(tester, draft: _draft());

      await tester.tap(find.byKey(AdjustPinPage.stepNorthKey));
      await tester.pump();
      expect(_shownShift(tester), 10);
      await tester.tap(find.byKey(AdjustPinPage.stepSouthKey));
      await tester.pump();
      expect(_shownShift(tester), 0);
      await tester.tap(find.byKey(AdjustPinPage.stepWestKey));
      await tester.pump();
      await tester.tap(find.byKey(AdjustPinPage.stepWestKey));
      await tester.pump();
      expect(_shownShift(tester), 20);

      await tester.tap(find.byKey(AdjustPinPage.confirmKey));
      await tester.pumpAndSettle();
      final o = offsetMeters(origin: _gps, target: h.draft.coordenada!);
      expect(o.east, closeTo(-20, 1e-6));
      expect(o.north, closeTo(0, 1e-6));
    });

    testWidgets('passos não passam de 100 m', (tester) async {
      await _open(tester, draft: _draft());
      for (var i = 0; i < 15; i++) {
        await tester.tap(find.byKey(AdjustPinPage.stepNorthKey));
        await tester.pump();
      }
      expect(_shownShift(tester), 100);
    });
  });

  group('confirmar e cancelar', () {
    testWidgets('confirmar grava no rascunho, mantém a precisão e volta', (
      tester,
    ) async {
      final h = await _open(tester, draft: _draft());
      await tester.tap(find.byKey(AdjustPinPage.stepEastKey));
      await tester.pump();

      await tester.tap(find.byKey(AdjustPinPage.confirmKey));
      await tester.pumpAndSettle();

      expect(find.byType(AdjustPinPage), findsNothing);
      expect(find.byType(DetailsPage), findsOneWidget);
      expect(h.draft.origemLocalizacao, OrigemLocalizacao.ajustada);
      expect(h.draft.precisaoMetros, 8.4);
      expect(h.draft.coordenada, isNot(_gps));
      expect(h.draft.coordenadaGps, _gps);
      expect(_draftShift(h), closeTo(10, 1e-6));
    });

    testWidgets('confirmar sem mover não altera o rascunho', (tester) async {
      final h = await _open(tester, draft: _draft());

      await tester.tap(find.byKey(AdjustPinPage.confirmKey));
      await tester.pumpAndSettle();

      expect(h.draft.origemLocalizacao, OrigemLocalizacao.gps);
      expect(h.draft.coordenada, _gps);
    });

    testWidgets('cancelar descarta o arrasto e não altera nada', (
      tester,
    ) async {
      final h = await _open(tester, draft: _draft());
      await tester.drag(_pin, const Offset(40, 40));
      await tester.pump();

      await tester.tap(find.byKey(AdjustPinPage.cancelKey));
      await tester.pumpAndSettle();

      expect(find.byType(AdjustPinPage), findsNothing);
      expect(h.draft.coordenada, _gps);
      expect(h.draft.origemLocalizacao, OrigemLocalizacao.gps);
    });

    testWidgets('voltar descarta o arrasto e não altera nada', (tester) async {
      final h = await _open(tester, draft: _draft());
      await tester.tap(find.byKey(AdjustPinPage.stepNorthKey));
      await tester.pump();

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

      await tester.tap(find.byKey(AdjustPinPage.stepNorthKey));
      await tester.pump();
      await tester.tap(find.byKey(AdjustPinPage.confirmKey));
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
