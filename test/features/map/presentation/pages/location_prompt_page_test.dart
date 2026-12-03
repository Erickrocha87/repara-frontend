// Testes da tela "Pedir localização" (m12) na entrada (T5: AC-3, AC-4, AC-5):
// os três caminhos da consulta sem diálogo, os botões, o voltar do sistema e a
// rota `/localizacao` (no máximo uma vez por execução, atrás da entrada).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/app/app.dart';
import 'package:repara/app/router/app_router.dart';
import 'package:repara/features/account/application/acesso_controller.dart';
import 'package:repara/features/account/presentation/pages/entrar_page.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/data/mock/mock_scenario.dart';
import 'package:repara/features/map/application/localizacao_perguntada_controller.dart';
import 'package:repara/features/map/application/map_origin_controller.dart';
import 'package:repara/features/map/application/map_origin_state.dart';
import 'package:repara/features/map/data/map_tile_source.dart';
import 'package:repara/features/map/presentation/pages/location_prompt_page.dart';
import 'package:repara/features/map/presentation/pages/map_page.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/data/location_service.dart';

import '../../../../helpers/acesso_overrides.dart';
import '../../../../helpers/fakes/fake_location_service.dart';
import '../../../../helpers/fakes/fake_tile_provider.dart';
import '../../../../helpers/pump_app.dart';
import '../../../../helpers/test_screen.dart';

/// Fake cuja consulta e/ou pedido de permissão falham ou ficam pendentes.
class _FakeControlavel extends FakeLocationService {
  bool falharConsulta = false;
  bool falharPedido = false;

  /// Quando dado, [pedirPermissao] só responde quando ele completar (diálogo
  /// do SO aberto).
  Completer<PermissaoLocalizacao>? dialogo;

  @override
  Future<PermissaoLocalizacao> permissao() async {
    if (falharConsulta) {
      consultasDePermissao++;
      throw StateError('falha simulada da consulta');
    }
    return super.permissao();
  }

  @override
  Future<PermissaoLocalizacao> pedirPermissao() async {
    if (falharPedido) {
      pedidosDePermissao++;
      throw StateError('falha simulada do pedido');
    }
    final pendente = dialogo;
    if (pendente != null) {
      pedidosDePermissao++;
      return pendente.future;
    }
    return super.pedirPermissao();
  }
}

Future<ProviderContainer> _abrir(
  WidgetTester tester,
  FakeLocationService location, {
  AcessoSessao acesso = AcessoSessao.naoIniciado,
  Size screen = kPhoneScreen,
  double textScale = 1.0,
}) async {
  useTestScreen(tester, size: screen, textScale: textScale);
  final container = ProviderContainer(
    overrides: [
      acessoOverride(acesso),
      reparaRepositoryProvider.overrideWithValue(
        MockReparaRepository(
          scenario: MockScenario.success,
          defaultDelay: Duration.zero,
        ),
      ),
      mapTileSourceProvider.overrideWithValue(fakeTileSource()),
      locationServiceProvider.overrideWithValue(location),
    ],
  );
  addTearDown(() async {
    container.dispose();
    await location.fechar();
  });
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const ReparaApp()),
  );
  await tester.pumpAndSettle();
  return container;
}

Future<void> _entrar(WidgetTester tester) async {
  // Com texto grande a tela Entrar rola.
  await tester.ensureVisible(find.byKey(EntrarPage.anonymousKey));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(EntrarPage.anonymousKey));
  await tester.pumpAndSettle();
}

MapOriginState _origem(ProviderContainer container) =>
    container.read(mapOriginControllerProvider);

