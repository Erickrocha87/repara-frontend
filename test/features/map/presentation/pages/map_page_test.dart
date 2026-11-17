// Widget tests for MapPage (screen 390 x 844 unless stated otherwise).
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/app/router/app_router.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/core/widgets/app_error_view.dart';
import 'package:repara/core/widgets/app_skeleton.dart';
import 'package:repara/core/widgets/location_pill.dart';
import 'package:repara/core/widgets/primary_button.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/data/mock/mock_scenario.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/demanda_semelhante.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/demands/domain/repositories/repara_repository.dart';
import 'package:repara/features/map/domain/mock_regions.dart';
import 'package:repara/features/map/presentation/pages/map_page.dart';
import 'package:repara/features/map/presentation/widgets/demand_card.dart';
import 'package:repara/features/map/presentation/widgets/map_header.dart';
import 'package:repara/features/map/presentation/widgets/map_marker.dart';
import 'package:repara/features/map/presentation/widgets/nearby_demands_sheet.dart';
import 'package:repara/features/map/presentation/widgets/stylized_map.dart';
import 'package:repara/features/report/application/report_draft_state.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/application/report_submission_state.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';
import 'package:repara/features/tracking/domain/acompanhamento_demanda.dart';

import '../../../../helpers/test_screen.dart';

/// Repositório de teste controlável: falha enquanto [failing] for verdadeiro e
/// registra o centro de cada chamada.
class _SwitchableRepository implements ReparaRepository {
  _SwitchableRepository({this.failing = false});

  bool failing;
  final List<Coordenada> centros = [];

  @override
  Future<List<DemandaProxima>> demandasProximas({
    required Coordenada centro,
    double raioMetros = 2000,
  }) async {
    centros.add(centro);
    if (failing) {
      throw const ReparaFailure.dadosIndisponiveis(
        message:
            'Não foi possível carregar as demandas próximas. '
            'Verifique sua conexão e tente novamente.',
      );
    }
    return kFixturesDemandas;
  }

  @override
  Future<List<Categoria>> categorias() async => kFixturesCategorias;

  @override
  Future<List<DemandaSemelhante>> demandasSemelhantes(
    NovaOcorrenciaDraft draft,
  ) => throw UnimplementedError('não usado neste teste');

  @override
  Future<ResultadoEnvio> registrarOcorrencia(
    NovaOcorrenciaDraft draft, {
    String? demandaExistenteId,
  }) => throw UnimplementedError('não usado neste teste');

  @override
  Future<AcompanhamentoDemanda> acompanhamento(String codigo) =>
      throw UnimplementedError('não usado neste teste');
}

