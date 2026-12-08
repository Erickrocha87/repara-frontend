// Testes da tela 05, Protocolo (T15, AC-18, AC-19, AC-24).
// O envio usa os controllers reais com um repositório fake que devolve o
// resultado desejado; a navegação usa um GoRouter de teste com páginas de
// marcação no lugar do mapa e do acompanhamento. O clipboard é o canal de
// plataforma mockado.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:repara/app/router/app_router.dart';
import 'package:repara/app/theme/app_theme.dart';
import 'package:repara/core/formatting/codigo_protocolo.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/application/nearby_demands_controller.dart';
import 'package:repara/features/demands/application/nearby_demands_state.dart';
import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_detalhe.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/demanda_semelhante.dart';
import 'package:repara/features/demands/domain/entities/status_ocorrencia.dart';
import 'package:repara/features/demands/domain/repositories/repara_repository.dart';
import 'package:repara/features/report/application/report_draft_controller.dart';
import 'package:repara/features/report/application/report_draft_state.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/application/report_submission_state.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';
import 'package:repara/features/report/presentation/pages/success_page.dart';
import 'package:repara/features/tracking/domain/acompanhamento_demanda.dart';
import 'package:repara/features/tracking/domain/ocorrencia_resumo.dart';

import '../../../../helpers/test_screen.dart';

const _coordenada = Coordenada(latitude: -30.0346, longitude: -51.23);
const _codigo = '0000003V';

/// PNG 1x1 válido.
final Uint8List _foto = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

/// Repositório fake: só o envio importa; devolve [resultado].
class _FakeRepository implements ReparaRepository {
  _FakeRepository(this.resultado);

  final ResultadoEnvio resultado;

  @override
  Future<ResultadoEnvio> registrarOcorrencia(
    NovaOcorrenciaDraft draft, {
    required String chaveIdempotencia,
    String? demandaExistenteId,
  }) async => resultado;

  @override
  Future<AcompanhamentoDemanda> acompanhamento(String codigo) =>
      throw UnimplementedError('não usado neste teste');

  @override
  Future<PaginaOcorrencias> minhasOcorrencias({String? cursor}) =>
      throw UnimplementedError('não usado neste teste');

  @override
  Future<List<DemandaSemelhante>> demandasSemelhantes(
    NovaOcorrenciaDraft draft,
  ) async => const [];

  @override
  Future<List<DemandaProxima>> demandasProximas({
    required Coordenada centro,
    double raioMetros = 2000,
  }) async => const [];

  @override
  Future<List<Categoria>> categorias() async => const [];

  @override
  Future<DemandaDetalhe> demandaDetalhe(String id) =>
      throw UnimplementedError();
}

/// Conta as recargas pedidas ao controller do mapa, sem chamar o repositório.
class _MapaEspiao extends NearbyDemandsController {
  int recargas = 0;

  @override
  Future<NearbyDemandsState> build() async => const NearbyDemandsEmpty();

  @override
  Future<void> reload() async => recargas++;

  final List<(String, StatusOcorrencia)> acompanhamentos = [];

  @override
  Future<void> acompanharEnvio({
    required String codigo,
    required StatusOcorrencia status,
  }) async => acompanhamentos.add((codigo, status));
}

class _PreloadedDraft extends ReportDraftController {
  @override
  ReportDraftState build() => ReportDraftState(
    fotos: [_foto],
    categoria: kFixturesCategorias.first,
    descricao: 'Buraco fundo na faixa da direita',
    coordenada: _coordenada,
    precisaoMetros: 8,
  );
}

ResultadoEnvio _resultado({
  StatusOcorrencia status = StatusOcorrencia.novaDemanda,
}) => ResultadoEnvio(
  codigoRastreio: _codigo,
  statusOcorrencia: status,
  registradoEm: DateTime(2026, 11, 17),
);

class _Harness {
  _Harness(this.container, this.router);

  final ProviderContainer container;
  final GoRouter router;

  ReportDraftState get draft => container.read(reportDraftControllerProvider);
  ReportSubmissionState get envio =>
      container.read(reportSubmissionControllerProvider);
}

