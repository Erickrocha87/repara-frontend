// Aba Conta no modo real (T16, AC-29): conta vinculada via GET /me, logout,
// estados de carga e erro e gating do botão Google.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:repara/app/router/app_router.dart';
import 'package:repara/core/config/app_config.dart';
import 'package:repara/core/config/app_config_providers.dart';
import 'package:repara/core/session/session_manager.dart';
import 'package:repara/features/account/application/conta_providers.dart';
import 'package:repara/features/account/presentation/pages/account_page.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/status_ocorrencia.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/tracking/application/espera_requisicao.dart';
import 'package:repara/features/tracking/application/meus_registros_controller.dart';
import 'package:repara/features/tracking/application/tracking_providers.dart';
import 'package:repara/features/tracking/domain/ocorrencia_resumo.dart';

import '../../../../helpers/fakes/fake_google_id_token_gateway.dart';
import '../../../../helpers/pump_app.dart';
import '../../../../helpers/test_screen.dart';
import '../../application/conta_controller_test.dart'
    show FakeContaRepository, kMaria;

const _google = 'abc.apps.googleusercontent.com';

Future<void> _abrir(
  WidgetTester tester,
  FakeContaRepository? repo, {
  String? clientId,
  bool acaoGoogle = false,
  bool mock = false,
  Size screen = kPhoneScreen,
  double textScale = 1.0,
  void Function()? aoVincular,
  List<Override> extras = const <Override>[],
}) async {
  useTestScreen(tester, size: screen, textScale: textScale);
  await pumpApp(
    tester,
    overrides: <Override>[
      appConfigProvider.overrideWithValue(
        AppConfig(
          mockMode: mock,
          mockScenario: MockScenario.success,
          googleClientId: clientId,
        ),
      ),
      contaRepositoryProvider.overrideWithValue(repo),
      if (acaoGoogle)
        vincularGoogleProvider.overrideWithValue(
          () async => aoVincular?.call(),
        ),
      appRouterProvider.overrideWith(
        (ref) => buildAppRouter(initialLocation: AppRoutes.conta),
      ),
      ...extras,
    ],
  );
  await tester.pumpAndSettle();
}

class _ListaFixa extends MeusRegistrosController {
  _ListaFixa({this.pagina, this.falha});

  final PaginaOcorrencias? pagina;
  final ReparaFailure? falha;

  @override
  Future<MeusRegistros> build() async {
    final erro = falha;
    if (erro != null) throw erro;
    final p = pagina!;
    return MeusRegistros(itens: p.itens, proximoCursor: p.proximoCursor);
  }
}

OcorrenciaResumo _resumo(String codigo) => OcorrenciaResumo(
  codigo: codigo,
  statusOcorrencia: StatusOcorrencia.recebida,
  categoria: const Categoria(id: 1, codigo: 'BURACO', nome: 'Buraco'),
  criadoEm: DateTime.utc(2026, 11),
  atualizadoEm: DateTime.utc(2026, 11),
);

/// "Meus registros" com a primeira página [pagina] (ou a [falha]).
List<Override> _registros({PaginaOcorrencias? pagina, ReparaFailure? falha}) =>
    [
      meusRegistrosProvider.overrideWith(
        () => _ListaFixa(pagina: pagina, falha: falha),
      ),
    ];

OutlinedButton _googleButton(WidgetTester tester) =>
    tester.widget<OutlinedButton>(
      find.descendant(
        of: find.byKey(AccountPage.googleKey),
        matching: find.byType(OutlinedButton),
      ),
    );