void main() {
  testWidgets('renders map, header, location pill, CTA and sheet', (
    WidgetTester tester,
  ) async {
    await _pumpMap(tester);

    // Cabeçalho com wordmark "Repara".
    expect(find.text('Repara'), findsOneWidget);

    // Mapa estilizado, com semântica da região atual.
    expect(find.byType(StylizedMapCanvas), findsOneWidget);
    expect(
      tester.getSemantics(find.byType(StylizedMapCanvas)).label,
      contains('Porto Alegre · Centro Histórico'),
    );

    // Seletor de região com nome da região padrão.
    expect(find.text('Porto Alegre · Centro Histórico'), findsOneWidget);
    expect(find.text('Trocar'), findsOneWidget);

    // CTA "Registrar" (por chave, não por texto).
    expect(find.byKey(MapPage.registerCtaKey), findsOneWidget);
    expect(find.byType(PrimaryButton), findsOneWidget);

    // Bottom sheet.
    expect(find.text('12 demandas por perto'), findsOneWidget);
  });

  testWidgets('CTA "Registrar" navigates to capture route', (
    WidgetTester tester,
  ) async {
    await _pumpMap(tester);

    await tester.tap(find.byKey(MapPage.registerCtaKey));
    await tester.pumpAndSettle();

    // A captura exibe "Nova ocorrência" na barra do topo.
    expect(find.text('Nova ocorrência'), findsOneWidget);
  });

  for (final porSheet in [false, true]) {
    testWidgets('abrir a captura descarta rascunho e resultado velhos '
        '(${porSheet ? 'botão do sheet vazio' : 'CTA flutuante'})', (
      tester,
    ) async {
      await _pumpMap(
        tester,
        repository: MockReparaRepository(
          scenario: porSheet ? MockScenario.empty : MockScenario.success,
          defaultDelay: Duration.zero,
        ),
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(MapPage)),
      );
      // Um fluxo anterior que terminou sem passar pela limpeza do Protocolo.
      container.read(reportDraftControllerProvider.notifier)
        ..definirFoto(Uint8List.fromList([1, 2, 3]))
        ..definirCategoria(kFixturesCategorias.first)
        ..definirDescricao('relato velho')
        ..definirLocalizacao(
          const Coordenada(latitude: -30.0346, longitude: -51.23),
          5,
        );
      await container
          .read(reportSubmissionControllerProvider.notifier)
          .enviar();
      expect(
        container.read(reportSubmissionControllerProvider),
        isA<Enviado>(),
      );

      // O "Registrar" do sheet vazio e o CTA flutuante usam o mesmo caminho.
      await tester.tap(
        find.byKey(
          porSheet
              ? const ValueKey('empty-register-cta')
              : MapPage.registerCtaKey,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Nova ocorrência'), findsOneWidget);
      expect(
        container.read(reportDraftControllerProvider),
        const ReportDraftState(),
      );
      expect(
        container.read(reportSubmissionControllerProvider),
        isA<EnvioOcioso>(),
      );
      expect(container.read(resultadoEnvioProvider), isNull);
    });
  }

  testWidgets('renders pinos para cada demanda no estado de sucesso', (
    WidgetTester tester,
  ) async {
    await _pumpMap(tester);

    // 12 pinos no mapa (um por demanda).
    expect(find.byType(MapMarker), findsNWidgets(12));
  });

  testWidgets('renders empty state no sheet quando sem demandas', (
    WidgetTester tester,
  ) async {
    await _pumpMap(
      tester,
      repository: MockReparaRepository(
        scenario: MockScenario.empty,
        defaultDelay: Duration.zero,
      ),
    );

    expect(find.text('Nenhuma demanda por perto'), findsOneWidget);
    expect(find.byType(MapMarker), findsNothing);
  });

  testWidgets('renders error state no sheet e retry real exibe a lista', (
    WidgetTester tester,
  ) async {
    final repository = _SwitchableRepository(failing: true);
    await _pumpMap(tester, repository: repository);

    expect(find.byType(AppErrorView), findsOneWidget);
    expect(find.text('Não foi possível carregar as demandas.'), findsOneWidget);
    expect(
      find.text(
        'Não foi possível carregar as demandas próximas. '
        'Verifique sua conexão e tente novamente.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('ReparaFailure'), findsNothing);
    expect(find.textContaining('Exception'), findsNothing);
    expect(find.text('Tentar novamente'), findsOneWidget);
    expect(find.byType(MapMarker), findsNothing);
    expect(repository.centros, hasLength(1));

    // O botão fica visível sem rolagem manual (sheet expande no erro).
    expect(_isOnScreen(tester, find.text('Tentar novamente')), isTrue);

    // O repositório passa a responder com sucesso e o usuário tenta de novo.
    repository.failing = false;
    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();

    expect(repository.centros, hasLength(2));
    expect(find.byType(AppErrorView), findsNothing);
    // `skipOffstage: false` é necessário: a lista pré-constrói os 12 cards,
    // mas os que ficam fora do viewport do sheet contam como offstage.
    expect(find.byType(DemandCard, skipOffstage: false), findsNWidgets(12));
    expect(find.byType(MapMarker), findsNWidgets(12));
  });

  testWidgets('empty state CTA abre a captura', (WidgetTester tester) async {
    await _pumpMap(
      tester,
      repository: MockReparaRepository(
        scenario: MockScenario.empty,
        defaultDelay: Duration.zero,
      ),
    );

    const cta = ValueKey('empty-register-cta');
    expect(tester.widget<PrimaryButton>(find.byKey(cta)).onPressed, isNotNull);

    // O botão fica visível sem rolagem manual (sheet expande no vazio).
    expect(_isOnScreen(tester, find.byKey(cta)), isTrue);
    await tester.tap(find.byKey(cta));
    await tester.pumpAndSettle();

    expect(find.text('Nova ocorrência'), findsOneWidget);
  });

  testWidgets('trocar a região recarrega as demandas uma única vez', (
    WidgetTester tester,
  ) async {
    final repository = _SwitchableRepository();
    await _pumpMap(tester, repository: repository);
    expect(repository.centros, [mockRegions.first.centro]);

    await tester.tap(find.text('Trocar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Porto Alegre · Bela Vista'));
    await tester.pumpAndSettle();

    // Uma carga inicial + uma carga da nova região: sem reload manual duplo.
    expect(repository.centros, [
      mockRegions.first.centro,
      mockRegions[1].centro,
    ]);
    expect(find.text('Porto Alegre · Bela Vista'), findsOneWidget);
    expect(
      tester.getSemantics(find.byType(StylizedMapCanvas)).label,
      contains('Porto Alegre · Bela Vista'),
    );
    expect(find.byType(MapMarker), findsNWidgets(12));
    expect(find.byType(DemandCard, skipOffstage: false), findsNWidgets(12));
  });

  testWidgets('escolher a região já ativa não recarrega', (
    WidgetTester tester,
  ) async {
    final repository = _SwitchableRepository();
    await _pumpMap(tester, repository: repository);

    await tester.tap(find.text('Trocar'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Porto Alegre · Centro Histórico'),
      ),
    );
    await tester.pumpAndSettle();

    expect(repository.centros, hasLength(1));
  });

  testWidgets(
    'loading com MockScenario.slow mostra skeleton antes do sucesso',
    (WidgetTester tester) async {
      await _pumpMap(
        tester,
        repository: MockReparaRepository(
          scenario: MockScenario.slow,
          defaultDelay: Duration.zero,
        ),
        settle: false,
      );
      await tester.pump();

      expect(find.byType(AppSkeleton), findsWidgets);
      expect(find.byType(DemandCard), findsNothing);
      expect(find.byType(MapMarker), findsNothing);

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(find.byType(AppSkeleton), findsNothing);
      expect(find.byType(DemandCard, skipOffstage: false), findsNWidgets(12));
      expect(find.byType(MapMarker), findsNWidgets(12));
    },
  );

  testWidgets('"Ver lista" expande e "Ver menos" recolhe o sheet', (
    WidgetTester tester,
  ) async {
    await _pumpMap(tester);
    final collapsed = tester.getSize(_sheet).height;
    // O colapsado cobre ao menos o conteúdo (handle, cabeçalho, 1º card).
    final contentMin = NearbyDemandsSheet.collapsedMinHeight(
      tester.element(find.byType(NearbyDemandsSheet)),
      width: kPhoneScreen.width,
    );
    expect(collapsed, greaterThanOrEqualTo(contentMin - 1));

    await tester.tap(find.text('Ver lista'));
    await tester.pumpAndSettle();
    final expanded = tester.getSize(_sheet).height;
    expect(expanded, greaterThan(collapsed));
    expect(expanded, lessThanOrEqualTo(kPhoneScreen.height * 0.85 + 1));

    await tester.tap(find.text('Ver menos'));
    await tester.pumpAndSettle();
    expect(tester.getSize(_sheet).height, closeTo(collapsed, 1));
  });

  testWidgets('arrastar o handle expande e recolhe o sheet', (
    WidgetTester tester,
  ) async {
    await _pumpMap(tester);
    final collapsed = tester.getSize(_sheet).height;

    await tester.drag(find.byKey(_handle), const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(tester.getSize(_sheet).height, greaterThan(collapsed));
    expect(find.text('Ver menos'), findsOneWidget);

    await tester.drag(find.byKey(_handle), const Offset(0, 120));
    await tester.pumpAndSettle();
    expect(tester.getSize(_sheet).height, closeTo(collapsed, 1));
    expect(find.text('Ver lista'), findsOneWidget);
  });

  for (final screen in [kPhoneScreen, kSmallPhoneScreen]) {
    testWidgets('sheet colapsado mostra cabeçalho e o primeiro card inteiro em '
        '${screen.width.round()}x${screen.height.round()}', (
      WidgetTester tester,
    ) async {
      await _pumpMap(tester, screen: screen);

      final list = tester.getRect(find.byType(ListView));
      final card = tester.getRect(find.byType(DemandCard).first);
      expect(card.top, greaterThanOrEqualTo(list.top));
      expect(card.bottom, lessThanOrEqualTo(list.bottom));
      expect(find.text('12 demandas por perto'), findsOneWidget);
      expect(find.text('Ver lista'), findsOneWidget);
    });

    for (final expandSheet in [false, true]) {
      testWidgets(
        'textScale 2.0 em ${screen.width.round()}x${screen.height.round()} '
        '(${expandSheet ? 'sheet expandido' : 'sheet colapsado'}): sem '
        'overflow nem sobreposição',
        (WidgetTester tester) async {
          await _pumpMap(tester, screen: screen, textScale: 2.0);
          if (expandSheet) {
            final collapsedHeight = tester.getSize(_sheet).height;
            // Alcançável sem rolar: o toque cai dentro da tela.
            expect(
              (Offset.zero & screen).contains(
                tester.getCenter(find.text('Ver lista')),
              ),
              isTrue,
            );
            await tester.tap(find.text('Ver lista'));
            await tester.pumpAndSettle();
            // Em telas muito apertadas não sobra espaço para crescer; o
            // sheet nunca encolhe e passa a oferecer "Ver menos".
            expect(find.text('Ver menos'), findsOneWidget);
            expect(
              tester.getSize(_sheet).height,
              greaterThanOrEqualTo(collapsedHeight),
            );
          }

          expect(tester.takeException(), isNull);

          final header = tester.getRect(find.byType(MapHeader));
          final pill = tester.getRect(find.byType(LocationPill));
          final cta = tester.getRect(find.byKey(MapPage.registerCtaKey));
          final sheet = tester.getRect(_sheet);

          expect(header.bottom, lessThanOrEqualTo(pill.top));
          expect(pill.bottom, lessThanOrEqualTo(cta.top));
          expect(cta.bottom, lessThanOrEqualTo(sheet.top));
          expect(sheet.bottom, lessThanOrEqualTo(screen.height));
          expect(header.top, greaterThanOrEqualTo(0));
        },
      );
    }
  }

  testWidgets('todos os pinos ficam na faixa visível, fora do sheet e do CTA', (
    WidgetTester tester,
  ) async {
    await _pumpMap(tester);

    final pillBottom = tester.getRect(find.byType(LocationPill)).bottom;
    final sheetTop = tester.getRect(_sheet).top;
    final cta = tester.getRect(find.byKey(MapPage.registerCtaKey));

    final markers = find.byType(MapMarker);
    expect(markers, findsNWidgets(12));
    for (final marker in tester.widgetList<MapMarker>(markers)) {
      final rect = tester.getRect(find.byWidget(marker));
      expect(rect.top, greaterThanOrEqualTo(pillBottom));
      expect(rect.bottom, lessThanOrEqualTo(sheetTop));
      expect(rect.overlaps(cta), isFalse, reason: marker.demand.id);
    }
  });

  testWidgets(
    'tocar no centro do pino seleciona a demanda e rola o card até a área '
    'visível',
    (WidgetTester tester) async {
      await _pumpMap(tester);

      final listRect = tester.getRect(find.byType(ListView));
      // Visível = o centro do card está dentro da área da lista (o viewport
      // do sheet colapsado é menor que a lista toda).
      bool cardVisible(String id) =>
          listRect.contains(tester.getRect(_card(id)).center);

      // O último pino é o de cima na pilha (os pinos dos mocks são densos e se
      // sobrepõem): seu centro é sempre tocável, e seu card começa fora da
      // área visível da lista.
      final marker = tester.widgetList<MapMarker>(find.byType(MapMarker)).last;
      final id = marker.demand.id;
      expect(cardVisible(id), isFalse);

      final rect = tester.getRect(find.byWidget(marker));
      await tester.tapAt(rect.topLeft + const Offset(24, 21));
      await tester.pumpAndSettle();

      final selectedMarker = tester.widget<MapMarker>(
        find.byWidgetPredicate((w) => w is MapMarker && w.demand.id == id),
      );
      expect(selectedMarker.selected, isTrue);
      expect(tester.widget<DemandCard>(_card(id)).selected, isTrue);
      expect(cardVisible(id), isTrue);
    },
  );

  testWidgets('textScale 1.3 em 390x844: cabeçalho e o primeiro card inteiro', (
    WidgetTester tester,
  ) async {
    await _pumpMap(tester, textScale: 1.3);

    expect(tester.takeException(), isNull);
    final list = tester.getRect(find.byType(ListView));
    final card = tester.getRect(find.byType(DemandCard).first);
    expect(card.top, greaterThanOrEqualTo(list.top));
    expect(card.bottom, lessThanOrEqualTo(list.bottom));
    expect(find.text('12 demandas por perto'), findsOneWidget);
    expect(find.text('Ver lista'), findsOneWidget);
    expect(
      _isOnScreen(tester, find.text('Ver lista'), screen: kPhoneScreen),
      isTrue,
    );
  });

  group('erro e vazio a textScale 2.0 em 360x640', () {
    Future<void> expectReachableAndToggleHasEffect(
      WidgetTester tester, {
      required List<Finder> reachable,
    }) async {
      expect(tester.takeException(), isNull);
      for (final finder in reachable) {
        expect(finder, findsOneWidget);
        expect(
          _isOnScreen(tester, finder, screen: kSmallPhoneScreen),
          isTrue,
          reason: 'fora da área visível do sheet: $finder',
        );
      }

      // "Ver menos"/"Ver lista" nunca é um botão sem efeito.
      final expanded = tester.getSize(_sheet).height;
      await tester.tap(find.text('Ver menos'));
      await tester.pumpAndSettle();
      expect(tester.getSize(_sheet).height, lessThan(expanded));
      expect(find.text('Ver lista'), findsOneWidget);

      await tester.tap(find.text('Ver lista'));
      await tester.pumpAndSettle();
      expect(tester.getSize(_sheet).height, closeTo(expanded, 1));
      expect(tester.takeException(), isNull);
    }

    // Política de map_page.dart: o CTA flutuante "Registrar" só existe quando
    // `sheetHeight + _ctaRoom <= maxHeight`. Se existir, não pode sobrepor o
    // sheet (ficaria sobre o botão do estado de erro/vazio e bloquearia o
    // toque); se não existir, o sheet ocupa o espaço dele.
    void expectFloatingCtaNeverOverlapsSheet(WidgetTester tester) {
      final cta = find.byKey(MapPage.registerCtaKey);
      if (cta.evaluate().isEmpty) return;
      final sheetTop = tester.getRect(_sheet).top;
      expect(tester.getRect(cta).bottom, lessThanOrEqualTo(sheetTop));
    }

    testWidgets('erro: "Tentar novamente" alcançável e tocável sem rolagem '
        'manual', (WidgetTester tester) async {
      final repository = _SwitchableRepository(failing: true);
      await _pumpMap(
        tester,
        repository: repository,
        screen: kSmallPhoneScreen,
        textScale: 2.0,
      );

      await expectReachableAndToggleHasEffect(
        tester,
        reachable: [find.text('Tentar novamente')],
      );
      expectFloatingCtaNeverOverlapsSheet(tester);
      expect(repository.centros, hasLength(1));

      // Toque real, na posição real do botão (sem `warnIfMissed: false`).
      repository.failing = false;
      await tester.tap(find.text('Tentar novamente'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(repository.centros, hasLength(2));
      expect(find.byType(AppErrorView), findsNothing);
      expect(find.byType(DemandCard, skipOffstage: false), findsNWidgets(12));
    });

    testWidgets('vazio: "Registrar" alcançável e tocável sem rolagem manual', (
      WidgetTester tester,
    ) async {
      await _pumpMap(
        tester,
        repository: MockReparaRepository(
          scenario: MockScenario.empty,
          defaultDelay: Duration.zero,
        ),
        screen: kSmallPhoneScreen,
        textScale: 2.0,
      );

      await expectReachableAndToggleHasEffect(
        tester,
        reachable: [find.byKey(const ValueKey('empty-register-cta'))],
      );
      expectFloatingCtaNeverOverlapsSheet(tester);

      // Toque real, na posição real do botão (sem `warnIfMissed: false`).
      await tester.tap(find.byKey(const ValueKey('empty-register-cta')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Nova ocorrência'), findsOneWidget);
    });
  });

  group('expansão automática (erro/vazio) não vence ações manuais', () {
    Future<_SwitchableRepository> pumpFailing(WidgetTester tester) async {
      final repository = _SwitchableRepository(failing: true);
      await _pumpMap(tester, repository: repository);
      // O erro expande o sheet sozinho.
      expect(find.text('Ver menos'), findsOneWidget);
      return repository;
    }

    Future<void> retryAndExpectStillExpanded(
      WidgetTester tester,
      _SwitchableRepository repository,
      double expanded,
    ) async {
      repository.failing = false;
      await tester.tap(find.text('Tentar novamente'));
      await tester.pumpAndSettle();

      expect(find.byType(DemandCard, skipOffstage: false), findsNWidgets(12));
      expect(find.text('Ver menos'), findsOneWidget);
      expect(tester.getSize(_sheet).height, closeTo(expanded, 1));
    }

    testWidgets('recolher e reabrir pelo "Ver lista" mantém expandido após '
        'recarga com sucesso', (WidgetTester tester) async {
      final repository = await pumpFailing(tester);
      final expanded = tester.getSize(_sheet).height;

      await tester.tap(find.text('Ver menos'));
      await tester.pumpAndSettle();
      expect(tester.getSize(_sheet).height, lessThan(expanded));
      await tester.tap(find.text('Ver lista'));
      await tester.pumpAndSettle();

      await retryAndExpectStillExpanded(tester, repository, expanded);
    });

    testWidgets('recolher e reabrir pelo handle mantém expandido após recarga '
        'com sucesso', (WidgetTester tester) async {
      final repository = await pumpFailing(tester);
      final expanded = tester.getSize(_sheet).height;

      await tester.drag(find.byKey(_handle), const Offset(0, 120));
      await tester.pumpAndSettle();
      expect(tester.getSize(_sheet).height, lessThan(expanded));
      await tester.drag(find.byKey(_handle), const Offset(0, -120));
      await tester.pumpAndSettle();

      await retryAndExpectStillExpanded(tester, repository, expanded);
    });

    testWidgets('sem ação manual, a recarga com sucesso recolhe o sheet', (
      WidgetTester tester,
    ) async {
      final repository = await pumpFailing(tester);
      final expanded = tester.getSize(_sheet).height;

      repository.failing = false;
      await tester.tap(find.text('Tentar novamente'));
      await tester.pumpAndSettle();

      expect(find.text('Ver lista'), findsOneWidget);
      expect(tester.getSize(_sheet).height, lessThan(expanded));
    });
  });
}

/// Sheet de demandas (o `AnimatedContainer` que define sua altura).
final _sheet = find.ancestor(
  of: find.byType(NearbyDemandsSheet),
  matching: find.byType(AnimatedContainer),
);

const _handle = ValueKey('sheet-handle');

/// Card da demanda, mesmo fora da área visível (a lista pré-constrói todos).
Finder _card(String id) => find.byWidgetPredicate(
  (w) => w is DemandCard && w.demand.id == id,
  skipOffstage: false,
);

/// Se o widget está inteiro dentro da tela de teste e do recorte do sheet.
bool _isOnScreen(
  WidgetTester tester,
  Finder finder, {
  Size screen = kPhoneScreen,
}) {
  final rect = tester.getRect(finder);
  final screenRect = Offset.zero & screen;
  final sheetRect = tester.getRect(_sheet);
  return screenRect.contains(rect.topLeft) &&
      screenRect.contains(rect.bottomRight) &&
      rect.top >= sheetRect.top &&
      rect.bottom <= sheetRect.bottom;
}

/// Abre o app na tela do mapa com [repository] (padrão: mock de sucesso sem
/// latência), na [screen] e [textScale] dados.
/// [screen] é a área útil do mapa (sem a bottom nav do shell): a tela física
/// ganha [ReparaSizes.bottomNavHeight] a mais, para os cálculos de layout
/// destes testes (definidos para 390x844 e 360x640 de mapa) continuarem
/// valendo. O comportamento com a nav numa tela real de 360x640 (cabeçalho e
/// primeiro card inteiros no sheet colapsado, textScale 1.0 e 1.3) é coberto
/// em `test/app/app_shell_test.dart`.
Future<void> _pumpMap(
  WidgetTester tester, {
  ReparaRepository? repository,
  Size screen = kPhoneScreen,
  double textScale = 1.0,
  bool settle = true,
}) async {
  useTestScreen(
    tester,
    size: Size(screen.width, screen.height + ReparaSizes.bottomNavHeight),
    textScale: textScale,
  );

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        reparaRepositoryProvider.overrideWithValue(
          repository ??
              MockReparaRepository(
                scenario: MockScenario.success,
                defaultDelay: Duration.zero,
              ),
        ),
      ],
      child: MaterialApp.router(routerConfig: buildAppRouter()),
    ),
  );
  if (settle) await tester.pumpAndSettle();
}
