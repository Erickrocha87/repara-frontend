// Testes da tela 04, Possível duplicidade (T14, AC-16, AC-17, AC-19, AC-24).
// O repositório é um fake com contagem de chamadas e portões (`Completer`) para
// segurar a busca e o envio; a navegação usa um GoRouter de teste com páginas de
// marcação no lugar das outras etapas.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:repara/app/router/app_router.dart';
import 'package:repara/app/theme/app_theme.dart';
import 'package:repara/core/widgets/app_error_view.dart';
import 'package:repara/core/widgets/demo_badge.dart';
import 'package:repara/core/widgets/primary_button.dart';
import 'package:repara/core/widgets/step_badge.dart';
import 'package:repara/core/widgets/step_progress.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/demanda_semelhante.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/demands/domain/repositories/repara_repository.dart';
import 'package:repara/features/report/application/report_draft_controller.dart';
import 'package:repara/features/report/application/report_draft_state.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/application/report_submission_controller.dart';
import 'package:repara/features/report/application/report_submission_state.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';
import 'package:repara/features/report/presentation/pages/similar_demands_page.dart';
import 'package:repara/features/report/presentation/widgets/similar_demand_card.dart';
import 'package:repara/features/tracking/domain/acompanhamento_demanda.dart';

import '../../../../helpers/test_screen.dart';

const _coordenada = Coordenada(latitude: -30.0346, longitude: -51.23);

/// PNG 1x1 válido.
final Uint8List _foto = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

final Categoria _buraco = kFixturesCategorias.first;

const _proxima = DemandaSemelhante(
  id: 'sim-1',
  distanciaMetros: 12,
  relatos: 3,
  criadaHaDias: 2,
  semelhanca: Semelhanca.alta,
  maisProximo: true,
);
const _segunda = DemandaSemelhante(
  id: 'sim-2',
  distanciaMetros: 38,
  relatos: 1,
  criadaHaDias: 6,
  semelhanca: Semelhanca.media,
);

const _falhaEnvio = ReparaFailure.envioFalhou(
  message: 'Não foi possível enviar sua ocorrência. Tente novamente.',
);
const _falhaBusca = ReparaFailure.dadosIndisponiveis(
  message: 'Não foi possível buscar registros parecidos agora.',
);

/// Repositório fake: conta chamadas e pode segurar busca/envio num portão.
class _FakeRepository implements ReparaRepository {
  _FakeRepository({this.semelhantes = const [_proxima, _segunda]});

  List<DemandaSemelhante> semelhantes;
  Completer<void>? buscaGate;
  Completer<void>? envioGate;

  /// Falha entregue uma vez na próxima busca / envio.
  Object? buscaFalha;
  Object? envioFalha;

  int buscas = 0;
  final List<String?> envioIds = [];

  @override
  Future<List<DemandaSemelhante>> demandasSemelhantes(
    NovaOcorrenciaDraft draft,
  ) async {
    buscas++;
    await buscaGate?.future;
    final falha = buscaFalha;
    if (falha != null) {
      buscaFalha = null;
      return Future<List<DemandaSemelhante>>.error(falha);
    }
    return semelhantes;
  }

  @override
  Future<AcompanhamentoDemanda> acompanhamento(String codigo) =>
      throw UnimplementedError('não usado neste teste');

  @override
  Future<ResultadoEnvio> registrarOcorrencia(
    NovaOcorrenciaDraft draft, {
    String? demandaExistenteId,
  }) async {
    envioIds.add(demandaExistenteId);
    await envioGate?.future;
    final falha = envioFalha;
    if (falha != null) {
      envioFalha = null;
      return Future<ResultadoEnvio>.error(falha);
    }
    return ResultadoEnvio(
      codigoRastreio: 'REP-DEMO-000001',
      registradoEm: DateTime(2026, 11, 17),
      demandaId: demandaExistenteId ?? 'demo-dem-000001',
      relatosTotais: 1,
      somadoAExistente: demandaExistenteId != null,
    );
  }

  @override
  Future<List<DemandaProxima>> demandasProximas({
    required Coordenada centro,
    double raioMetros = 2000,
  }) async => const [];

