// Testes da tela Entrar (T18, AC-23): é a primeira tela, "Continuar sem conta"
// libera o app sem autenticação, o Google só avisa e o voltar do sistema no mapa
// não retorna à entrada.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/app/app.dart';
import 'package:repara/app/router/app_router.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/features/account/application/account_providers.dart';
import 'package:repara/features/account/application/acesso_controller.dart';
import 'package:repara/features/account/presentation/pages/entrar_page.dart';
import 'package:repara/features/map/presentation/pages/map_page.dart';

import '../../../../helpers/pump_app.dart';
import '../../../../helpers/test_screen.dart';

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(ReparaApp)));

Future<void> _abrirEntrada(
  WidgetTester tester, {
  Size screen = kPhoneScreen,
  double textScale = 1.0,
}) async {
  useTestScreen(tester, size: screen, textScale: textScale);
  await pumpApp(tester, acesso: AcessoSessao.naoIniciado);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('na abertura a tela Entrar vem antes do mapa', (tester) async {
    await _abrirEntrada(tester);

    expect(find.byType(EntrarPage), findsOneWidget);
    expect(find.byType(MapPage), findsNothing);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text(EntrarPage.headline), findsOneWidget);
    expect(find.text(EntrarPage.subtitle), findsOneWidget);
    expect(find.text(EntrarPage.googleLabel), findsOneWidget);
    expect(find.text(EntrarPage.anonymousLabel), findsOneWidget);
    expect(find.text(EntrarPage.help), findsOneWidget);
    expect(
      _container(tester).read(acessoControllerProvider),
      AcessoSessao.naoIniciado,
    );
    await unmountApp(tester);
  });

  testWidgets('Continuar sem conta libera o acesso anônimo e vai ao mapa', (
    tester,
  ) async {
    await _abrirEntrada(tester);

    await tester.tap(find.byKey(EntrarPage.anonymousKey));
    await tester.pumpAndSettle();

    expect(find.byType(MapPage), findsOneWidget);
    expect(find.byType(EntrarPage), findsNothing);
    expect(
      _container(tester).read(acessoControllerProvider),
      AcessoSessao.anonimo,
    );
    await unmountApp(tester);
  });

  testWidgets('o voltar do sistema no mapa não retorna à entrada', (
    tester,
  ) async {
    await _abrirEntrada(tester);
    await tester.tap(find.byKey(EntrarPage.anonymousKey));
    await tester.pumpAndSettle();
    expect(find.byType(MapPage), findsOneWidget);

    final router = _container(tester).read(appRouterProvider);
    expect(router.canPop(), isFalse);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.byType(EntrarPage), findsNothing);
    await unmountApp(tester);
  });

  testWidgets('com o acesso liberado, abrir /entrar redireciona ao mapa', (
    tester,
  ) async {
    await _abrirEntrada(tester);
    await tester.tap(find.byKey(EntrarPage.anonymousKey));
    await tester.pumpAndSettle();

    _container(tester).read(appRouterProvider).go(AppRoutes.entrar);
    await tester.pumpAndSettle();

    expect(find.byType(MapPage), findsOneWidget);
    expect(find.byType(EntrarPage), findsNothing);
    await unmountApp(tester);
  });

  testWidgets('sem acesso liberado, qualquer rota cai na entrada (sem loop)', (
    tester,
  ) async {
    await _abrirEntrada(tester);

    final router = _container(tester).read(appRouterProvider);
    router.go(AppRoutes.protocolos);
    await tester.pumpAndSettle();
    expect(find.byType(EntrarPage), findsOneWidget);

    router.go(AppRoutes.entrar);
    await tester.pumpAndSettle();
    expect(find.byType(EntrarPage), findsOneWidget);
    await unmountApp(tester);
  });

  testWidgets('Google mostra o aviso e não muda o acesso nem sai da tela', (
    tester,
  ) async {
    await _abrirEntrada(tester);
    expect(find.text(EntrarPage.googleUnavailable), findsNothing);

    await tester.tap(find.byKey(EntrarPage.googleKey));
    await tester.pumpAndSettle();

    expect(find.text(EntrarPage.googleUnavailable), findsOneWidget);
    expect(find.byType(EntrarPage), findsOneWidget);
    expect(find.byType(MapPage), findsNothing);
    expect(
      _container(tester).read(acessoControllerProvider),
      AcessoSessao.naoIniciado,
    );
    await unmountApp(tester);
  });

  testWidgets('os dois botões têm alvo de toque de pelo menos 48 dp', (
    tester,
  ) async {
    await _abrirEntrada(tester);

    for (final key in [EntrarPage.googleKey, EntrarPage.anonymousKey]) {
      final size = tester.getSize(find.byKey(key));
      expect(size.height, greaterThanOrEqualTo(ReparaSizes.minTouchTarget));
      expect(size.width, greaterThanOrEqualTo(ReparaSizes.minTouchTarget));
    }
    await unmountApp(tester);
  });

  testWidgets('o título é um cabeçalho para leitores de tela', (tester) async {
    await _abrirEntrada(tester);
    final handle = tester.ensureSemantics();

    expect(
      tester.getSemantics(find.text(EntrarPage.headline)),
      matchesSemantics(
        isHeader: true,
        label: EntrarPage.headline,
        textDirection: TextDirection.ltr,
      ),
    );
    handle.dispose();
    await unmountApp(tester);
  });

  for (final scale in [1.3, 2.0]) {
    testWidgets('360x640 com texto ${scale}x: sem overflow e botões visíveis', (
      tester,
    ) async {
      await _abrirEntrada(tester, screen: kSmallPhoneScreen, textScale: scale);

      expect(tester.takeException(), isNull);
      // Com o texto grande a tela rola: os botões existem e são alcançáveis.
      await tester.ensureVisible(find.byKey(EntrarPage.anonymousKey));
      await tester.pumpAndSettle();
      expect(find.byKey(EntrarPage.anonymousKey), findsOneWidget);
      await tester.tap(find.byKey(EntrarPage.googleKey));
      await tester.pumpAndSettle();
      expect(find.text(EntrarPage.googleUnavailable), findsOneWidget);
      expect(tester.takeException(), isNull);
      await unmountApp(tester);
    });
  }
}
