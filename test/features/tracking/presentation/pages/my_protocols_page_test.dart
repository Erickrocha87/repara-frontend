// Testes da aba Meus protocolos (T17, AC-20, AC-24): lista só em memória, estado
// vazio, abrir o acompanhamento e a bottom nav.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/app/router/app_router.dart';
import 'package:repara/app/theme/app_theme.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/map/presentation/pages/map_page.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/application/report_submission_state.dart';
import 'package:repara/features/report/presentation/pages/capture_page.dart';
import 'package:repara/features/tracking/application/meus_protocolos_controller.dart';
import 'package:repara/features/tracking/application/tracking_providers.dart';
import 'package:repara/features/tracking/presentation/pages/my_protocols_page.dart';
import 'package:repara/features/tracking/presentation/pages/protocol_detail_page.dart';

import '../../../../helpers/map_overrides.dart';
import '../../../../helpers/test_screen.dart';

const _novo = 'REP-DEMO-000002';
const _antigo = 'REP-DEMO-000001';

class _Seeded extends MeusProtocolosController {
  _Seeded(this._seed);

  final List<String> _seed;

  @override
  List<String> build() => _seed;
}

Future<ProviderContainer> _open(
  WidgetTester tester, {
  List<String> codigos = const [],
  Size size = kPhoneScreen,
  double textScale = 1.0,
}) async {
  useTestScreen(tester, size: size, textScale: textScale);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        // Sem rede nem plugin de localização (AC-20): tiles e GPS falsos.
        ...overridesDoMapa(),
        reparaRepositoryProvider.overrideWithValue(
          MockReparaRepository(defaultDelay: Duration.zero),
        ),
        meusProtocolosProvider.overrideWith(() => _Seeded(codigos)),
      ],
      child: MaterialApp.router(
        theme: AppTheme.light,
        routerConfig: buildAppRouter(initialLocation: AppRoutes.protocolos),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
}

void _expectMinTouchTarget(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48), reason: '$finder largura');
  expect(size.height, greaterThanOrEqualTo(48), reason: '$finder altura');
}

void main() {
  group('vazio', () {
    testWidgets('explica que o código é a única forma de acompanhar e que só '
        'vale nesta sessão', (tester) async {
      await _open(tester);

      expect(find.byType(MyProtocolsPage), findsOneWidget);
      expect(find.text('Nenhum protocolo ainda'), findsOneWidget);
      expect(find.textContaining('única forma de acompanhar'), findsOneWidget);
      expect(find.textContaining('só nesta sessão'), findsOneWidget);
      expect(find.byKey(MyProtocolsPage.registerKey), findsOneWidget);
      expect(find.byKey(MyProtocolsPage.noticeKey), findsNothing);
      // É uma aba: a bottom nav está presente.
      expect(find.byType(NavigationBar), findsOneWidget);
    });

    testWidgets('"Registrar ocorrência" abre a captura em tela cheia', (
      tester,
    ) async {
      await _open(tester);

      await tester.tap(find.byKey(MyProtocolsPage.registerKey));
      await tester.pumpAndSettle();

      expect(find.byType(CapturePage), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
    });

    testWidgets('"Registrar ocorrência" reinicia o rascunho e o envio velhos', (
      tester,
    ) async {
      final container = await _open(tester);
      // Sobras de um registro anterior: rascunho com texto e um envio que
      // falhou (rascunho incompleto), ou seja, estado diferente de ocioso.
      container
          .read(reportDraftControllerProvider.notifier)
          .definirDescricao('sobra de um registro anterior');
      await container
          .read(reportSubmissionControllerProvider.notifier)
          .carregarSemelhantes();
      expect(
        container.read(reportDraftControllerProvider).descricao,
        'sobra de um registro anterior',
      );
      expect(
        container.read(reportSubmissionControllerProvider),
        isA<FalhaEnvio>(),
      );

      await tester.tap(find.byKey(MyProtocolsPage.registerKey));
      await tester.pumpAndSettle();

      expect(find.byType(CapturePage), findsOneWidget);
      final draft = container.read(reportDraftControllerProvider);
      expect(draft.descricao, isEmpty);
      expect(draft.foto, isNull);
      expect(draft.categoria, isNull);
      expect(
        container.read(reportSubmissionControllerProvider),
        isA<EnvioOcioso>(),
      );
    });

    testWidgets('sem overflow em 360x640 com texto 1.3x', (tester) async {
      await _open(tester, size: kSmallPhoneScreen, textScale: 1.3);

      expect(tester.takeException(), isNull);
      expect(find.text('Nenhum protocolo ainda'), findsOneWidget);
    });
  });

  group('lista', () {
    testWidgets('mostra os códigos, o mais recente primeiro, e o aviso de '
        'sessão', (tester) async {
      await _open(tester, codigos: [_novo, _antigo]);

      expect(find.text('Nenhum protocolo ainda'), findsNothing);
      expect(find.byKey(MyProtocolsPage.noticeKey), findsOneWidget);
      expect(
        find.textContaining('some quando você fecha o app'),
        findsOneWidget,
      );
      expect(find.text(_novo), findsOneWidget);
      expect(find.text(_antigo), findsOneWidget);
      expect(
        tester.getTopLeft(find.text(_novo)).dy,
        lessThan(tester.getTopLeft(find.text(_antigo)).dy),
      );
      expect(find.byType(NavigationBar), findsOneWidget);
    });

    testWidgets('um código novo na sessão aparece no topo da lista', (
      tester,
    ) async {
      final container = await _open(tester, codigos: [_antigo]);

      container.read(meusProtocolosProvider.notifier).adicionar(_novo);
      await tester.pump();

      expect(
        tester.getTopLeft(find.text(_novo)).dy,
        lessThan(tester.getTopLeft(find.text(_antigo)).dy),
      );
    });

    testWidgets('tocar num código abre o acompanhamento em tela cheia', (
      tester,
    ) async {
      await _open(tester, codigos: [_novo, _antigo]);

      await tester.tap(find.byKey(MyProtocolsPage.itemKey(_antigo)));
      await tester.pumpAndSettle();

      expect(find.byType(ProtocolDetailPage), findsOneWidget);
      expect(
        tester
            .widget<ProtocolDetailPage>(find.byType(ProtocolDetailPage))
            .codigo,
        _antigo,
      );
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.byType(MapPage), findsNothing);
    });

    testWidgets('cada item é um botão de pelo menos 48 dp, lido '
        'caractere a caractere', (tester) async {
      final semantics = tester.ensureSemantics();
      await _open(tester, codigos: [_novo]);

      final item = find.byKey(MyProtocolsPage.itemKey(_novo));
      _expectMinTouchTarget(tester, item);
      final data = tester.getSemantics(item).getSemanticsData();
      expect(data.label, contains('R E P traço D E M O'));
      expect(data.flagsCollection.isButton, isTrue);
      semantics.dispose();
    });

    testWidgets('sem overflow em 360x640 com texto 1.3x e vários códigos', (
      tester,
    ) async {
      await _open(
        tester,
        codigos: [for (var i = 9; i >= 1; i--) 'REP-DEMO-00000$i'],
        size: kSmallPhoneScreen,
        textScale: 1.3,
      );

      expect(tester.takeException(), isNull);
      expect(find.byKey(MyProtocolsPage.noticeKey), findsOneWidget);
    });
  });
}
