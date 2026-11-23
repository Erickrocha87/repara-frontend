// Testes da tela Detalhes (T11, AC-13, AC-15, AC-24). O repositório é o mock
// sem latência; o rascunho vem pré-carregado e a navegação usa um GoRouter de
// teste com páginas de marcação no lugar das outras etapas.
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:repara/app/router/app_routes.dart';
import 'package:repara/app/theme/app_theme.dart';
import 'package:repara/core/config/app_config.dart';
import 'package:repara/core/config/app_config_providers.dart';
import 'package:repara/core/widgets/primary_button.dart';
import 'package:repara/core/widgets/step_badge.dart';
import 'package:repara/core/widgets/step_progress.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/report/application/report_draft_controller.dart';
import 'package:repara/features/report/application/report_draft_state.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/report/domain/origem_localizacao.dart';
import 'package:repara/features/report/domain/validacao_foto.dart';
import 'package:repara/features/report/presentation/pages/details_page.dart';
import 'package:repara/features/report/presentation/widgets/category_picker_sheet.dart';
import 'package:repara/features/report/presentation/widgets/details_category_card.dart';
import 'package:repara/features/report/presentation/widgets/details_location_card.dart';
import 'package:repara/features/report/presentation/widgets/details_photo_card.dart';
import 'package:repara/features/report/presentation/widgets/foto_miniaturas.dart';

import '../../../../helpers/test_screen.dart';

const _coordenada = Coordenada(latitude: -30.0346, longitude: -51.23);

/// PNG 1x1 válido, para o preview decodificar sem erro.
final Uint8List _foto = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

final Categoria _buraco = kFixturesCategorias.first;
final Categoria _dejeto = kFixturesCategorias.last;

/// Rascunho pré-carregado (o controller real, só com outro estado inicial).
class _PreloadedDraft extends ReportDraftController {
  _PreloadedDraft(this._initial);

  final ReportDraftState _initial;

  @override
  ReportDraftState build() => _initial;
}

ReportDraftState _draft({
  int fotos = 1,
  Categoria? categoria,
  String descricao = '',
  bool coordenada = true,
  double? precisao = 8.4,
  OrigemLocalizacao origem = OrigemLocalizacao.gps,
}) {
  return ReportDraftState(
    fotos: [for (var i = 0; i < fotos; i++) _foto],
    categoria: categoria,
    descricao: descricao,
    coordenada: coordenada ? _coordenada : null,
    precisaoMetros: precisao,
    origemLocalizacao: origem,
  );
}

class _Harness {
  _Harness(this.container, this.router);

  final ProviderContainer container;
  final GoRouter router;

  ReportDraftState get draft => container.read(reportDraftControllerProvider);
}

/// Monta a tela com a pilha `/ -> captura -> detalhes` (como no app, onde a
/// captura empilha Detalhes) e o rascunho [draft].
Future<_Harness> _open(
  WidgetTester tester, {
  required ReportDraftState draft,
  MockScenario scenario = MockScenario.success,
  Size size = kPhoneScreen,
  double textScale = 1.0,
  bool settle = true,
  bool mockMode = true,
}) async {
  useTestScreen(tester, size: size, textScale: textScale);
  final overrides = <Override>[
    appConfigProvider.overrideWithValue(
      AppConfig(mockMode: mockMode, mockScenario: MockScenario.success),
    ),
    reparaRepositoryProvider.overrideWithValue(
      MockReparaRepository(scenario: scenario, defaultDelay: Duration.zero),
    ),
    reportDraftControllerProvider.overrideWith(() => _PreloadedDraft(draft)),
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
        builder: (_, _) => const DetailsPage(),
      ),
      GoRoute(
        path: AppRoutes.reportSimilar,
        builder: (_, _) => marker('similares'),
      ),
      GoRoute(
        path: AppRoutes.reportAdjustPin,
        builder: (_, _) => marker('ajuste'),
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
  router.push<void>(AppRoutes.reportCapture).ignore();
  await tester.pumpAndSettle();
  router.push<void>(AppRoutes.reportDetails).ignore();
  if (settle) {
    await tester.pumpAndSettle();
  }
  return _Harness(container, router);
}

final _continue = find.byKey(DetailsPage.continueKey);

/// "Continuar" habilitado, pelo estado real do botão.
bool _enabled(WidgetTester tester, Finder finder) =>
    tester.widget<PrimaryButton>(finder).onPressed != null;

/// Habilitado como o leitor de tela vê (exige `ensureSemantics`).
bool _semanticsEnabled(WidgetTester tester, Finder finder) =>
    tester
        .getSemantics(
          find.descendant(of: finder, matching: find.byType(FilledButton)),
        )
        .getSemanticsData()
        .flagsCollection
        .isEnabled ==
    Tristate.isTrue;

void _expectMinTouchTarget(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48), reason: '$finder largura');
  expect(size.height, greaterThanOrEqualTo(48), reason: '$finder altura');
}