/// Monta `/ -> /report/success`. Com [resultado] o envio é feito de verdade
/// pelo controller (o rascunho preenchido vira `Enviado`); sem ele a tela abre
/// sem resultado (AC-19).
Future<_Harness> _open(
  WidgetTester tester, {
  ResultadoEnvio? resultado,
  Size size = kPhoneScreen,
  double textScale = 1.0,
  List<Override> overrides = const <Override>[],
}) async {
  useTestScreen(tester, size: size, textScale: textScale);
  Widget marker(String text) => Scaffold(body: Text(text));
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => marker('mapa')),
      GoRoute(
        path: AppRoutes.reportSuccess,
        builder: (_, _) => const SuccessPage(),
      ),
      GoRoute(
        path: AppRoutes.protocoloPattern,
        builder: (_, state) =>
            marker('acompanhar ${state.pathParameters['codigo']}'),
      ),
    ],
  );
  // `ProviderScope` (e não um container solto): ele é descartado depois das
  // telas, como no app; a tela solta o rascunho no próprio dispose.
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        reparaRepositoryProvider.overrideWithValue(
          _FakeRepository(resultado ?? _resultado()),
        ),
        reportDraftControllerProvider.overrideWith(_PreloadedDraft.new),
        ...overrides,
      ],
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(
    tester.element(find.byType(MaterialApp)),
  );
  if (resultado != null) {
    await container.read(reportSubmissionControllerProvider.notifier).enviar();
  }
  // Sem await: o push só completa quando a rota é fechada.
  router.push<void>(AppRoutes.reportSuccess).ignore();
  await tester.pumpAndSettle();
  return _Harness(container, router);
}

/// Mocka o canal de plataforma; devolve a lista dos textos gravados no
/// clipboard. Com [falhar] o `setData` lança.
List<String> _mockClipboard(
  WidgetTester tester, {
  bool falhar = false,
  bool canalAusente = false,
}) {
  final copiados = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'Clipboard.setData') {
        if (canalAusente) {
          // Não é PlatformException: uma falha inesperada do canal.
          throw const FormatException('segredo-interno');
        }
        if (falhar) {
          throw PlatformException(code: 'clipboard');
        }
        final args = call.arguments as Map<Object?, Object?>;
        copiados.add(args['text']! as String);
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  return copiados;
}

final _copiar = find.byKey(SuccessPage.copyKey);
final _voltarAoMapa = find.byKey(SuccessPage.backToMapKey);
final _acompanhar = find.byKey(SuccessPage.trackKey);

void _expectMinTouchTarget(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48), reason: '$finder largura');
  expect(size.height, greaterThanOrEqualTo(48), reason: '$finder altura');
}