void main() {
  group('anônima no modo real', () {
    testWidgets('sem client id: Google desabilitado e sem texto de demo', (
      tester,
    ) async {
      final repo = FakeContaRepository();
      await _abrir(tester, repo);

      expect(find.text(AccountPage.anonymousTitle), findsOneWidget);
      expect(find.text(AccountPage.anonymousHelpReal), findsOneWidget);
      expect(find.text(AccountPage.unavailableReal), findsOneWidget);
      expect(find.text(AccountPage.carryHelpReal), findsOneWidget);
      expect(find.textContaining('demonstração'), findsNothing);
      expect(_googleButton(tester).onPressed, isNull);
      expect(find.byKey(AccountPage.saidaKey), findsNothing);
      await unmountApp(tester);
    });

    testWidgets('com client id mas sem fluxo de vínculo: segue desabilitado', (
      tester,
    ) async {
      await _abrir(
        tester,
        FakeContaRepository(),
        clientId: _google,
        extras: [googleIdTokenGatewayProvider.overrideWithValue(null)],
      );

      expect(_googleButton(tester).onPressed, isNull);
      expect(find.text(AccountPage.unavailableReal), findsOneWidget);
      await unmountApp(tester);
    });

    testWidgets('client id e fluxo disponíveis: habilita e aciona o vínculo', (
      tester,
    ) async {
      var vinculos = 0;
      await _abrir(
        tester,
        FakeContaRepository(),
        clientId: _google,
        acaoGoogle: true,
        aoVincular: () => vinculos++,
      );

      expect(_googleButton(tester).onPressed, isNotNull);
      expect(find.text(AccountPage.unavailableReal), findsNothing);
      expect(find.text(AccountPage.benefitsRealComGoogle), findsOneWidget);
      await tester.tap(find.byKey(AccountPage.googleKey));
      await tester.pump();

      expect(vinculos, 1);
      await unmountApp(tester);
    });

    testWidgets('sem client id o fluxo não habilita o botão', (tester) async {
      await _abrir(tester, FakeContaRepository(), acaoGoogle: true);

      expect(_googleButton(tester).onPressed, isNull);
      await unmountApp(tester);
    });
  });

  group('espera do vínculo Google', () {
    testWidgets('429: desabilita o botão, mostra "Aguarde N s" e reabilita '
        'quando a espera acaba', (tester) async {
      var agora = DateTime.utc(2026, 11, 22, 12);
      final repo = FakeContaRepository()
        ..falhaVinculo = const ReparaFailure.limiteExcedido(
          message: 'Muitas tentativas.',
          retryAfter: Duration(seconds: 30),
        );
      await _abrir(
        tester,
        repo,
        clientId: _google,
        extras: [
          googleIdTokenGatewayProvider.overrideWithValue(
            FakeGoogleIdTokenGateway(),
          ),
          trackingClockProvider.overrideWithValue(() => agora),
        ],
      );
      expect(_googleButton(tester).onPressed, isNotNull);

      await tester.tap(find.byKey(AccountPage.googleKey));
      await tester.pump();
      await tester.pump();

      expect(repo.vinculos, 1);
      expect(_googleButton(tester).onPressed, isNull);
      expect(find.byKey(AccountPage.googleEsperaKey), findsOneWidget);
      expect(find.textContaining('Aguarde 30 s'), findsOneWidget);

      agora = agora.add(const Duration(seconds: 12));
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('Aguarde 18 s'), findsOneWidget);

      agora = agora.add(const Duration(seconds: 19));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byKey(AccountPage.googleEsperaKey), findsNothing);
      expect(_googleButton(tester).onPressed, isNotNull);
      await unmountApp(tester);
    });
  });

  group('modo mock', () {
    testWidgets('mantém o comportamento atual e não consulta conta', (
      tester,
    ) async {
      await _abrir(tester, null, mock: true, clientId: _google);

      expect(find.text(AccountPage.anonymousHelp), findsOneWidget);
      expect(find.text(AccountPage.unavailable), findsOneWidget);
      expect(find.text(AccountPage.carryHelp), findsOneWidget);
      expect(_googleButton(tester).onPressed, isNull);
      await unmountApp(tester);
    });
  });

  group('sessão vinculada', () {
    testWidgets('mostra nome e e-mail vindos de GET /me', (tester) async {
      final repo = FakeContaRepository()..usuario = kMaria;
      await _abrir(tester, repo);

      expect(find.text('Maria Silva'), findsOneWidget);
      expect(find.text('maria@example.com'), findsOneWidget);
      expect(find.text(AccountPage.anonymousTitle), findsNothing);
      expect(find.byKey(AccountPage.googleKey), findsNothing);
      expect(find.text(AccountPage.signOutLabel), findsOneWidget);
      await unmountApp(tester);
    });

    testWidgets('Sair volta ao estado anônimo', (tester) async {
      final repo = FakeContaRepository()..usuario = kMaria;
      await _abrir(tester, repo);
      repo.usuario = null;

      await tester.tap(find.byKey(AccountPage.saidaKey));
      await tester.pumpAndSettle();

      expect(repo.saidas, 1);
      expect(find.text('Maria Silva'), findsNothing);
      expect(find.text(AccountPage.anonymousTitle), findsOneWidget);
      expect(find.byKey(AccountPage.saidaAvisoKey), findsNothing);
      await unmountApp(tester);
    });

    testWidgets('durante a saída o botão fica ocupado e não repete', (
      tester,
    ) async {
      final repo = FakeContaRepository()
        ..usuario = kMaria
        ..travaSair = Completer<void>();
      await _abrir(tester, repo);

      await tester.tap(find.byKey(AccountPage.saidaKey));
      await tester.pump();
      await tester.tap(find.byKey(AccountPage.saidaKey), warnIfMissed: false);
      await tester.pump();

      expect(repo.saidas, 1);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      repo.usuario = null;
      repo.travaSair!.complete();
      await tester.pumpAndSettle();
      await unmountApp(tester);
    });

    testWidgets('falha antes de limpar: mostra a mensagem e segue vinculada', (
      tester,
    ) async {
      final repo = FakeContaRepository()
        ..usuario = kMaria
        ..falhaSair = const ReparaFailure.tempoEsgotado(
          message: 'A resposta demorou demais. Tente novamente.',
        );
      await _abrir(tester, repo);

      await tester.tap(find.byKey(AccountPage.saidaKey));
      await tester.pumpAndSettle();

      expect(
        find.text('A resposta demorou demais. Tente novamente.'),
        findsOneWidget,
      );
      expect(find.text('Maria Silva'), findsOneWidget);
      await unmountApp(tester);
    });

    testWidgets('servidor não confirmou: sai e avisa', (tester) async {
      final repo = FakeContaRepository()
        ..usuario = kMaria
        ..resultado = ResultadoSaida.servidorNaoConfirmou;
      await _abrir(tester, repo);
      repo.usuario = null;

      await tester.tap(find.byKey(AccountPage.saidaKey));
      await tester.pumpAndSettle();

      expect(find.text(AccountPage.anonymousTitle), findsOneWidget);
      expect(find.text(AccountPage.signOutNoServer), findsOneWidget);
      expect(find.byKey(AccountPage.saidaRepetirKey), findsNothing);
      await unmountApp(tester);
    });

    testWidgets('limpeza incompleta: avisa e oferece repetir', (tester) async {
      final repo = FakeContaRepository()
        ..usuario = kMaria
        ..resultado = ResultadoSaida.limpezaIncompleta;
      await _abrir(tester, repo);
      repo.usuario = null;

      await tester.tap(find.byKey(AccountPage.saidaKey));
      await tester.pumpAndSettle();

      expect(find.text(AccountPage.signOutIncomplete), findsOneWidget);
      repo.resultado = ResultadoSaida.concluida;
      await tester.tap(find.byKey(AccountPage.saidaRepetirKey));
      await tester.pumpAndSettle();

      expect(repo.saidas, 2);
      expect(find.byKey(AccountPage.saidaAvisoKey), findsNothing);
      await unmountApp(tester);
    });

    for (final scale in [1.3, 2.0]) {
      testWidgets('360x640 com texto ${scale}x: sem overflow', (tester) async {
        final repo = FakeContaRepository()..usuario = kMaria;
        await _abrir(tester, repo, screen: kSmallPhoneScreen, textScale: scale);

        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.byKey(AccountPage.saidaKey));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await unmountApp(tester);
      });
    }
  });

  group('contagem de "Meus registros" no rótulo de levar registros', () {
    testWidgets('1 registro carregado: singular', (tester) async {
      await _abrir(
        tester,
        FakeContaRepository(),
        extras: _registros(
          pagina: PaginaOcorrencias(itens: [_resumo('7K2MQ9XT')]),
        ),
      );

      expect(find.text(AccountPage.carryLabel(1)), findsOneWidget);
      await unmountApp(tester);
    });

    testWidgets('N registros carregados: plural com a contagem', (
      tester,
    ) async {
      await _abrir(
        tester,
        FakeContaRepository(),
        extras: _registros(
          pagina: PaginaOcorrencias(
            itens: [
              _resumo('7K2MQ9XT'),
              _resumo('8K2MQ9XT'),
              _resumo('9K2MQ9XT'),
            ],
          ),
        ),
      );

      expect(find.text('Levar os 3 registros deste aparelho'), findsOneWidget);
      await unmountApp(tester);
    });

    testWidgets('com mais páginas: rótulo genérico (contagem incompleta)', (
      tester,
    ) async {
      await _abrir(
        tester,
        FakeContaRepository(),
        extras: _registros(
          pagina: PaginaOcorrencias(
            itens: [_resumo('7K2MQ9XT'), _resumo('8K2MQ9XT')],
            proximoCursor: 'c1',
          ),
        ),
      );

      expect(find.text(AccountPage.carryLabel(0)), findsOneWidget);
      await unmountApp(tester);
    });

    testWidgets('erro ao carregar a lista: rótulo genérico', (tester) async {
      await _abrir(
        tester,
        FakeContaRepository(),
        extras: _registros(
          falha: const ReparaFailure.servicoIndisponivel(message: 'fora'),
        ),
      );

      expect(find.text(AccountPage.carryLabel(0)), findsOneWidget);
      await unmountApp(tester);
    });

    testWidgets('nenhum registro: rótulo genérico', (tester) async {
      await _abrir(
        tester,
        FakeContaRepository(),
        extras: _registros(pagina: PaginaOcorrencias(itens: const [])),
      );

      expect(find.text(AccountPage.carryLabel(0)), findsOneWidget);
      await unmountApp(tester);
    });
  });

  group('erro ao carregar a conta e "Sair da conta" (L3)', () {
    const falha = ReparaFailure.limiteExcedido(
      message: 'Muitas tentativas. Aguarde 5 s.',
      retryAfter: Duration(seconds: 5),
    );

    testWidgets('flag local vinculada: oferece sair e sai', (tester) async {
      final repo = FakeContaRepository()
        ..falhaPerfil = falha
        ..vinculadaLocal = true;
      await _abrir(tester, repo);

      expect(find.byKey(AccountPage.erroKey), findsOneWidget);
      expect(find.byKey(AccountPage.saidaKey), findsOneWidget);

      repo.falhaPerfil = null;
      await tester.tap(find.byKey(AccountPage.saidaKey));
      await tester.pumpAndSettle();

      expect(repo.saidas, 1);
      expect(find.byKey(AccountPage.erroKey), findsNothing);
      await unmountApp(tester);
    });

    testWidgets('flag local ilegível (null): também oferece sair', (
      tester,
    ) async {
      final repo = FakeContaRepository()
        ..falhaPerfil = falha
        ..vinculadaLocal = null;
      await _abrir(tester, repo);

      expect(find.byKey(AccountPage.saidaKey), findsOneWidget);
      await unmountApp(tester);
    });

    testWidgets('flag local anônima (false): não oferece sair', (tester) async {
      final repo = FakeContaRepository()
        ..falhaPerfil = falha
        ..vinculadaLocal = false;
      await _abrir(tester, repo);

      expect(find.byKey(AccountPage.erroKey), findsOneWidget);
      expect(find.byKey(AccountPage.saidaKey), findsNothing);
      await unmountApp(tester);
    });

    testWidgets('falha ao sair no erro: mostra a mensagem e mantém o botão', (
      tester,
    ) async {
      final repo = FakeContaRepository()
        ..falhaPerfil = falha
        ..vinculadaLocal = true
        ..falhaSair = const ReparaFailure.tempoEsgotado(
          message: 'A resposta demorou demais. Tente novamente.',
        );
      await _abrir(tester, repo);

      await tester.tap(find.byKey(AccountPage.saidaKey));
      await tester.pumpAndSettle();

      expect(
        find.text('A resposta demorou demais. Tente novamente.'),
        findsOneWidget,
      );
      expect(find.byKey(AccountPage.saidaKey), findsOneWidget);
      await unmountApp(tester);
    });
  });

  group('carga e erro', () {
    testWidgets('mostra carregando com rótulo para leitor de tela', (
      tester,
    ) async {
      final repo = FakeContaRepository()..travaPerfil = Completer<void>();
      useTestScreen(tester);
      await pumpApp(
        tester,
        overrides: [
          appConfigProvider.overrideWithValue(
            const AppConfig(
              mockMode: false,
              mockScenario: MockScenario.success,
            ),
          ),
          contaRepositoryProvider.overrideWithValue(repo),
          appRouterProvider.overrideWith(
            (ref) => buildAppRouter(initialLocation: AppRoutes.conta),
          ),
        ],
      );
      await tester.pump();
      await tester.pump();

      expect(find.byKey(AccountPage.carregandoKey), findsOneWidget);
      expect(find.bySemanticsLabel(AccountPage.loadingLabel), findsOneWidget);

      repo.travaPerfil!.complete();
      await tester.pumpAndSettle();
      expect(find.text(AccountPage.anonymousTitle), findsOneWidget);
      await unmountApp(tester);
    });

    for (final (nome, falha) in [
      (
        '429',
        const ReparaFailure.limiteExcedido(
          message: 'Muitas tentativas. Aguarde 5 s.',
          retryAfter: Duration(seconds: 5),
        ),
      ),
      (
        '503',
        const ReparaFailure.servicoIndisponivel(
          message: 'Serviço indisponível. Tente em instantes.',
        ),
      ),
      (
        '401',
        const ReparaFailure.sessaoInvalida(
          message: 'Sua sessão expirou. Tente novamente.',
        ),
      ),
    ]) {
      testWidgets(
        'erro $nome mostra a mensagem e "Tentar novamente" recarrega',
        (tester) async {
          final repo = FakeContaRepository()..falhaPerfil = falha;
          await _abrir(tester, repo);

          expect(find.byKey(AccountPage.erroKey), findsOneWidget);
          expect(find.text(falha.message), findsOneWidget);
          expect(find.text('Maria Silva'), findsNothing);

          repo
            ..falhaPerfil = null
            ..usuario = kMaria;
          await tester.tap(find.text('Tentar novamente'));
          await tester.pumpAndSettle();

          expect(find.text('Maria Silva'), findsOneWidget);
          await unmountApp(tester);
        },
      );
    }
  });
}
