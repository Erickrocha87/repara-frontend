// Testes da aba Conta (T18, AC-23): estado anônimo, controles não funcionais
// desabilitados e nenhum fluxo de credencial simulado.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/app/router/app_router.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/features/account/application/acesso_controller.dart';
import 'package:repara/features/account/presentation/pages/account_page.dart';
import 'package:repara/features/account/presentation/pages/entrar_page.dart';

import '../../../../helpers/pump_app.dart';
import '../../../../helpers/test_screen.dart';

Future<void> _abrirConta(
  WidgetTester tester, {
  AcessoSessao acesso = AcessoSessao.anonimo,
  Size screen = kPhoneScreen,
  double textScale = 1.0,
}) async {
  useTestScreen(tester, size: screen, textScale: textScale);
  await pumpApp(
    tester,
    acesso: acesso,
    overrides: [
      appRouterProvider.overrideWith(
        (ref) => buildAppRouter(initialLocation: AppRoutes.conta),
      ),
    ],
  );
  await tester.pumpAndSettle();
}

void main() {
  test('rótulo de "levar registros" concorda com a contagem', () {
    expect(AccountPage.carryLabel(0), 'Levar os registros deste aparelho');
    expect(AccountPage.carryLabel(1), 'Levar o registro deste aparelho');
    expect(AccountPage.carryLabel(4), 'Levar os 4 registros deste aparelho');
  });

  testWidgets('estado anônimo mostra o conteúdo do design', (tester) async {
    await _abrirConta(tester);

    expect(find.byType(AccountPage), findsOneWidget);
    expect(find.text(AccountPage.title), findsWidgets);
    expect(find.text(AccountPage.anonymousTitle), findsOneWidget);
    expect(find.text(AccountPage.anonymousHelp), findsOneWidget);
    expect(find.text(AccountPage.benefits), findsOneWidget);
    expect(find.text(AccountPage.googleLabel), findsOneWidget);
    expect(find.text(AccountPage.unavailable), findsOneWidget);
    expect(find.text(AccountPage.carryHelp), findsOneWidget);
    expect(find.text(AccountPage.carryLabel(0)), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    await unmountApp(tester);
  });

  testWidgets('Google e "levar registros" ficam desabilitados', (tester) async {
    await _abrirConta(tester);

    final google = tester.widget<OutlinedButton>(
      find.descendant(
        of: find.byKey(AccountPage.googleKey),
        matching: find.byType(OutlinedButton),
      ),
    );
    expect(google.onPressed, isNull);
    final levar = tester.widget<CheckboxListTile>(
      find.byKey(AccountPage.carryKey),
    );
    expect(levar.onChanged, isNull);
    expect(levar.value, isFalse);

    // Tocar não faz nada: segue na Conta, sem erro.
    await tester.tap(find.byKey(AccountPage.googleKey), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byType(AccountPage), findsOneWidget);
    expect(tester.takeException(), isNull);
    await unmountApp(tester);
  });

  testWidgets('sem sessão iniciada oferece voltar à entrada', (tester) async {
    await _abrirConta(tester, acesso: AcessoSessao.naoIniciado);

    expect(find.text(AccountPage.anonymousTitle), findsNothing);
    expect(find.text(AccountPage.notStartedTitle), findsOneWidget);

    await tester.tap(find.byKey(AccountPage.backToEntryKey));
    await tester.pumpAndSettle();
    expect(find.byType(EntrarPage), findsOneWidget);
    await unmountApp(tester);
  });

  for (final scale in [1.3, 2.0]) {
    testWidgets('360x640 com texto ${scale}x: sem overflow', (tester) async {
      await _abrirConta(tester, screen: kSmallPhoneScreen, textScale: scale);

      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byKey(AccountPage.carryKey));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final nav = tester.getSize(find.byType(NavigationBar));
      expect(nav.height, greaterThanOrEqualTo(ReparaSizes.minTouchTarget));
      await unmountApp(tester);
    });
  }
}
