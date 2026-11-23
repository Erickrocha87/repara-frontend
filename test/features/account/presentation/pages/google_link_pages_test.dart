// Botão Google na Conta e na Entrar com o vínculo (T17): carregando,
// desabilitado, mensagens do app e sucesso.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:repara/app/router/app_router.dart';
import 'package:repara/core/config/app_config.dart';
import 'package:repara/core/config/app_config_providers.dart';
import 'package:repara/features/account/application/acesso_controller.dart';
import 'package:repara/features/account/application/conta_providers.dart';
import 'package:repara/features/account/domain/vinculo_google.dart';
import 'package:repara/features/account/presentation/pages/account_page.dart';
import 'package:repara/features/account/presentation/pages/entrar_page.dart';
import 'package:repara/features/account/presentation/widgets/google_button.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/tracking/application/espera_requisicao.dart';

import '../../../../helpers/fakes/fake_google_id_token_gateway.dart';
import '../../../../helpers/pump_app.dart';
import '../../../../helpers/test_screen.dart';
import '../../application/conta_controller_test.dart'
    show FakeContaRepository, kMaria;

const _config = AppConfig(
  mockMode: false,
  mockScenario: MockScenario.success,
  googleClientId: 'abc.apps.googleusercontent.com',
);

List<Override> _overrides(FakeContaRepository repo) => [
  appConfigProvider.overrideWithValue(_config),
  contaRepositoryProvider.overrideWithValue(repo),
  googleIdTokenGatewayProvider.overrideWithValue(FakeGoogleIdTokenGateway()),
];

OutlinedButton _botao(WidgetTester tester, Key key) =>
    tester.widget<OutlinedButton>(
      find.descendant(
        of: find.byKey(key),
        matching: find.byType(OutlinedButton),
      ),
    );

Future<void> _abrirConta(
  WidgetTester tester,
  FakeContaRepository repo, {
  List<Override> extras = const [],
}) async {
  useTestScreen(tester);
  await pumpApp(
    tester,
    overrides: [
      ..._overrides(repo),
      ...extras,
      appRouterProvider.overrideWith(
        (ref) => buildAppRouter(initialLocation: AppRoutes.conta),
      ),
    ],
  );
  await tester.pumpAndSettle();
}