void main() {
  group('conteúdo', () {
    testWidgets('título, frase do status e código RPR-XXXX-XXXX', (
      tester,
    ) async {
      await _open(tester, resultado: _resultado());

      expect(find.text('Registro enviado'), findsOneWidget);
      expect(find.text('Nova demanda aberta.'), findsOneWidget);
      expect(find.text('RPR-0000-003V'), findsOneWidget);
      expect(find.byTooltip('Voltar'), findsNothing);
      expect(find.byType(BackButton), findsNothing);
    });

    for (final (status, frase) in [
      (
        StatusOcorrencia.recebida,
        'Recebemos seu registro. Vamos verificar se já existe uma demanda '
            'igual.',
      ),
      (
        StatusOcorrencia.processando,
        'Recebemos seu registro. Vamos verificar se já existe uma demanda '
            'igual.',
      ),
      (StatusOcorrencia.associada, 'Somado a uma demanda existente.'),
      (StatusOcorrencia.novaDemanda, 'Nova demanda aberta.'),
      (StatusOcorrencia.emRevisao, 'Em análise pela equipe.'),
      (
        StatusOcorrencia.desconhecido,
        'Recebemos seu registro. Vamos verificar se já existe uma demanda '
            'igual.',
      ),
    ]) {
      testWidgets('status ${status.name}: frase "$frase", sem relatos', (
        tester,
      ) async {
        await _open(tester, resultado: _resultado(status: status));

        expect(find.text(frase), findsOneWidget);
        expect(find.textContaining('relato'), findsNothing);
        expect(find.textContaining('Agora são'), findsNothing);
      });
    }

    testWidgets('"O que acontece agora" e sem opt-in de e-mail (A-4)', (
      tester,
    ) async {
      await _open(tester, resultado: _resultado());

      expect(find.text(SuccessPage.nextStepsTitle), findsOneWidget);
      expect(find.text(SuccessPage.stepReceivedTitle), findsOneWidget);
      expect(find.text(SuccessPage.stepCheckingTitle), findsOneWidget);
      expect(find.text(SuccessPage.stepCityTitle), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(TextFormField), findsNothing);
      // O único campo de texto é o código (SelectableText, somente leitura).
      final editaveis = tester.widgetList<EditableText>(
        find.byType(EditableText),
      );
      expect(editaveis, hasLength(1));
      expect(editaveis.single.readOnly, isTrue);
      expect(find.textContaining('e-mail', findRichText: true), findsNothing);
      expect(find.byType(Checkbox), findsNothing);
      expect(find.byType(Switch), findsNothing);
    });

    testWidgets('o código usa algarismos tabulares e é selecionável', (
      tester,
    ) async {
      await _open(tester, resultado: _resultado());

      final texto = tester.widget<SelectableText>(
        find.byKey(SuccessPage.codeKey),
      );
      expect(texto.data, formatarCodigo(_codigo));
      expect(
        texto.style?.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
    });

    testWidgets('não mostra foto nem coordenadas do rascunho', (tester) async {
      await _open(tester, resultado: _resultado());

      expect(find.byType(Image), findsNothing);
      expect(find.textContaining('-30.03'), findsNothing);
      expect(find.textContaining('Buraco fundo'), findsNothing);
    });
  });

  group('copiar código', () {
    testWidgets('grava o código no clipboard e troca o rótulo por 2,2 s', (
      tester,
    ) async {
      final copiados = _mockClipboard(tester);
      await _open(tester, resultado: _resultado());
      expect(find.text('Copiar código'), findsOneWidget);
      expect(copiados, isEmpty);

      await tester.tap(_copiar);
      await tester.pump();

      expect(copiados, [_codigo]);
      expect(find.text('Código copiado'), findsOneWidget);
      expect(find.text('Copiar código'), findsNothing);

      await tester.pump(const Duration(milliseconds: 2100));
      expect(find.text('Código copiado'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('Copiar código'), findsOneWidget);
      expect(find.text('Código copiado'), findsNothing);
    });

    testWidgets('tocar de novo reinicia os 2,2 s', (tester) async {
      final copiados = _mockClipboard(tester);
      await _open(tester, resultado: _resultado());

      await tester.tap(_copiar);
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.tap(_copiar);
      await tester.pump();
      expect(copiados, [_codigo, _codigo]);

      // 1,5 s + 1,5 s: o primeiro timer já teria vencido.
      await tester.pump(const Duration(milliseconds: 1500));
      expect(find.text('Código copiado'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 800));
      expect(find.text('Copiar código'), findsOneWidget);
    });

    testWidgets('o rótulo trocado é região viva (anunciado)', (tester) async {
      _mockClipboard(tester);
      final semantics = tester.ensureSemantics();
      await _open(tester, resultado: _resultado());

      await tester.tap(_copiar);
      await tester.pump();

      final data = tester.getSemantics(_copiar).getSemanticsData();
      expect(data.label, contains('Código copiado'));
      expect(data.flagsCollection.isLiveRegion, isTrue);
      expect(data.flagsCollection.isButton, isTrue);

      await tester.pump(SuccessPage.copiedDuration);
      semantics.dispose();
    });

    testWidgets('desmontar a tela cancela o timer (sem timers pendentes)', (
      tester,
    ) async {
      _mockClipboard(tester);
      await _open(tester, resultado: _resultado());

      await tester.tap(_copiar);
      await tester.pump();
      expect(find.text('Código copiado'), findsOneWidget);

      // O teste falha com "A Timer is still pending" se o dispose não cancelar.
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    });

    testWidgets('falha que não é PlatformException também mostra o aviso '
        'curado', (tester) async {
      _mockClipboard(tester, canalAusente: true);
      await _open(tester, resultado: _resultado());

      await tester.tap(_copiar);
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('Código copiado'), findsNothing);
      expect(
        find.text('Não foi possível copiar. Anote o código acima.'),
        findsOneWidget,
      );
      expect(find.textContaining('segredo-interno'), findsNothing);
    });

    testWidgets('falha do clipboard mostra aviso e não diz "copiado"', (
      tester,
    ) async {
      _mockClipboard(tester, falhar: true);
      await _open(tester, resultado: _resultado());

      await tester.tap(_copiar);
      await tester.pump();

      expect(find.text('Código copiado'), findsNothing);
      expect(find.text('Copiar código'), findsOneWidget);
      expect(
        find.text('Não foi possível copiar. Anote o código acima.'),
        findsOneWidget,
      );
    });
  });

  group('navegação e limpeza', () {
    testWidgets('"Voltar ao mapa" vai a / e limpa rascunho e resultado', (
      tester,
    ) async {
      final h = await _open(tester, resultado: _resultado());
      expect(h.draft.fotos, isNotEmpty);
      expect(h.envio, isA<Enviado>());

      await tester.ensureVisible(_voltarAoMapa);
      await tester.tap(_voltarAoMapa);
      await tester.pumpAndSettle();

      expect(find.text('mapa'), findsOneWidget);
      expect(find.byType(SuccessPage), findsNothing);
      expect(h.draft, const ReportDraftState());
      expect(h.draft.fotos, isEmpty);
      expect(h.draft.coordenada, isNull);
      expect(h.envio, isA<EnvioOcioso>());
      expect(h.container.read(resultadoEnvioProvider), isNull);
    });

    testWidgets('sair da tela recarrega as demandas do mapa (matching '
        'assíncrono: a demanda nova só existe depois do envio)', (
      tester,
    ) async {
      final mapa = _MapaEspiao();
      await _open(
        tester,
        resultado: _resultado(),
        overrides: [nearbyDemandsControllerProvider.overrideWith(() => mapa)],
      );
      expect(mapa.recargas, 0);

      await tester.ensureVisible(_voltarAoMapa);
      await tester.tap(_voltarAoMapa);
      await tester.pumpAndSettle();

      expect(mapa.recargas, 1);
      expect(mapa.acompanhamentos, [(_codigo, StatusOcorrencia.novaDemanda)]);
    });

    testWidgets('envio ainda pendente (RECEBIDA): sair da tela também '
        'acompanha o processamento, para o mapa atualizar quando a demanda '
        'existir', (tester) async {
      final mapa = _MapaEspiao();
      await _open(
        tester,
        resultado: _resultado(status: StatusOcorrencia.recebida),
        overrides: [nearbyDemandsControllerProvider.overrideWith(() => mapa)],
      );

      await tester.ensureVisible(_acompanhar);
      await tester.tap(_acompanhar);
      await tester.pumpAndSettle();

      expect(mapa.recargas, 1);
      expect(mapa.acompanhamentos, [(_codigo, StatusOcorrencia.recebida)]);
    });

    testWidgets('o voltar do sistema não fecha: leva ao mapa e limpa', (
      tester,
    ) async {
      final h = await _open(tester, resultado: _resultado());

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('mapa'), findsOneWidget);
      expect(find.byType(SuccessPage), findsNothing);
      expect(h.draft, const ReportDraftState());
      expect(h.envio, isA<EnvioOcioso>());
    });

    testWidgets('a tela não tem pop automático (PopScope bloqueia)', (
      tester,
    ) async {
      await _open(tester, resultado: _resultado());

      expect(
        find.descendant(
          of: find.byType(SuccessPage),
          matching: find.byWidgetPredicate((w) => w is PopScope && !w.canPop),
        ),
        findsOneWidget,
      );
    });

    testWidgets('"Acompanhar demanda" abre /protocolos/<codigo> e limpa', (
      tester,
    ) async {
      final h = await _open(tester, resultado: _resultado());

      await tester.ensureVisible(_acompanhar);
      await tester.tap(_acompanhar);
      await tester.pumpAndSettle();

      expect(find.text('acompanhar $_codigo'), findsOneWidget);
      expect(find.byType(SuccessPage), findsNothing);
      expect(h.draft, const ReportDraftState());
      expect(h.envio, isA<EnvioOcioso>());
    });

    testWidgets('sair por qualquer caminho (dispose) também limpa', (
      tester,
    ) async {
      final h = await _open(tester, resultado: _resultado());
      expect(h.draft.fotos, isNotEmpty);

      h.router.go(AppRoutes.map);
      await tester.pumpAndSettle();

      expect(find.byType(SuccessPage), findsNothing);
      expect(h.draft, const ReportDraftState());
      expect(h.envio, isA<EnvioOcioso>());
    });

    testWidgets('limpar o envio na saída não troca a tela antes de sair', (
      tester,
    ) async {
      final h = await _open(tester, resultado: _resultado());

      // Mesmo que o resultado suma do provider, a tela segue com o protocolo.
      h.container.read(reportSubmissionControllerProvider.notifier).reiniciar();
      await tester.pump();

      expect(find.byType(SuccessPage), findsOneWidget);
      expect(find.text(formatarCodigo(_codigo)), findsOneWidget);
    });
  });

  group('AC-19: sem resultado', () {
    testWidgets('abrir /report/success sem envio redireciona para /', (
      tester,
    ) async {
      final h = await _open(tester);

      expect(find.text('mapa'), findsOneWidget);
      expect(find.byType(SuccessPage), findsNothing);
      expect(h.envio, isA<EnvioOcioso>());
    });

    testWidgets('o redirect não mostra conteúdo nem apaga o rascunho', (
      tester,
    ) async {
      useTestScreen(tester);
      final container = ProviderContainer(
        overrides: [
          reportDraftControllerProvider.overrideWith(_PreloadedDraft.new),
        ],
      );
      addTearDown(container.dispose);
      final router = GoRouter(
        initialLocation: AppRoutes.reportSuccess,
        routes: [
          GoRoute(path: '/', builder: (_, _) => const Text('mapa')),
          GoRoute(
            path: AppRoutes.reportSuccess,
            builder: (_, _) => const SuccessPage(),
          ),
        ],
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: router,
          ),
        ),
      );
      // Primeiro frame: nada do conteúdo da tela.
      expect(find.text('Registro enviado'), findsNothing);
      expect(find.byKey(SuccessPage.codeKey), findsNothing);

      await tester.pumpAndSettle();
      expect(find.text('mapa'), findsOneWidget);
      expect(container.read(reportDraftControllerProvider).fotos, isNotEmpty);
    });
  });

  group('AC-24: layout e semântica', () {
    for (final tamanho in [kPhoneScreen, kSmallPhoneScreen]) {
      testWidgets(
        'sem overflow em ${tamanho.width.toInt()}x${tamanho.height.toInt()} '
        'com textScale 1.3 (copiado e falha incluídos)',
        (tester) async {
          _mockClipboard(tester);
          await _open(
            tester,
            resultado: _resultado(status: StatusOcorrencia.associada),
            size: tamanho,
            textScale: 1.3,
          );
          await tester.ensureVisible(_copiar);
          await tester.pump();
          await tester.tap(_copiar);
          await tester.pump();

          expect(tester.takeException(), isNull);
          expect(find.text('Código copiado'), findsOneWidget);
          // Botões ficam alcançáveis (rolagem) e com alvo >= 48.
          await tester.ensureVisible(_acompanhar);
          await tester.ensureVisible(_voltarAoMapa);
          _expectMinTouchTarget(tester, _copiar);
          _expectMinTouchTarget(tester, _acompanhar);
          _expectMinTouchTarget(tester, _voltarAoMapa);
          await tester.pump(SuccessPage.copiedDuration);
        },
      );
    }

    testWidgets('semântica: título é cabeçalho e o código é lido por partes', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _open(tester, resultado: _resultado());

      final titulo = tester
          .getSemantics(find.text('Registro enviado'))
          .getSemanticsData();
      expect(titulo.flagsCollection.isHeader, isTrue);

      expect(
        find.bySemanticsLabel(
          'Código do protocolo: R P R traço 0 0 0 0 traço 0 0 3 V',
        ),
        findsOneWidget,
      );
      expect(
        SuccessPage.codeSemanticLabel(_codigo),
        'Código do protocolo: R P R traço 0 0 0 0 traço 0 0 3 V',
      );
      semantics.dispose();
    });
  });
}