  @override
  Future<List<Categoria>> categorias() async => const [];
}

/// Controller que entrega `SemelhantesProntos([])` sem registrar como novo,
/// para exercitar a defesa da página contra um estado vazio inesperado.
class _ProntosVazioController extends ReportSubmissionController {
  @override
  Future<void> carregarSemelhantesOuRegistrar() async {
    state = const SemelhantesProntos(<DemandaSemelhante>[]);
  }
}

class _PreloadedDraft extends ReportDraftController {
  _PreloadedDraft(this._initial);

  final ReportDraftState _initial;

  @override
  ReportDraftState build() => _initial;
}

ReportDraftState _draftCompleto() => ReportDraftState(
  foto: _foto,
  categoria: _buraco,
  descricao: 'Buraco fundo na faixa da direita',
  coordenada: _coordenada,
  precisaoMetros: 8,
);

class _Harness {
  _Harness(this.container, this.router, this.repo);

  final ProviderContainer container;
  final GoRouter router;
  final _FakeRepository repo;

  ReportDraftState get draft => container.read(reportDraftControllerProvider);
}

/// Monta a pilha `/ -> detalhes -> duplicidade` com o rascunho [draft].
Future<_Harness> _open(
  WidgetTester tester, {
  required _FakeRepository repo,
  ReportDraftState? draft,
  Size size = kPhoneScreen,
  double textScale = 1.0,
  List<Override> extraOverrides = const <Override>[],
}) async {
  useTestScreen(tester, size: size, textScale: textScale);
  final overrides = <Override>[
    reparaRepositoryProvider.overrideWithValue(repo),
    reportDraftControllerProvider.overrideWith(
      () => _PreloadedDraft(draft ?? _draftCompleto()),
    ),
    ...extraOverrides,
  ];
  final container = ProviderContainer(overrides: overrides);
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
        builder: (_, _) => marker('detalhes'),
      ),
      GoRoute(
        path: AppRoutes.reportSimilar,
        builder: (_, _) => const SimilarDemandsPage(),
      ),
      GoRoute(
        path: AppRoutes.reportSuccess,
        builder: (_, _) => marker('sucesso'),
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
  // Sem await: o push só completa quando a rota é fechada.
  router.push<void>(AppRoutes.reportDetails).ignore();
  await tester.pumpAndSettle();
  router.push<void>(AppRoutes.reportSimilar).ignore();
  // Dois frames: o da rota e o do callback pós-frame que pede a busca. Sem
  // `pumpAndSettle` porque o spinner de envio nunca assenta.
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  return _Harness(container, router, repo);
}

final _registrarNovo = find.byKey(SimilarDemandsPage.registerNewKey);

/// "Registrar novo" fica abaixo da dobra: rola até ele antes de tocar.
Future<void> _tocarRegistrarNovo(WidgetTester tester) async {
  await tester.ensureVisible(_registrarNovo);
  await tester.pump();
  await tester.tap(_registrarNovo);
}

bool _habilitado(WidgetTester tester, Finder finder) =>
    tester.widget<PrimaryButton>(finder).onPressed != null;

void _expectMinTouchTarget(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48), reason: '$finder largura');
  expect(size.height, greaterThanOrEqualTo(48), reason: '$finder altura');
}