void main() {
  group('Conta', () {
    testWidgets('toque: carregando e desabilitado; ao fim mostra a conta', (
      tester,
    ) async {
      final repo = FakeContaRepository()..travaVinculo = Completer<void>();
      await _abrirConta(tester, repo);
      expect(_botao(tester, AccountPage.googleKey).onPressed, isNotNull);

      await tester.tap(find.byKey(AccountPage.googleKey));
      await tester.pump();

      expect(find.text(GoogleButton.loadingLabel), findsOneWidget);
      expect(_botao(tester, AccountPage.googleKey).onPressed, isNull);
      expect(repo.vinculos, 1);

      repo.usuario = kMaria;
      repo.travaVinculo!.complete();
      await tester.pumpAndSettle();

      expect(find.text('Maria Silva'), findsOneWidget);
      expect(find.byKey(AccountPage.googleKey), findsNothing);
      await unmountApp(tester);
    });

    testWidgets('cancelar: nenhuma mensagem e o botão volta', (tester) async {
      final repo = FakeContaRepository()
        ..resultadoVinculo = const VinculoGoogleCancelado();
      await _abrirConta(tester, repo);

      await tester.tap(find.byKey(AccountPage.googleKey));
      await tester.pumpAndSettle();

      expect(find.byKey(AccountPage.googleAvisoKey), findsNothing);
      expect(find.text(GoogleButton.label), findsOneWidget);
      expect(_botao(tester, AccountPage.googleKey).onPressed, isNotNull);
      await unmountApp(tester);
    });

    for (final (nome, falha, comEspera) in [
      (
        'token inválido',
        const ReparaFailure.loginGoogleFalhou(
          message: 'Não foi possível entrar com o Google. Tente novamente.',
        ),
        true,
      ),
      (
        'conflito',
        const ReparaFailure.conflito(
          message: 'Esta conta não pôde ser vinculada.',
        ),
        false,
      ),
      (
        'indisponível',
        const ReparaFailure.loginGoogleIndisponivel(
          message: 'Entrar com o Google não está disponível no momento.',
        ),
        false,
      ),
    ]) {
      testWidgets('falha ($nome): mensagem do app e nova tentativa', (
        tester,
      ) async {
        var agora = DateTime.utc(2026, 11, 22, 12);
        final repo = FakeContaRepository()..falhaVinculo = falha;
        await _abrirConta(
          tester,
          repo,
          extras: [trackingClockProvider.overrideWithValue(() => agora)],
        );

        await tester.tap(find.byKey(AccountPage.googleKey));
        await tester.pumpAndSettle();

        expect(find.text(falha.message), findsOneWidget);
        expect(find.byKey(AccountPage.googleAvisoKey), findsOneWidget);
        if (comEspera) {
          // Recuo local: botão desabilitado até o fim da espera.
          expect(_botao(tester, AccountPage.googleKey).onPressed, isNull);
          expect(find.textContaining('Aguarde 30 s'), findsOneWidget);
          agora = agora.add(const Duration(seconds: 31));
          await tester.pump(const Duration(seconds: 1));
        }
        expect(_botao(tester, AccountPage.googleKey).onPressed, isNotNull);

        repo
          ..falhaVinculo = null
          ..usuario = kMaria;
        await tester.tap(find.byKey(AccountPage.googleKey));
        await tester.pumpAndSettle();

        expect(find.text(falha.message), findsNothing);
        expect(find.text('Maria Silva'), findsOneWidget);
        await unmountApp(tester);
      });
    }

    testWidgets('semântica: o botão carregando é anunciado', (tester) async {
      final repo = FakeContaRepository()..travaVinculo = Completer<void>();
      await _abrirConta(tester, repo);
      final handle = tester.ensureSemantics();

      await tester.tap(find.byKey(AccountPage.googleKey));
      await tester.pump();

      expect(find.bySemanticsLabel(GoogleButton.loadingLabel), findsOneWidget);
      handle.dispose();
      repo.travaVinculo!.complete();
      await tester.pumpAndSettle();
      await unmountApp(tester);
    });
  });

  group('Entrar', () {
    Future<void> abrir(WidgetTester tester, FakeContaRepository repo) async {
      useTestScreen(tester);
      await pumpApp(
        tester,
        acesso: AcessoSessao.naoIniciado,
        overrides: _overrides(repo),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('sucesso: passa pela entrada e vai ao mapa', (tester) async {
      final repo = FakeContaRepository()..usuario = kMaria;
      await abrir(tester, repo);
      expect(find.byKey(EntrarPage.googleKey), findsOneWidget);

      await tester.tap(find.byKey(EntrarPage.googleKey));
      await tester.pumpAndSettle();

      expect(repo.vinculos, 1);
      expect(find.byKey(EntrarPage.googleKey), findsNothing);
      await unmountApp(tester);
    });

    testWidgets('falha: mensagem do app e permanece na entrada', (
      tester,
    ) async {
      const falha = ReparaFailure.loginGoogleFalhou(
        message: 'Não foi possível entrar com o Google. Tente novamente.',
      );
      final repo = FakeContaRepository()..falhaVinculo = falha;
      await abrir(tester, repo);

      await tester.tap(find.byKey(EntrarPage.googleKey));
      await tester.pumpAndSettle();

      expect(find.byKey(EntrarPage.googleNoticeKey), findsOneWidget);
      expect(find.text(falha.message), findsOneWidget);
      expect(find.byKey(EntrarPage.googleKey), findsOneWidget);
      await unmountApp(tester);
    });

    testWidgets('cancelar: fica na entrada, sem aviso', (tester) async {
      final repo = FakeContaRepository()
        ..resultadoVinculo = const VinculoGoogleCancelado();
      await abrir(tester, repo);

      await tester.tap(find.byKey(EntrarPage.googleKey));
      await tester.pumpAndSettle();

      expect(find.byKey(EntrarPage.googleNoticeKey), findsNothing);
      expect(find.byKey(EntrarPage.googleKey), findsOneWidget);
      await unmountApp(tester);
    });

    testWidgets(
      'durante o vínculo: rótulo de carregando e botão desabilitado',
      (tester) async {
        final repo = FakeContaRepository()..travaVinculo = Completer<void>();
        await abrir(tester, repo);

        await tester.tap(find.byKey(EntrarPage.googleKey));
        await tester.pump();

        expect(find.text(GoogleButton.loadingLabel), findsOneWidget);
        expect(_botao(tester, EntrarPage.googleKey).onPressed, isNull);

        repo.travaVinculo!.complete();
        await tester.pumpAndSettle();
        await unmountApp(tester);
      },
    );
  });
}