void main() {
  group('AC-3: consulta sem diálogo depois de Entrar', () {
    testWidgets('concedida vai direto ao mapa, sem m12 nem diálogo', (
      tester,
    ) async {
      final location = FakeLocationService();
      final container = await _abrir(tester, location);
      await _entrar(tester);

      expect(find.byType(MapPage), findsOneWidget);
      expect(find.byType(LocationPromptPage), findsNothing);
      expect(location.consultasDePermissao, 1);
      expect(location.pedidosDePermissao, 0);
      // O mapa lê a localização sem pedir permissão.
      expect(location.pedidosDePermissaoRecebidos, everyElement(isFalse));
      expect(location.pedidosDePermissaoRecebidos, isNotEmpty);
      expect(container.read(localizacaoPerguntadaProvider), isTrue);
      await unmountApp(tester);
    });

    testWidgets('ainda pedível mostra a m12 em tela cheia, sem abas', (
      tester,
    ) async {
      final location = FakeLocationService()
        ..permissaoAtual = PermissaoLocalizacao.negada;
      await _abrir(tester, location);
      await _entrar(tester);

      expect(find.byType(LocationPromptPage), findsOneWidget);
      expect(find.byType(MapPage), findsNothing);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.text(LocationPromptPage.titulo), findsOneWidget);
      expect(find.text(LocationPromptPage.texto), findsOneWidget);
      expect(find.text(LocationPromptPage.ajuda), findsOneWidget);
      expect(find.text(LocationPromptPage.permitirLabel), findsOneWidget);
      expect(find.text(LocationPromptPage.agoraNaoLabel), findsOneWidget);
      expect(location.pedidosDePermissao, 0);
      expect(location.pedidosDePermissaoRecebidos, isEmpty);
      await unmountApp(tester);
    });

    testWidgets('negada permanentemente vai ao mapa em "Sem localização"', (
      tester,
    ) async {
      final location = FakeLocationService()
        ..permissaoAtual = PermissaoLocalizacao.negadaPermanente;
      final container = await _abrir(tester, location);
      await _entrar(tester);

      expect(find.byType(MapPage), findsOneWidget);
      expect(find.byType(LocationPromptPage), findsNothing);
      expect(location.pedidosDePermissao, 0);
      expect(
        _origem(container),
        const MapSemLocalizacao(
          motivo: MapMotivoSemLocalizacao.permissaoNegadaPermanente,
        ),
      );
      await unmountApp(tester);
    });

    testWidgets('falha na consulta é reportada e mostra a m12 sem quebrar', (
      tester,
    ) async {
      final location = _FakeControlavel()..falharConsulta = true;
      await _abrir(tester, location);
      await _entrar(tester);

      expect(tester.takeException(), isA<StateError>());
      expect(find.byType(LocationPromptPage), findsOneWidget);
      final permitir = tester.widget<FilledButton>(
        find.descendant(
          of: find.byKey(LocationPromptPage.permitirKey),
          matching: find.byType(FilledButton),
        ),
      );
      expect(permitir.onPressed, isNotNull);
      expect(location.pedidosDePermissao, 0);
      await unmountApp(tester);
    });

    testWidgets('botões ficam desabilitados até a consulta responder', (
      tester,
    ) async {
      final location = FakeLocationService()
        ..permissaoAtual = PermissaoLocalizacao.negada;
      final container = await _abrir(tester, location);
      await _entrar(tester);
      expect(container.read(localizacaoPerguntadaProvider), isFalse);

      // Abrir a rota de novo cria a página do zero (consulta pendente no 1º
      // frame).
      container.read(appRouterProvider).go(AppRoutes.protocolos);
      await tester.pumpAndSettle();
      container.read(appRouterProvider).go(AppRoutes.localizacao);
      await tester.pump();

      final permitir = tester.widget<FilledButton>(
        find.descendant(
          of: find.byKey(LocationPromptPage.permitirKey),
          matching: find.byType(FilledButton),
        ),
      );
      expect(permitir.onPressed, isNull);
      expect(
        tester
            .widget<TextButton>(find.byKey(LocationPromptPage.agoraNaoKey))
            .onPressed,
        isNull,
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextButton>(find.byKey(LocationPromptPage.agoraNaoKey))
            .onPressed,
        isNotNull,
      );
      await unmountApp(tester);
    });
  });

  group('AC-4: Permitir localização', () {
    testWidgets('concedida abre o mapa obtendo a localização', (tester) async {
      final location = FakeLocationService()
        ..permissaoAtual = PermissaoLocalizacao.negada
        ..permissaoAposPedido = PermissaoLocalizacao.concedida;
      final container = await _abrir(tester, location);
      await _entrar(tester);

      await tester.tap(find.byKey(LocationPromptPage.permitirKey));
      await tester.pumpAndSettle();

      expect(location.pedidosDePermissao, 1);
      expect(find.byType(MapPage), findsOneWidget);
      expect(find.byType(LocationPromptPage), findsNothing);
      expect(_origem(container), isA<MapAguardandoLocalizacao>());
      // A leitura do mapa não abre outro diálogo.
      expect(location.pedidosDePermissaoRecebidos, everyElement(isFalse));
      expect(location.ouvintesAtivos, 1);
      expect(container.read(localizacaoPerguntadaProvider), isTrue);
      await unmountApp(tester);
    });

    for (final caso in [
      (
        resultado: PermissaoLocalizacao.negada,
        motivo: MapMotivoSemLocalizacao.permissaoNegada,
      ),
      (
        resultado: PermissaoLocalizacao.negadaPermanente,
        motivo: MapMotivoSemLocalizacao.permissaoNegadaPermanente,
      ),
    ]) {
      testWidgets('${caso.resultado.name} vai ao mapa em "Sem localização"', (
        tester,
      ) async {
        final location = FakeLocationService()
          ..permissaoAtual = PermissaoLocalizacao.negada
          ..permissaoAposPedido = caso.resultado;
        final container = await _abrir(tester, location);
        await _entrar(tester);

        await tester.tap(find.byKey(LocationPromptPage.permitirKey));
        await tester.pumpAndSettle();

        expect(location.pedidosDePermissao, 1);
        expect(find.byType(MapPage), findsOneWidget);
        expect(_origem(container), MapSemLocalizacao(motivo: caso.motivo));
        await unmountApp(tester);
      });
    }

    testWidgets('serviço desligado: o mapa mostra o motivo após conceder', (
      tester,
    ) async {
      final location = FakeLocationService()
        ..permissaoAtual = PermissaoLocalizacao.negada
        ..permissaoAposPedido = PermissaoLocalizacao.concedida;
      final container = await _abrir(tester, location);
      await _entrar(tester);
      await tester.tap(find.byKey(LocationPromptPage.permitirKey));
      await tester.pumpAndSettle();

      location.emitir(const LocationServicoDesligado());
      await tester.pumpAndSettle();

      expect(
        _origem(container),
        const MapSemLocalizacao(
          motivo: MapMotivoSemLocalizacao.servicoDesligado,
        ),
      );
      await unmountApp(tester);
    });

    testWidgets('falha no pedido é reportada e vai ao mapa indisponível', (
      tester,
    ) async {
      final location = _FakeControlavel()
        ..permissaoAtual = PermissaoLocalizacao.negada
        ..falharPedido = true;
      final container = await _abrir(tester, location);
      await _entrar(tester);

      await tester.tap(find.byKey(LocationPromptPage.permitirKey));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isA<StateError>());
      expect(find.byType(MapPage), findsOneWidget);
      expect(
        _origem(container),
        const MapSemLocalizacao(motivo: MapMotivoSemLocalizacao.indisponivel),
      );
      await unmountApp(tester);
    });

    testWidgets('com o diálogo aberto mostra carregando e ignora toque duplo', (
      tester,
    ) async {
      final dialogo = Completer<PermissaoLocalizacao>();
      final location = _FakeControlavel()
        ..permissaoAtual = PermissaoLocalizacao.negada
        ..dialogo = dialogo;
      await _abrir(tester, location);
      await _entrar(tester);

      await tester.tap(find.byKey(LocationPromptPage.permitirKey));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(
        find.byKey(LocationPromptPage.permitirKey),
        warnIfMissed: false,
      );
      await tester.tap(
        find.byKey(LocationPromptPage.agoraNaoKey),
        warnIfMissed: false,
      );
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(location.pedidosDePermissao, 1);
      expect(find.byType(LocationPromptPage), findsOneWidget);

      dialogo.complete(PermissaoLocalizacao.concedida);
      await tester.pumpAndSettle();
      expect(find.byType(MapPage), findsOneWidget);
      expect(location.pedidosDePermissao, 1);
      await unmountApp(tester);
    });
  });

  group('AC-5: Agora não', () {
    testWidgets('vai ao mapa em "Sem localização" sem ler a localização', (
      tester,
    ) async {
      final location = FakeLocationService()
        ..permissaoAtual = PermissaoLocalizacao.negada;
      final container = await _abrir(tester, location);
      await _entrar(tester);

      await tester.tap(find.byKey(LocationPromptPage.agoraNaoKey));
      await tester.pumpAndSettle();

      expect(find.byType(MapPage), findsOneWidget);
      expect(
        _origem(container),
        const MapSemLocalizacao(motivo: MapMotivoSemLocalizacao.usuarioRecusou),
      );
      expect(location.pedidosDePermissao, 0);
      expect(location.pedidosDePermissaoRecebidos, isEmpty);
      expect(location.ouvintesAtivos, 0);
      await unmountApp(tester);
    });

    testWidgets('voltar do sistema equivale a "Agora não"', (tester) async {
      final location = FakeLocationService()
        ..permissaoAtual = PermissaoLocalizacao.negada;
      final container = await _abrir(tester, location);
      await _entrar(tester);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byType(MapPage), findsOneWidget);
      expect(
        _origem(container),
        const MapSemLocalizacao(motivo: MapMotivoSemLocalizacao.usuarioRecusou),
      );
      expect(location.pedidosDePermissaoRecebidos, isEmpty);
      await unmountApp(tester);
    });
  });

  group('rota /localizacao', () {
    testWidgets('depois de resolvida, não aparece de novo nesta execução', (
      tester,
    ) async {
      final location = FakeLocationService()
        ..permissaoAtual = PermissaoLocalizacao.negada;
      final container = await _abrir(tester, location);
      await _entrar(tester);
      await tester.tap(find.byKey(LocationPromptPage.agoraNaoKey));
      await tester.pumpAndSettle();

      container.read(appRouterProvider).go(AppRoutes.localizacao);
      await tester.pumpAndSettle();

      expect(find.byType(LocationPromptPage), findsNothing);
      expect(find.byType(MapPage), findsOneWidget);
      await unmountApp(tester);
    });

    testWidgets('sem acesso liberado redireciona à entrada', (tester) async {
      final location = FakeLocationService()
        ..permissaoAtual = PermissaoLocalizacao.negada;
      final container = await _abrir(tester, location);

      container.read(appRouterProvider).go(AppRoutes.localizacao);
      await tester.pumpAndSettle();

      expect(find.byType(EntrarPage), findsOneWidget);
      expect(find.byType(LocationPromptPage), findsNothing);
      expect(location.consultasDePermissao, 0);
      await unmountApp(tester);
    });
  });

  for (final scale in [1.3, 2.0]) {
    testWidgets(
      '360x640 com texto ${scale}x: sem overflow, botões alcançáveis',
      (tester) async {
        final location = FakeLocationService()
          ..permissaoAtual = PermissaoLocalizacao.negada;
        final container = await _abrir(
          tester,
          location,
          screen: kSmallPhoneScreen,
          textScale: scale,
        );
        await _entrar(tester);

        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.byKey(LocationPromptPage.agoraNaoKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(LocationPromptPage.agoraNaoKey));
        await tester.pumpAndSettle();
        expect(
          _origem(container),
          const MapSemLocalizacao(
            motivo: MapMotivoSemLocalizacao.usuarioRecusou,
          ),
        );
        expect(tester.takeException(), isNull);
        await unmountApp(tester);
      },
    );
  }
}