void main() {
  group('cabeçalho (AC-13)', () {
    testWidgets('voltar 48 dp, título, "2 de 3" claro e progresso 2/3', (
      tester,
    ) async {
      await _open(tester, draft: _draft());

      final back = find.byTooltip('Voltar');
      expect(back, findsOneWidget);
      _expectMinTouchTarget(tester, back);
      expect(find.text('Nova ocorrência'), findsOneWidget);
      final badge = tester.widget<StepBadge>(find.byType(StepBadge));
      expect(badge.current, 2);
      expect(badge.total, 3);
      expect(badge.tone, StepBadgeTone.light);
      expect(find.text('2 de 3'), findsOneWidget);
      final progress = tester.widget<StepProgress>(find.byType(StepProgress));
      expect(progress.current, 2);
      expect(progress.total, 3);
    });

    testWidgets('não mostra promessa de borrar rostos ou placas (R-1)', (
      tester,
    ) async {
      await _open(tester, draft: _draft());

      expect(find.textContaining('borrad', findRichText: true), findsNothing);
      expect(find.textContaining('Rostos', findRichText: true), findsNothing);
      expect(find.textContaining('placas', findRichText: true), findsNothing);
    });
  });

  group('modo real: sem sugestão de categoria (H1)', () {
    testWidgets('não sugere categoria nem mostra confiança; Continuar '
        'desabilitado', (tester) async {
      final harness = await _open(
        tester,
        draft: _draft(descricao: 'Buraco na rua'),
        mockMode: false,
      );

      expect(find.byType(DetailsCategoryCard), findsNothing);
      expect(find.textContaining('confiança'), findsNothing);
      expect(find.textContaining('sugerida'), findsNothing);
      expect(find.byKey(DetailsCategoryPlaceholder.chooseKey), findsOneWidget);
      expect(_enabled(tester, _continue), isFalse);
      expect(harness.draft.categoria, isNull);
    });

    testWidgets('escolher a categoria habilita Continuar e é rotulada como '
        'escolha do usuário', (tester) async {
      final harness = await _open(
        tester,
        draft: _draft(descricao: 'Buraco na rua'),
        mockMode: false,
      );

      await tester.tap(find.byKey(DetailsCategoryPlaceholder.chooseKey));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_dejeto.nome));
      await tester.pumpAndSettle();

      expect(harness.draft.categoria, _dejeto);
      expect(find.text('escolhida por você'), findsOneWidget);
      expect(find.textContaining('confiança'), findsNothing);
      expect(_enabled(tester, _continue), isTrue);
    });

    testWidgets('modo mock mantém a sugestão com confiança', (tester) async {
      await _open(tester, draft: _draft(descricao: 'Buraco na rua'));

      expect(
        find.text('sugerida automaticamente · confiança 87%'),
        findsOneWidget,
      );
      expect(_enabled(tester, _continue), isTrue);
    });
  });

  group('contador da descrição (acessibilidade)', () {
    testWidgets('é lido como "N de 2000 caracteres" e só anuncia perto do '
        'limite', (tester) async {
      final semantics = tester.ensureSemantics();
      await _open(tester, draft: _draft(descricao: 'abc'));

      expect(find.text('3/2000'), findsOneWidget);
      var data = tester
          .getSemantics(find.byKey(DetailsPage.counterKey))
          .getSemanticsData();
      expect(data.label, contains('3 de 2000 caracteres'));
      expect(data.flagsCollection.isLiveRegion, isFalse);

      await tester.enterText(
        find.byKey(DetailsPage.descriptionKey),
        'a' * 1900,
      );
      await tester.pump();
      data = tester
          .getSemantics(find.byKey(DetailsPage.counterKey))
          .getSemanticsData();
      expect(data.flagsCollection.isLiveRegion, isTrue);
      semantics.dispose();
    });
  });

  group('categoria sugerida (mock rotulado)', () {
    testWidgets('mostra a sugestão com "confiança 87%"', (tester) async {
      await _open(tester, draft: _draft());

      expect(find.text(_buraco.nome), findsOneWidget);
      expect(
        find.text('sugerida automaticamente · confiança 87%'),
        findsOneWidget,
      );
    });

    testWidgets(
      '"Alterar" lista as categorias e a escolha atualiza o rascunho',
      (tester) async {
        final harness = await _open(tester, draft: _draft());

        await tester.tap(find.byKey(DetailsCategoryCard.alterarKey));
        await tester.pumpAndSettle();

        expect(find.text('Escolha a categoria'), findsOneWidget);
        for (final categoria in kFixturesCategorias) {
          expect(
            find.byKey(Key(CategoryPickerSheet.optionKey(categoria))),
            findsOneWidget,
            reason: categoria.nome,
          );
        }

        await tester.tap(find.text(_dejeto.nome));
        await tester.pumpAndSettle();

        expect(find.text('Escolha a categoria'), findsNothing);
        expect(harness.draft.categoria, _dejeto);
        expect(find.text(_dejeto.nome), findsOneWidget);
        // Escolha do usuário: sem confiança.
        expect(find.text('escolhida por você'), findsOneWidget);
        expect(find.textContaining('confiança'), findsNothing);
      },
    );

    testWidgets('fechar a lista sem escolher mantém a categoria', (
      tester,
    ) async {
      final harness = await _open(tester, draft: _draft(categoria: _buraco));

      await tester.tap(find.byKey(DetailsCategoryCard.alterarKey));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10)); // scrim
      await tester.pumpAndSettle();

      expect(find.text('Escolha a categoria'), findsNothing);
      expect(harness.draft.categoria, _buraco);
    });

    testWidgets('lista com falha: mensagem, "Tentar novamente" e Continuar '
        'desabilitado', (tester) async {
      await _open(
        tester,
        draft: _draft(descricao: 'Buraco na rua'),
        scenario: MockScenario.error,
      );

      expect(
        find.text(
          'Não foi possível carregar as categorias. '
          'Verifique sua conexão e tente novamente.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(DetailsCategoryPlaceholder.retryKey), findsOneWidget);
      expect(find.byType(DetailsCategoryCard), findsNothing);
      expect(_enabled(tester, _continue), isFalse);
      expect(find.text(DetailsPage.reasonCategory), findsOneWidget);
    });

    testWidgets('lista vazia: avisa e mantém Continuar desabilitado', (
      tester,
    ) async {
      await _open(
        tester,
        draft: _draft(descricao: 'Buraco na rua'),
        scenario: MockScenario.empty,
      );

      expect(
        find.text('Nenhuma categoria disponível no momento.'),
        findsOneWidget,
      );
      expect(_enabled(tester, _continue), isFalse);
    });

    testWidgets('enquanto carrega mostra o progresso', (tester) async {
      await _open(tester, draft: _draft(), settle: false);
      await tester.pump(); // abre a rota; o Future das categorias ainda corre

      expect(find.text('Carregando categorias…'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('Carregando categorias…'), findsNothing);
    });
  });

  group('"Continuar" (AC-13)', () {
    testWidgets('sem descrição: desabilitado e explica o motivo', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _open(tester, draft: _draft(categoria: _buraco));

      expect(_enabled(tester, _continue), isFalse);
      expect(find.text(DetailsPage.reasonDescription), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a semântica acompanha o estado habilitado/desabilitado', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _open(tester, draft: _draft(categoria: _buraco));

      expect(_semanticsEnabled(tester, _continue), isFalse);

      await tester.enterText(find.byKey(DetailsPage.descriptionKey), 'Buraco');
      await tester.pump();

      expect(_semanticsEnabled(tester, _continue), isTrue);
      handle.dispose();
    });

    testWidgets('contador mostra N/2000 e acompanha o que é digitado', (
      tester,
    ) async {
      await _open(tester, draft: _draft(categoria: _buraco));
      expect(find.text('0/2000'), findsOneWidget);

      await tester.enterText(find.byKey(DetailsPage.descriptionKey), 'Buraco');
      await tester.pump();

      expect(find.text('6/2000'), findsOneWidget);
    });

    testWidgets('texto digitado ou colado além de 2000 caracteres é cortado', (
      tester,
    ) async {
      final harness = await _open(tester, draft: _draft(categoria: _buraco));

      await tester.enterText(
        find.byKey(DetailsPage.descriptionKey),
        'a' * (limiteDescricaoCaracteres + 50),
      );
      await tester.pump();

      expect(harness.draft.descricao.length, limiteDescricaoCaracteres);
      expect(
        tester
            .widget<TextField>(find.byKey(DetailsPage.descriptionKey))
            .controller!
            .text
            .length,
        limiteDescricaoCaracteres,
      );
      expect(find.text('2000/2000'), findsOneWidget);
      expect(_enabled(tester, _continue), isTrue);
    });

    testWidgets('descrição só com espaços não habilita', (tester) async {
      await _open(tester, draft: _draft(categoria: _buraco));

      await tester.enterText(find.byKey(DetailsPage.descriptionKey), '   \n  ');
      await tester.pump();

      expect(_enabled(tester, _continue), isFalse);
      expect(find.text(DetailsPage.reasonDescription), findsOneWidget);
    });

    testWidgets('sem categoria e sem descrição: motivo combinado', (
      tester,
    ) async {
      await _open(tester, draft: _draft(), scenario: MockScenario.empty);

      expect(_enabled(tester, _continue), isFalse);
      expect(
        find.text('Escolha a categoria e descreva o problema para continuar'),
        findsOneWidget,
      );
    });

    testWidgets('com categoria sugerida e descrição: habilita e some o '
        'motivo', (tester) async {
      final harness = await _open(tester, draft: _draft());
      expect(_enabled(tester, _continue), isFalse);

      await tester.enterText(
        find.byKey(DetailsPage.descriptionKey),
        'Buraco fundo na faixa da direita',
      );
      await tester.pump();

      expect(_enabled(tester, _continue), isTrue);
      expect(find.text(DetailsPage.reasonBoth), findsNothing);
      expect(find.text(DetailsPage.reasonDescription), findsNothing);
      expect(harness.draft.descricao, 'Buraco fundo na faixa da direita');
    });

    testWidgets('usa o verde do fluxo (não o âmbar)', (tester) async {
      await _open(
        tester,
        draft: _draft(categoria: _buraco, descricao: 'x'),
      );

      final button = tester.widget<FilledButton>(
        find.descendant(of: _continue, matching: find.byType(FilledButton)),
      );
      final background = button.style?.backgroundColor?.resolve(
        <WidgetState>{},
      );
      expect(background, const Color(0xFF0B7A58));
    });

    testWidgets('toque duplo faz um único push e fixa a categoria sugerida', (
      tester,
    ) async {
      final harness = await _open(tester, draft: _draft(descricao: 'Buraco'));

      await tester.tap(_continue);
      await tester.tap(_continue, warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(find.text('similares'), findsOneWidget);
      expect(harness.draft.categoria, _buraco);

      harness.router.pop();
      await tester.pumpAndSettle();

      // Um pop basta para voltar a Detalhes: houve só um push.
      expect(find.byType(DetailsPage), findsOneWidget);
      expect(find.text('similares'), findsNothing);
      // Na volta o botão libera de novo.
      expect(_enabled(tester, _continue), isTrue);
    });
  });

  group('descrição', () {
    testWidgets('mostra a dica e inicia com o texto do rascunho', (
      tester,
    ) async {
      await _open(
        tester,
        draft: _draft(categoria: _buraco, descricao: 'Texto salvo'),
      );

      expect(find.text('Texto salvo'), findsOneWidget);
      expect(
        find.text('Descreva o que você vê e onde, em poucas palavras.'),
        findsOneWidget,
      );
      // Sem promessa de detecção de duplicidade.
      expect(find.textContaining('reconhecer'), findsNothing);
      expect(find.textContaining('já registrou'), findsNothing);
    });

    testWidgets('a descrição fica acessível pelo rótulo "Descrição"', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _open(tester, draft: _draft(categoria: _buraco));

      final field = find.bySemanticsLabel(RegExp('Descrição'));
      expect(field, findsOneWidget);
      final data = tester.getSemantics(field).getSemanticsData();
      expect(data.flagsCollection.isTextField, isTrue);
      expect(data.flagsCollection.isMultiline, isTrue);
      handle.dispose();
    });
  });

  group('local', () {
    testWidgets('coordenadas formatadas e precisão do GPS', (tester) async {
      await _open(tester, draft: _draft());

      expect(find.text('30,03460° S, 51,23000° O'), findsOneWidget);
      expect(find.text('GPS do aparelho · precisão ±8 m'), findsOneWidget);
    });

    testWidgets('diz que o local é a posição atual, também na galeria', (
      tester,
    ) async {
      await _open(tester, draft: _draft());

      expect(find.byKey(DetailsPage.localHintKey), findsOneWidget);
      expect(
        find.textContaining('sua posição atual, mesmo em fotos da galeria'),
        findsOneWidget,
      );
    });

    testWidgets('"Ajustar pino" aparece sem rolar em 390x844', (tester) async {
      await _open(tester, draft: _draft(categoria: _buraco));

      final rect = tester.getRect(
        find.byKey(DetailsLocationCard.ajustarPinoKey),
      );
      final footer = tester.getRect(_continue);
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(footer.top));
    });

    testWidgets('sem precisão informada mostra só "GPS do aparelho"', (
      tester,
    ) async {
      await _open(tester, draft: _draft(precisao: null));

      expect(find.text('GPS do aparelho'), findsOneWidget);
    });

    testWidgets('posição ajustada manualmente', (tester) async {
      await _open(tester, draft: _draft(origem: OrigemLocalizacao.ajustada));

      expect(find.text('ajustado manualmente'), findsOneWidget);
      expect(find.textContaining('GPS do aparelho'), findsNothing);
    });

    testWidgets('"Ajustar pino" abre a rota do ajuste uma única vez', (
      tester,
    ) async {
      final harness = await _open(tester, draft: _draft());

      final ajustar = find.byKey(DetailsLocationCard.ajustarPinoKey);
      await tester.ensureVisible(ajustar);
      await tester.tap(ajustar);
      await tester.tap(ajustar, warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(find.text('ajuste'), findsOneWidget);
      harness.router.pop();
      await tester.pumpAndSettle();
      expect(find.byType(DetailsPage), findsOneWidget);
    });

    testWidgets('a semântica não expõe as coordenadas', (tester) async {
      final handle = tester.ensureSemantics();
      await _open(tester, draft: _draft());

      // O texto visível é a única origem das coordenadas; nenhum rótulo cru
      // extra com latitude/longitude.
      expect(find.bySemanticsLabel(RegExp('-30|-51')), findsNothing);
      handle.dispose();
    });
  });

  group('fotos: miniaturas, adicionar e remover (AC-13, AC-15, AC-18)', () {
    testWidgets('cada miniatura é anunciada como "Foto N de M"', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _open(tester, draft: _draft(fotos: 2));

      expect(find.byType(Image), findsNWidgets(2));
      expect(find.bySemanticsLabel('Foto 1 de 2'), findsOneWidget);
      expect(find.bySemanticsLabel('Foto 2 de 2'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(FotoMiniaturas.contadorKey)).data,
        '2 de 5 fotos',
      );
      handle.dispose();
    });

    testWidgets('bytes inválidos não quebram a tela', (tester) async {
      await _open(
        tester,
        draft: ReportDraftState(
          fotos: [
            Uint8List.fromList(const [1, 2, 3]),
          ],
          coordenada: _coordenada,
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.byType(DetailsPhotoCard), findsOneWidget);
    });

    testWidgets('remover uma de várias fotos fica em Detalhes e mantém o '
        'local', (tester) async {
      final harness = await _open(tester, draft: _draft(fotos: 3));

      await tester.tap(find.byKey(FotoMiniaturas.removerKey(1)));
      await tester.pumpAndSettle();

      expect(find.byType(DetailsPage), findsOneWidget);
      expect(harness.draft.fotos, hasLength(2));
      expect(harness.draft.coordenada, _coordenada);
      expect(find.byType(Image), findsNWidgets(2));
    });

    testWidgets('"Adicionar foto" volta à captura e preserva o rascunho', (
      tester,
    ) async {
      final harness = await _open(
        tester,
        draft: _draft(fotos: 2, descricao: 'Mantida'),
      );

      await tester.tap(find.byKey(FotoMiniaturas.addKey));
      await tester.pumpAndSettle();

      expect(find.text('captura'), findsOneWidget);
      expect(harness.draft.fotos, hasLength(2));
      expect(harness.draft.coordenada, _coordenada);
      expect(harness.draft.descricao, 'Mantida');
    });

    testWidgets('com 5 fotos, "Adicionar foto" avisa o limite e não sai', (
      tester,
    ) async {
      final harness = await _open(tester, draft: _draft(fotos: 5));

      // A faixa rola na horizontal: com 5 fotos o "adicionar" fica além da
      // borda.
      await tester.ensureVisible(find.byKey(FotoMiniaturas.addKey));
      await tester.pump();
      await tester.tap(find.byKey(FotoMiniaturas.addKey));
      await tester.pumpAndSettle();

      expect(find.byType(DetailsPage), findsOneWidget);
      expect(find.text(FalhaValidacaoFoto.limiteDeFotos.mensagem), findsOne);
      expect(harness.draft.fotos, hasLength(5));
    });

    testWidgets('remover a última foto limpa foto e localização, mantém '
        'categoria e descrição e volta à captura', (tester) async {
      final harness = await _open(
        tester,
        draft: _draft(categoria: _dejeto, descricao: 'Descrição mantida'),
      );

      final remover = find.byKey(FotoMiniaturas.removerKey(0));
      _expectMinTouchTarget(tester, remover);
      await tester.tap(remover);
      await tester.pumpAndSettle();

      expect(find.text('captura'), findsOneWidget);
      expect(find.byType(DetailsPage), findsNothing);
      final draft = harness.draft;
      expect(draft.fotos, isEmpty);
      expect(draft.categoria, _dejeto);
      expect(draft.descricao, 'Descrição mantida');
      // A foto nova pode ser de outro lugar: a captura relê o GPS.
      expect(draft.coordenada, isNull);
      expect(draft.coordenadaGps, isNull);
      expect(draft.precisaoMetros, isNull);
      expect(draft.origemLocalizacao, OrigemLocalizacao.gps);
    });

    testWidgets('remover a última foto depois de ajustar o pino também limpa '
        'o ajuste', (tester) async {
      final harness = await _open(
        tester,
        draft: _draft(origem: OrigemLocalizacao.ajustada),
      );

      await tester.tap(find.byKey(FotoMiniaturas.removerKey(0)));
      await tester.pumpAndSettle();

      expect(harness.draft.coordenada, isNull);
      expect(harness.draft.origemLocalizacao, OrigemLocalizacao.gps);
    });

    testWidgets('remover a última foto não dispara o redirecionamento da '
        'guarda', (tester) async {
      final harness = await _open(tester, draft: _draft());

      await tester.tap(find.byKey(FotoMiniaturas.removerKey(0)));
      await tester.pumpAndSettle();
      // Só uma captura na pilha: um pop leva ao mapa.
      harness.router.pop();
      await tester.pumpAndSettle();

      expect(find.text('mapa'), findsOneWidget);
    });
  });

  group('voltar preserva o rascunho (AC-15)', () {
    testWidgets('voltar mantém foto, categoria, descrição e localização', (
      tester,
    ) async {
      final harness = await _open(
        tester,
        draft: _draft(origem: OrigemLocalizacao.ajustada),
      );

      await tester.tap(find.byKey(DetailsCategoryCard.alterarKey));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_dejeto.nome));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(DetailsPage.descriptionKey),
        'Dejeto na calçada',
      );
      await tester.pump();

      await tester.tap(find.byTooltip('Voltar'));
      await tester.pumpAndSettle();

      expect(find.text('captura'), findsOneWidget);
      final draft = harness.draft;
      expect(draft.fotos, [_foto]);
      expect(draft.categoria, _dejeto);
      expect(draft.descricao, 'Dejeto na calçada');
      expect(draft.coordenada, _coordenada);
      expect(draft.precisaoMetros, 8.4);
      expect(draft.origemLocalizacao, OrigemLocalizacao.ajustada);
    });

    testWidgets('reabrir Detalhes mostra de novo categoria e descrição', (
      tester,
    ) async {
      final harness = await _open(
        tester,
        draft: _draft(categoria: _dejeto, descricao: 'Texto antigo'),
      );

      await tester.tap(find.byTooltip('Voltar'));
      await tester.pumpAndSettle();
      harness.router.push<void>(AppRoutes.reportDetails).ignore();
      await tester.pumpAndSettle();

      expect(find.text('Texto antigo'), findsOneWidget);
      expect(find.text(_dejeto.nome), findsOneWidget);
    });
  });

  group('guarda de rascunho incompleto', () {
    testWidgets('sem foto troca a tela pela captura', (tester) async {
      await _open(tester, draft: _draft(fotos: 0));

      expect(find.byType(DetailsPage), findsNothing);
      expect(find.text('captura'), findsOneWidget);
    });

    testWidgets('sem localização troca a tela pela captura', (tester) async {
      await _open(tester, draft: _draft(coordenada: false));

      expect(find.byType(DetailsPage), findsNothing);
      expect(find.text('captura'), findsOneWidget);
    });

    testWidgets('rascunho vazio não mostra o formulário', (tester) async {
      await _open(tester, draft: const ReportDraftState());

      expect(find.text('Continuar'), findsNothing);
      expect(find.byType(DetailsPhotoCard), findsNothing);
    });
  });

  group('360x640 com texto 1.3x (AC-24)', () {
    testWidgets('sem overflow e com alvos de toque de 48 dp', (tester) async {
      await _open(
        tester,
        draft: _draft(categoria: _buraco, descricao: 'Descrição'),
        size: kSmallPhoneScreen,
        textScale: 1.3,
      );

      expect(tester.takeException(), isNull);
      _expectMinTouchTarget(tester, find.byTooltip('Voltar'));
      _expectMinTouchTarget(tester, find.byKey(FotoMiniaturas.removerKey(0)));
      _expectMinTouchTarget(tester, find.byKey(FotoMiniaturas.addKey));
      _expectMinTouchTarget(tester, find.byKey(DetailsCategoryCard.alterarKey));
      _expectMinTouchTarget(tester, _continue);
      final ajustar = find.byKey(DetailsLocationCard.ajustarPinoKey);
      await tester.ensureVisible(ajustar);
      await tester.pump();
      _expectMinTouchTarget(tester, ajustar);
      expect(tester.takeException(), isNull);
    });

    testWidgets('com o motivo de "Continuar" visível também não estoura', (
      tester,
    ) async {
      await _open(
        tester,
        draft: _draft(),
        scenario: MockScenario.empty,
        size: kSmallPhoneScreen,
        textScale: 1.3,
      );

      expect(tester.takeException(), isNull);
      expect(find.text(DetailsPage.reasonBoth), findsOneWidget);
      // O botão fica na área fixa de baixo, dentro da tela.
      final rect = tester.getRect(_continue);
      expect(rect.bottom, lessThanOrEqualTo(kSmallPhoneScreen.height));
    });

    testWidgets('lista de categorias cabe com texto grande', (tester) async {
      await _open(
        tester,
        draft: _draft(),
        size: kSmallPhoneScreen,
        textScale: 1.3,
      );

      await tester.tap(find.byKey(DetailsCategoryCard.alterarKey));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      for (final categoria in kFixturesCategorias) {
        _expectMinTouchTarget(
          tester,
          find.byKey(Key(CategoryPickerSheet.optionKey(categoria))),
        );
      }
    });
  });
}