void main() {
  group('cabeçalho', () {
    testWidgets('voltar 48 dp, título, "3 de 3" claro e progresso 3/3', (
      tester,
    ) async {
      await _open(tester, repo: _FakeRepository());

      final back = find.byTooltip('Voltar');
      expect(back, findsOneWidget);
      _expectMinTouchTarget(tester, back);
      expect(find.text('Possível duplicidade'), findsOneWidget);
      final badge = tester.widget<StepBadge>(find.byType(StepBadge));
      expect(badge.current, 3);
      expect(badge.total, 3);
      expect(badge.tone, StepBadgeTone.light);
      expect(find.text('3 de 3'), findsOneWidget);
      final progress = tester.widget<StepProgress>(find.byType(StepProgress));
      expect(progress.current, 3);
      expect(progress.total, 3);
    });

    testWidgets('voltar retorna a Detalhes (pop)', (tester) async {
      await _open(tester, repo: _FakeRepository());

      await tester.tap(find.byTooltip('Voltar'));
      await tester.pumpAndSettle();

      expect(find.text('detalhes'), findsOneWidget);
      expect(find.byType(SimilarDemandsPage), findsNothing);
    });
  });

  group('lista (AC-16)', () {
    testWidgets('mostra as semelhantes em ordem, com "Mais próximo" só no '
        'primeiro', (tester) async {
      await _open(tester, repo: _FakeRepository());

      expect(find.byType(SimilarDemandCard), findsNWidgets(2));
      final primeiro = tester.getTopLeft(
        find.byKey(SimilarDemandCard.sameProblemKey('sim-1')),
      );
      final segundo = tester.getTopLeft(
        find.byKey(SimilarDemandCard.sameProblemKey('sim-2')),
      );
      expect(primeiro.dy, lessThan(segundo.dy));

      expect(find.text('Mais próximo'), findsOneWidget);
      final selo = tester.getTopLeft(find.text('Mais próximo'));
      expect(selo.dy, lessThan(segundo.dy));

      expect(find.textContaining('a 12 m daqui'), findsOneWidget);
      expect(find.textContaining('registrado há 2 dias'), findsOneWidget);
      expect(find.text('3 relatos'), findsOneWidget);
      expect(find.text('semelhança alta'), findsOneWidget);
      expect(find.textContaining('a 38 m daqui'), findsOneWidget);
      expect(find.textContaining('registrado há 6 dias'), findsOneWidget);
      expect(find.text('1 relato'), findsOneWidget);
      expect(find.text('semelhança média'), findsOneWidget);
      expect(find.text('Alguém já registrou isto?'), findsOneWidget);
      expect(
        find.textContaining('Encontramos 2 registros parecidos'),
        findsOneWidget,
      );
    });

    testWidgets('todo card tem o selo Demonstração (R-2)', (tester) async {
      await _open(tester, repo: _FakeRepository());

      for (final id in ['sim-1', 'sim-2']) {
        final card = find.ancestor(
          of: find.byKey(SimilarDemandCard.sameProblemKey(id)),
          matching: find.byType(SimilarDemandCard),
        );
        expect(
          find.descendant(of: card, matching: find.byType(DemoBadge)),
          findsOneWidget,
          reason: id,
        );
      }
      expect(find.text('Demonstração'), findsNWidgets(2));
    });

    testWidgets('"Na dúvida" e "registrar novo" aparecem; âmbar só no '
        'registrar novo (A-12)', (tester) async {
      await _open(tester, repo: _FakeRepository());

      expect(
        find.textContaining('Na dúvida, registre como novo.'),
        findsOneWidget,
      );
      expect(find.text('Nenhum destes — registrar novo'), findsOneWidget);
      expect(
        tester.widget<PrimaryButton>(_registrarNovo).variant,
        PrimaryButtonVariant.amber,
      );
      for (final id in ['sim-1', 'sim-2']) {
        final button = tester.widget<PrimaryButton>(
          find.byKey(SimilarDemandCard.sameProblemKey(id)),
        );
        expect(button.variant, isNot(PrimaryButtonVariant.amber), reason: id);
      }
    });

    testWidgets('busca as semelhantes uma única vez, mesmo com rebuilds', (
      tester,
    ) async {
      final repo = _FakeRepository();
      await _open(tester, repo: repo);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));

      expect(repo.buscas, 1);
      expect(repo.envioIds, isEmpty);
    });

    testWidgets('carregando mostra skeleton com semântica e sem cards', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final repo = _FakeRepository()..buscaGate = Completer<void>();
      await _open(tester, repo: repo);

      expect(find.byKey(SimilarDemandsPage.loadingKey), findsOneWidget);
      expect(find.byType(SimilarDemandCard), findsNothing);
      // Anunciado uma única vez (o skeleton é decorativo).
      expect(
        find.bySemanticsLabel('Procurando registros parecidos…'),
        findsOneWidget,
      );

      repo.buscaGate?.complete();
      await tester.pump();
      await tester.pump();
      expect(find.byType(SimilarDemandCard), findsNWidgets(2));
      handle.dispose();
    });
  });

  group('envio (AC-17)', () {
    testWidgets('"É o mesmo problema" envia com o id e vai ao sucesso', (
      tester,
    ) async {
      final repo = _FakeRepository();
      final h = await _open(tester, repo: repo);

      await tester.tap(find.byKey(SimilarDemandCard.sameProblemKey('sim-2')));
      await tester.pump();
      await tester.pump();
      await tester.pumpAndSettle();

      expect(repo.envioIds, ['sim-2']);
      expect(find.text('sucesso'), findsOneWidget);
      expect(find.byType(SimilarDemandsPage), findsNothing);
      // O rascunho segue intacto: quem limpa é a tela de Protocolo (T15).
      expect(h.draft.completo, isTrue);
    });

    testWidgets('"registrar novo" envia sem id e vai ao sucesso', (
      tester,
    ) async {
      final repo = _FakeRepository();
      await _open(tester, repo: repo);

      await _tocarRegistrarNovo(tester);
      await tester.pump();
      await tester.pump();
      await tester.pumpAndSettle();

      expect(repo.envioIds, [null]);
      expect(find.text('sucesso'), findsOneWidget);
    });

    testWidgets('duplo toque chama o repositório uma única vez', (
      tester,
    ) async {
      final repo = _FakeRepository()..envioGate = Completer<void>();
      await _open(tester, repo: repo);

      final botao = find.byKey(SimilarDemandCard.sameProblemKey('sim-1'));
      // Dois toques no mesmo frame: o segundo só é barrado pela guarda.
      await tester.tap(botao);
      await tester.tap(botao);
      await _tocarRegistrarNovo(tester);
      await tester.pump();

      expect(repo.envioIds, ['sim-1']);

      repo.envioGate?.complete();
      await tester.pump();
      await tester.pumpAndSettle();
      expect(repo.envioIds, ['sim-1']);
    });

    testWidgets('durante o envio tudo fica desabilitado, inclusive o voltar', (
      tester,
    ) async {
      final repo = _FakeRepository()..envioGate = Completer<void>();
      await _open(tester, repo: repo);

      await _tocarRegistrarNovo(tester);
      await tester.pump();

      expect(find.byKey(SimilarDemandsPage.sendingKey), findsOneWidget);
      expect(find.text('Enviando…'), findsOneWidget);
      for (final id in ['sim-1', 'sim-2']) {
        expect(
          _habilitado(tester, find.byKey(SimilarDemandCard.sameProblemKey(id))),
          isFalse,
          reason: id,
        );
      }
      expect(_habilitado(tester, _registrarNovo), isFalse);

      // Voltar da barra e voltar do sistema não saem da tela.
      await tester.tap(find.byTooltip('Voltar'));
      await tester.pump();
      expect(find.byType(SimilarDemandsPage), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.byType(SimilarDemandsPage), findsOneWidget);
      expect(find.text('detalhes'), findsNothing);
      expect(repo.envioIds, [null]);

      repo.envioGate?.complete();
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.text('sucesso'), findsOneWidget);
    });

    testWidgets('falha mostra banner curado com "Tentar novamente" e o '
        'rascunho preservado; retry reenvia o mesmo pedido', (tester) async {
      final repo = _FakeRepository()..envioFalha = _falhaEnvio;
      final h = await _open(tester, repo: repo);

      await tester.tap(find.byKey(SimilarDemandCard.sameProblemKey('sim-1')));
      await tester.pump();
      await tester.pump();

      expect(find.text(_falhaEnvio.message), findsOneWidget);
      expect(find.byKey(SimilarDemandsPage.retryKey), findsOneWidget);
      // A lista continua e os botões voltam a ficar habilitados.
      expect(find.byType(SimilarDemandCard), findsNWidgets(2));
      expect(_habilitado(tester, _registrarNovo), isTrue);
      expect(find.byType(SimilarDemandsPage), findsOneWidget);
      expect(h.draft.completo, isTrue);
      expect(h.draft.foto, isNotNull);
      expect(h.draft.descricao, 'Buraco fundo na faixa da direita');

      await tester.tap(find.byKey(SimilarDemandsPage.retryKey));
      await tester.pump();
      await tester.pump();
      await tester.pumpAndSettle();

      expect(repo.envioIds, ['sim-1', 'sim-1']);
      expect(find.text('sucesso'), findsOneWidget);
    });

    testWidgets('exceção inesperada no envio não vaza texto cru', (
      tester,
    ) async {
      final repo = _FakeRepository()
        ..envioFalha = StateError('detalhe interno -30.0346');
      await _open(tester, repo: repo);

      await _tocarRegistrarNovo(tester);
      await tester.pump();
      await tester.pump();

      expect(find.textContaining('detalhe interno'), findsNothing);
      expect(find.textContaining('-30.0346'), findsNothing);
      expect(find.byKey(SimilarDemandsPage.retryKey), findsOneWidget);
    });
  });

  group('0 semelhantes (AC-16)', () {
    testWidgets('pula a etapa: registra como novo e vai ao sucesso sem '
        'mostrar a lista', (tester) async {
      final repo = _FakeRepository(semelhantes: const [])
        ..envioGate = Completer<void>();
      await _open(tester, repo: repo);

      // Enviando…, sem lista vazia nem botões de escolha.
      expect(find.byKey(SimilarDemandsPage.sendingKey), findsOneWidget);
      expect(find.text('Enviando…'), findsOneWidget);
      expect(find.byType(SimilarDemandCard), findsNothing);
      expect(_registrarNovo, findsNothing);
      expect(find.text('Alguém já registrou isto?'), findsNothing);
      expect(repo.envioIds, [null]);

      repo.envioGate?.complete();
      await tester.pump();
      await tester.pumpAndSettle();

      expect(repo.envioIds, [null]);
      expect(repo.buscas, 1);
      expect(find.text('sucesso'), findsOneWidget);
    });
  });

  group('erro ao carregar', () {
    testWidgets('mostra mensagem curada e "Tentar novamente" refaz a busca', (
      tester,
    ) async {
      final repo = _FakeRepository()..buscaFalha = _falhaBusca;
      await _open(tester, repo: repo);

      expect(find.byType(AppErrorView), findsOneWidget);
      expect(find.text(_falhaBusca.message), findsOneWidget);
      expect(find.byType(SimilarDemandCard), findsNothing);

      await tester.tap(find.text('Tentar novamente'));
      await tester.pump();
      await tester.pump();

      expect(repo.buscas, 2);
      expect(find.byType(AppErrorView), findsNothing);
      expect(find.byType(SimilarDemandCard), findsNWidgets(2));
    });

    testWidgets('exceção inesperada na busca não vaza texto cru', (
      tester,
    ) async {
      final repo = _FakeRepository()
        ..buscaFalha = StateError('detalhe interno -51.23');
      await _open(tester, repo: repo);

      expect(find.byType(AppErrorView), findsOneWidget);
      expect(find.textContaining('detalhe interno'), findsNothing);
      expect(find.textContaining('StateError'), findsNothing);
    });

    testWidgets('retry que volta sem semelhantes registra como novo', (
      tester,
    ) async {
      final repo = _FakeRepository(semelhantes: const [])
        ..buscaFalha = _falhaBusca;
      await _open(tester, repo: repo);

      await tester.tap(find.text('Tentar novamente'));
      await tester.pump();
      await tester.pump();
      await tester.pumpAndSettle();

      expect(repo.buscas, 2);
      expect(repo.envioIds, [null]);
      expect(find.text('sucesso'), findsOneWidget);
    });
  });

  group('cancelamento da busca', () {
    ReportSubmissionState estadoDe(_Harness h) =>
        h.container.read(reportSubmissionControllerProvider);

    testWidgets('voltar na busca cancela: busca vazia que termina depois não '
        'registra a ocorrência', (tester) async {
      final repo = _FakeRepository(semelhantes: const [])
        ..buscaGate = Completer<void>();
      final h = await _open(tester, repo: repo);
      expect(find.byKey(SimilarDemandsPage.loadingKey), findsOneWidget);
      expect(estadoDe(h), isA<CarregandoSemelhantes>());

      await tester.tap(find.byTooltip('Voltar'));
      await tester.pumpAndSettle();
      expect(find.text('detalhes'), findsOneWidget);
      expect(estadoDe(h), isA<EnvioOcioso>());

      repo.buscaGate?.complete();
      await tester.pump();
      await tester.pump();

      expect(repo.envioIds, isEmpty);
      expect(estadoDe(h), isA<EnvioOcioso>());
      expect(h.container.read(resultadoEnvioProvider), isNull);
    });

    testWidgets('voltar do sistema na busca também cancela', (tester) async {
      final repo = _FakeRepository(semelhantes: const [])
        ..buscaGate = Completer<void>();
      final h = await _open(tester, repo: repo);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('detalhes'), findsOneWidget);
      expect(find.byType(SimilarDemandsPage), findsNothing);
      expect(estadoDe(h), isA<EnvioOcioso>());

      repo.buscaGate?.complete();
      await tester.pump();
      await tester.pump();

      expect(repo.envioIds, isEmpty);
      expect(estadoDe(h), isA<EnvioOcioso>());
    });

    testWidgets('sair por `go` durante a busca (sem passar pelo voltar da '
        'tela) cancela: busca vazia que termina depois não registra', (
      tester,
    ) async {
      final repo = _FakeRepository(semelhantes: const [])
        ..buscaGate = Completer<void>();
      final h = await _open(tester, repo: repo);
      expect(estadoDe(h), isA<CarregandoSemelhantes>());

      h.router.go('/');
      await tester.pumpAndSettle();
      expect(find.text('mapa'), findsOneWidget);
      expect(find.byType(SimilarDemandsPage), findsNothing);
      expect(estadoDe(h), isA<EnvioOcioso>());

      repo.buscaGate?.complete();
      await tester.pump();
      await tester.pump();

      expect(repo.envioIds, isEmpty);
      expect(estadoDe(h), isNot(isA<Enviado>()));
      expect(estadoDe(h), isA<EnvioOcioso>());
      expect(h.container.read(resultadoEnvioProvider), isNull);
    });

    testWidgets('reentrada rápida não deixa spinner sem operação', (
      tester,
    ) async {
      final repo = _FakeRepository()..buscaGate = Completer<void>();
      final h = await _open(tester, repo: repo);
      expect(repo.buscas, 1);

      await tester.tap(find.byTooltip('Voltar'));
      await tester.pumpAndSettle();
      expect(estadoDe(h), isA<EnvioOcioso>());

      // Reentra antes de a busca abandonada terminar.
      h.router.push<void>(AppRoutes.reportSimilar).ignore();
      await tester.pump();
      await tester.pump();
      expect(repo.buscas, 2);
      expect(find.byKey(SimilarDemandsPage.loadingKey), findsOneWidget);
      expect(estadoDe(h), isA<CarregandoSemelhantes>());

      repo.buscaGate?.complete();
      await tester.pump();
      await tester.pump();

      expect(find.byType(SimilarDemandCard), findsNWidgets(2));
      expect(find.byKey(SimilarDemandsPage.loadingKey), findsNothing);
      expect(repo.envioIds, isEmpty);
    });

    testWidgets('dispose sem pop (a tela some da árvore) cancela a busca: só o '
        'dispose é exercitado', (tester) async {
      final repo = _FakeRepository(semelhantes: const [])
        ..buscaGate = Completer<void>();
      final h = await _open(tester, repo: repo);
      expect(estadoDe(h), isA<CarregandoSemelhantes>());

      // Troca a árvore inteira: nenhuma rota é "popada", então nem o
      // `PopScope` nem o voltar da tela rodam; só o `dispose`.
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: h.container,
          child: const SizedBox(),
        ),
      );
      await tester.pump();
      expect(estadoDe(h), isA<EnvioOcioso>());

      repo.buscaGate?.complete();
      await tester.pump();
      await tester.pump();

      expect(repo.envioIds, isEmpty);
      expect(estadoDe(h), isA<EnvioOcioso>());
    });

    testWidgets('corrida: o dispose da tela antiga NÃO cancela a busca da nova '
        'visita aberta antes de a transição de saída terminar', (tester) async {
      final repo = _FakeRepository()..buscaGate = Completer<void>();
      final h = await _open(tester, repo: repo);
      expect(repo.buscas, 1);

      // Pop e nova visita no MESMO instante (sem frame entre os dois): a tela
      // antiga só é descartada no frame seguinte, DEPOIS de a nova pedir a
      // busca; o microtask do dispose antigo roda com a busca nova em curso.
      h.router.pop();
      h.router.push<void>(AppRoutes.reportSimilar).ignore();
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.byType(SimilarDemandsPage), findsOneWidget);
      expect(repo.buscas, 2);
      expect(estadoDe(h), isA<CarregandoSemelhantes>());
      expect(find.byKey(SimilarDemandsPage.loadingKey), findsOneWidget);

      // A busca da nova visita segue e conclui: lista, sem registro.
      repo.buscaGate?.complete();
      await tester.pump();
      await tester.pump();
      expect(find.byType(SimilarDemandCard), findsNWidgets(2));
      expect(find.byKey(SimilarDemandsPage.loadingKey), findsNothing);
      expect(estadoDe(h), isA<SemelhantesProntos>());
      expect(repo.envioIds, isEmpty);
      expect(h.container.read(resultadoEnvioProvider), isNull);
    });

    testWidgets('sair durante o retry da busca também cancela (geração do '
        'retry)', (tester) async {
      final repo = _FakeRepository(semelhantes: const [])
        ..buscaFalha = _falhaBusca;
      final h = await _open(tester, repo: repo);
      expect(find.byType(AppErrorView), findsOneWidget);

      repo.buscaGate = Completer<void>();
      await tester.tap(find.text('Tentar novamente'));
      await tester.pump();
      expect(estadoDe(h), isA<CarregandoSemelhantes>());

      await tester.tap(find.byTooltip('Voltar'));
      await tester.pumpAndSettle();
      expect(estadoDe(h), isA<EnvioOcioso>());

      repo.buscaGate?.complete();
      await tester.pump();
      await tester.pump();
      expect(repo.envioIds, isEmpty);
      expect(estadoDe(h), isA<EnvioOcioso>());
    });

    testWidgets('SemelhantesProntos vazio dispara o registro como novo em vez '
        'de spinner eterno', (tester) async {
      final repo = _FakeRepository(semelhantes: const [])
        ..envioGate = Completer<void>();
      await _open(
        tester,
        repo: repo,
        extraOverrides: [
          reportSubmissionControllerProvider.overrideWith(
            _ProntosVazioController.new,
          ),
        ],
      );

      expect(repo.envioIds, [null]);
      expect(find.byKey(SimilarDemandsPage.sendingKey), findsOneWidget);

      repo.envioGate?.complete();
      await tester.pump();
      await tester.pumpAndSettle();
      expect(repo.envioIds, [null]);
      expect(find.text('sucesso'), findsOneWidget);
    });
  });

  group('guarda (AC-19)', () {
    testWidgets(
      'sem foto, troca a tela pela captura sem chamar o repositório',
      (tester) async {
        final repo = _FakeRepository();
        await _open(tester, repo: repo, draft: const ReportDraftState());
        await tester.pumpAndSettle();

        expect(find.text('captura'), findsOneWidget);
        expect(find.byType(SimilarDemandsPage), findsNothing);
        expect(repo.buscas, 0);
        expect(repo.envioIds, isEmpty);
      },
    );

    testWidgets('com foto e local mas sem categoria, troca por Detalhes', (
      tester,
    ) async {
      final repo = _FakeRepository();
      await _open(
        tester,
        repo: repo,
        draft: ReportDraftState(
          foto: _foto,
          coordenada: _coordenada,
          descricao: 'x',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('detalhes'), findsWidgets);
      expect(find.byType(SimilarDemandsPage), findsNothing);
      expect(repo.buscas, 0);
    });

    testWidgets('a rota /report/similar do app resolve para a tela e fica sem '
        'bottom nav', (tester) async {
      useTestScreen(tester);
      final repo = _FakeRepository();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            reparaRepositoryProvider.overrideWithValue(repo),
            reportDraftControllerProvider.overrideWith(
              () => _PreloadedDraft(_draftCompleto()),
            ),
            appRouterProvider.overrideWith(
              (ref) => buildAppRouter(
                initialLocation: AppRoutes.reportSimilar,
                includeDesignSystemGallery: false,
              ),
            ),
          ],
          child: Consumer(
            builder: (context, ref, _) => MaterialApp.router(
              theme: AppTheme.light,
              routerConfig: ref.watch(appRouterProvider),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byType(SimilarDemandsPage), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.byType(SimilarDemandCard), findsNWidgets(2));
    });
  });

  group('acessibilidade e layout (AC-24)', () {
    testWidgets('alvos de toque têm pelo menos 48 dp', (tester) async {
      await _open(tester, repo: _FakeRepository());

      _expectMinTouchTarget(
        tester,
        find.byKey(SimilarDemandCard.sameProblemKey('sim-1')),
      );
      _expectMinTouchTarget(
        tester,
        find.byKey(SimilarDemandCard.sameProblemKey('sim-2')),
      );
      _expectMinTouchTarget(tester, _registrarNovo);
      _expectMinTouchTarget(tester, find.byTooltip('Voltar'));
    });

    testWidgets('cada card tem um resumo semântico com "Demonstração"', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _open(tester, repo: _FakeRepository());

      expect(
        find.bySemanticsLabel(
          'Demanda semelhante a 12 metros, 3 relatos, há 2 dias, '
          'semelhança alta, mais próximo; Demonstração',
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(
          'Demanda semelhante a 38 metros, 1 relato, há 6 dias, '
          'semelhança média; Demonstração',
        ),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('o botão "É o mesmo problema" fala a distância de cada card', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _open(tester, repo: _FakeRepository());

      for (final (id, rotulo) in [
        ('sim-1', 'É o mesmo problema — a 12 metros'),
        ('sim-2', 'É o mesmo problema — a 38 metros'),
      ]) {
        final botao = find.byKey(SimilarDemandCard.sameProblemKey(id));
        final dados = tester.getSemantics(botao).getSemanticsData();
        expect(dados.label, rotulo, reason: id);
        expect(dados.flagsCollection.isButton, isTrue, reason: id);
      }
      handle.dispose();
    });

    testWidgets('sem overflow em 360x640 com texto 1.3x (lista e banner)', (
      tester,
    ) async {
      final repo = _FakeRepository()..envioFalha = _falhaEnvio;
      await _open(tester, repo: repo, size: kSmallPhoneScreen, textScale: 1.3);
      expect(tester.takeException(), isNull);

      // Com o banner de falha também.
      await _tocarRegistrarNovo(tester);
      await tester.pump();
      await tester.pump();
      expect(find.byKey(SimilarDemandsPage.retryKey), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Rolando até o fim, o aviso "Na dúvida" fica alcançável.
      await tester.dragUntilVisible(
        find.textContaining('Na dúvida'),
        find.byType(SingleChildScrollView),
        const Offset(0, -200),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('sem overflow no erro e no envio em 360x640 com texto 1.3x', (
      tester,
    ) async {
      final repo = _FakeRepository(semelhantes: const [])
        ..buscaFalha = _falhaBusca;
      await _open(tester, repo: repo, size: kSmallPhoneScreen, textScale: 1.3);
      expect(find.byType(AppErrorView), findsOneWidget);
      expect(tester.takeException(), isNull);

      repo.envioGate = Completer<void>();
      await tester.tap(find.text('Tentar novamente'));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(SimilarDemandsPage.sendingKey), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
