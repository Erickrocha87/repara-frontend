// Widget tests for MapPage (design m02; screen 390 x 844 unless stated
// otherwise).
//
// Sem rede e sem plugin de localização (AC-20): tiles falsos e
// `FakeLocationService`. A posição do usuário padrão é o centro das fixtures
// (`kLeituraDeTeste`).
import 'dart:async';
import 'dart:io';
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show SemanticsNode;
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:repara/app/router/app_router.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/core/formatting/data_hora.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/application/nearby_demands_state.dart';
import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/data/mock/mock_scenario.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_detalhe.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/demanda_semelhante.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';
import 'package:repara/features/demands/domain/entities/status_ocorrencia.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/demands/domain/repositories/repara_repository.dart';
import 'package:repara/features/map/application/map_clock.dart';
import 'package:repara/features/map/application/map_origin_controller.dart';
import 'package:repara/features/map/application/map_origin_state.dart';
import 'package:repara/features/map/data/map_tile_source.dart';
import 'package:repara/features/map/presentation/latlng.dart';
import 'package:repara/features/map/presentation/pages/map_page.dart';
import 'package:repara/features/map/presentation/widgets/category_filter_chips.dart';
import 'package:repara/features/map/presentation/widgets/cluster_marker.dart';
import 'package:repara/features/map/presentation/widgets/demand_marker.dart';
import 'package:repara/features/map/presentation/widgets/demand_sheet.dart';
import 'package:repara/features/map/presentation/widgets/fan_overlay.dart';
import 'package:repara/features/map/presentation/widgets/map_location_states.dart';
import 'package:repara/features/map/presentation/widgets/map_no_location_view.dart';
import 'package:repara/features/map/presentation/widgets/repara_map_view.dart';
import 'package:repara/features/report/application/report_draft_state.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/application/report_submission_state.dart';
import 'package:repara/features/report/data/location_service.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';
import 'package:repara/features/tracking/domain/acompanhamento_demanda.dart';
import 'package:repara/features/tracking/domain/ocorrencia_resumo.dart';

import '../../../../helpers/fakes/fake_location_service.dart';
import '../../../../helpers/fakes/fake_tile_provider.dart';
import '../../../../helpers/fotos_para_testes.dart';
import '../../../../helpers/map_overrides.dart';
import '../../../../helpers/map_pins.dart';
import '../../../../helpers/test_screen.dart';

/// Repositório de teste controlável: falha enquanto [failing] for verdadeiro,
/// devolve só as demandas de [soCategoriaId] (se dado) e registra o centro de
/// cada chamada.
class _SwitchableRepository implements ReparaRepository {
  _SwitchableRepository({this.failing = false, this.soCategoriaId});

  bool failing;
  final int? soCategoriaId;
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
    final id = soCategoriaId;
    if (id == null) return kFixturesDemandas;
    return kFixturesDemandas.where((d) => d.categoria.id == id).toList();
  }

  @override
  Future<List<Categoria>> categorias() async => kFixturesCategorias;

  @override
  Future<DemandaDetalhe> demandaDetalhe(String id) async {
    for (final d in kFixturesDemandas) {
      if (d.id != id) continue;
      return DemandaDetalhe(
        id: d.id,
        categoria: d.categoria,
        status: d.status,
        relatos: d.relatos,
        posicao: d.posicaoMapa,
        criadoEm: d.criadoEm,
        numeroProtocolo: d.numeroProtocolo,
        historico: d.historico,
      );
    }
    throw const ReparaFailure.naoEncontrado(
      message: 'Esta demanda não está mais disponível.',
    );
  }

  @override
  Future<List<DemandaSemelhante>> demandasSemelhantes(
    NovaOcorrenciaDraft draft,
  ) => throw UnimplementedError('não usado neste teste');

  @override
  Future<ResultadoEnvio> registrarOcorrencia(
    NovaOcorrenciaDraft draft, {
    required String chaveIdempotencia,
    String? demandaExistenteId,
  }) => throw UnimplementedError('não usado neste teste');

  @override
  Future<AcompanhamentoDemanda> acompanhamento(String codigo) =>
      throw UnimplementedError('não usado neste teste');

  @override
  Future<PaginaOcorrencias> minhasOcorrencias({String? cursor}) =>
      throw UnimplementedError('não usado neste teste');
}

/// Como [_SwitchableRepository], com a consulta do envio já decidida
/// (`NOVA_DEMANDA`): o acompanhamento depois do envio atualiza o mapa.
class _ProcessadoRepository extends _SwitchableRepository {
  @override
  Future<AcompanhamentoDemanda> acompanhamento(String codigo) async =>
      AcompanhamentoDemanda(
        codigo: codigo,
        statusOcorrencia: StatusOcorrencia.novaDemanda,
        categoria: kFixturesCategorias.first,
        criadoEm: kFixturesReferencia,
        atualizadoEm: kFixturesReferencia,
        linhaDoTempo: const [],
        minha: true,
      );
}

/// Posição do usuário a ~110 m ao norte do centro das fixtures (<= 1000 m).
const _pertoDoCentro = LocationPronto(
  coordenada: Coordenada(latitude: -30.0267, longitude: -51.2287),
  precisaoMetros: 8,
);

/// Posição do usuário em São Paulo (>> 1000 m do centro das fixtures).
const _longe = LocationPronto(
  coordenada: Coordenada(latitude: -23.55, longitude: -46.63),
  precisaoMetros: 8,
);

const _atribuicao = '© OpenStreetMap contributors';

void main() {
  testWidgets('renderiza mapa, chips, CTA e atribuição; sem lista de '
      'demandas nem pill de localização', (WidgetTester tester) async {
    await _pumpMap(tester);

    expect(find.byType(ReparaMapView), findsOneWidget);
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.text(_atribuicao), findsOneWidget);

    expect(find.byKey(CategoryFilterChips.todasKey), findsOneWidget);
    for (final c in kFixturesCategorias) {
      expect(find.byKey(CategoryFilterChips.chaveDaCategoria(c.id)), findsOne);
    }
    expect(find.byKey(MapPage.registerCtaKey), findsOneWidget);
    expect(find.text(MapPage.ctaLabel), findsOneWidget);

    // Sem o sheet "N demandas por perto" (Q4) nem o pill (m02).
    expect(find.textContaining('demandas por perto'), findsNothing);
    expect(find.text('Ver lista'), findsNothing);
    expect(find.text('Perto de você'), findsNothing);
    expect(find.byType(DemandMarker), findsWidgets);
  });

  testWidgets('o mapa ocupa a tela toda, atrás do topo e do CTA', (
    WidgetTester tester,
  ) async {
    await _pumpMap(tester);

    final mapa = tester.getRect(find.byType(FlutterMap));
    expect(mapa.top, 0);
    expect(mapa.left, 0);
    expect(mapa.width, kPhoneScreen.width);
    expect(mapa.height, kPhoneScreen.height);
    expect(
      mapa.overlaps(tester.getRect(find.byKey(MapPage.registerCtaKey))),
      true,
    );
  });

  group('CTA "Registrar problema"', () {
    testWidgets('pill de 58 dp com ícone de câmera, centralizado', (
      WidgetTester tester,
    ) async {
      await _pumpMap(tester);

      final cta = tester.getRect(find.byKey(MapPage.registerCtaKey));
      expect(cta.height, ReparaSizes.mapCtaHeight);
      expect(cta.center.dx, closeTo(kPhoneScreen.width / 2, 1));
      expect(
        find.descendant(
          of: find.byKey(MapPage.registerCtaKey),
          matching: find.byIcon(Icons.photo_camera_outlined),
        ),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel(MapPage.ctaLabel), findsWidgets);
    });

    testWidgets('abre a captura', (WidgetTester tester) async {
      await _pumpMap(tester);

      await tester.tap(find.byKey(MapPage.registerCtaKey));
      await tester.pumpAndSettle();

      expect(find.text('Nova ocorrência'), findsOneWidget);
    });

    testWidgets('descarta rascunho e resultado de envio velhos', (
      tester,
    ) async {
      final env = await _pumpMap(tester);
      final container = env.container;
      container.read(reportDraftControllerProvider.notifier)
        ..adicionarFoto(jpegParaTestes())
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

      await tester.tap(find.byKey(MapPage.registerCtaKey));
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

    testWidgets('o "Registrar" do cartão de vazio usa o mesmo caminho', (
      tester,
    ) async {
      await _pumpMap(
        tester,
        repository: MockReparaRepository(
          scenario: MockScenario.empty,
          defaultDelay: Duration.zero,
        ),
      );

      await tester.tap(find.byKey(MapPage.emptyRegisterKey));
      await tester.pumpAndSettle();

      expect(find.text('Nova ocorrência'), findsOneWidget);
    });
  });

  group('chips de filtro', () {
    final estados = <String, LocationState?>{
      'aguardando': null,
      'usuário': kLeituraDeTeste,
    };
    for (final estado in estados.entries) {
      testWidgets('chips visíveis: ${estado.key}', (tester) async {
        await _pumpMap(tester, leitura: estado.value);

        expect(find.byKey(CategoryFilterChips.todasKey), findsOneWidget);
      });
    }

    testWidgets('chips visíveis com erro das demandas', (tester) async {
      await _pumpMap(tester, repository: _SwitchableRepository(failing: true));
      expect(find.byKey(CategoryFilterChips.todasKey), findsOneWidget);
    });

    testWidgets('chips visíveis com carregamento das demandas', (tester) async {
      await _pumpMap(
        tester,
        repository: MockReparaRepository(
          scenario: MockScenario.slow,
          defaultDelay: Duration.zero,
        ),
        settle: false,
      );
      await tester.pump();
      expect(find.byKey(CategoryFilterChips.todasKey), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
    });

    testWidgets('"Todas" começa selecionado e anuncia a seleção', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pumpMap(tester);

      final dados = tester
          .getSemantics(find.byKey(CategoryFilterChips.todasKey))
          .getSemanticsData();
      expect(dados.label, 'Todas');
      expect(dados.flagsCollection.isButton, isTrue);
      expect(dados.flagsCollection.isSelected, Tristate.isTrue);
      handle.dispose();
    });

    testWidgets('escolher uma categoria filtra os pinos e marca só ela', (
      tester,
    ) async {
      final env = await _pumpMap(tester);
      final categoria = kFixturesCategorias.first;
      final todas = _visiveis(env.container);
      final daCategoria = todas
          .where((d) => d.categoria.id == categoria.id)
          .map((d) => d.id)
          .toSet();
      expect(daCategoria, isNotEmpty);
      expect(daCategoria.length, lessThan(todas.length));

      await tester.tap(
        find.byKey(CategoryFilterChips.chaveDaCategoria(categoria.id)),
      );
      await tester.pumpAndSettle();

      final estado =
          env.container.read(nearbyDemandsControllerProvider).value!
              as NearbyDemandsSuccess;
      expect(estado.categoriaFiltroId, categoria.id);
      expect(_visiveis(env.container).map((d) => d.id).toSet(), daCategoria);
      // Só pinos da categoria escolhida na tela.
      for (final pino in pinosNoMapa(tester)) {
        expect(daCategoria, contains(pino.id));
      }
      expect(_chipSelecionado(tester, CategoryFilterChips.todasKey), isFalse);
      expect(
        _chipSelecionado(
          tester,
          CategoryFilterChips.chaveDaCategoria(categoria.id),
        ),
        isTrue,
      );

      // "Todas" remove o filtro.
      await tester.tap(find.byKey(CategoryFilterChips.todasKey));
      await tester.pumpAndSettle();
      expect(_visiveis(env.container), hasLength(todas.length));
      expect(_chipSelecionado(tester, CategoryFilterChips.todasKey), isTrue);
    });

    testWidgets('chips têm 38 dp visuais e alvo de 48 dp', (tester) async {
      await _pumpMap(tester);

      final alvo = tester.getRect(find.byKey(CategoryFilterChips.todasKey));
      expect(alvo.height, greaterThanOrEqualTo(ReparaSizes.minTouchTarget));
      expect(alvo.width, greaterThanOrEqualTo(ReparaSizes.minTouchTarget));
      final visual = tester.getRect(
        find
            .descendant(
              of: find.byKey(CategoryFilterChips.todasKey),
              matching: find.byType(InkWell),
            )
            .first,
      );
      expect(visual.height, ReparaSizes.chipHeight);
    });

    testWidgets('a fileira de chips rola na horizontal em 360 dp', (
      tester,
    ) async {
      await _pumpMap(tester, screen: kSmallPhoneScreen, textScale: 1.3);

      final ultimo = find.byKey(
        CategoryFilterChips.chaveDaCategoria(kFixturesCategorias.last.id),
      );
      await tester.ensureVisible(ultimo);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(ultimo).right,
        lessThanOrEqualTo(kSmallPhoneScreen.width),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('cartões de estado das demandas', () {
    testWidgets('carregando: cartão "Carregando demandas por perto…" e sem '
        'pinos', (tester) async {
      await _pumpMap(
        tester,
        repository: MockReparaRepository(
          scenario: MockScenario.slow,
          defaultDelay: Duration.zero,
        ),
        settle: false,
      );
      await tester.pump();

      expect(find.text(MapLocationTexts.carregandoDemandas), findsOneWidget);
      expect(find.byType(DemandMarker), findsNothing);

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text(MapLocationTexts.carregandoDemandas), findsNothing);
      expect(find.byType(DemandMarker), findsWidgets);
    });

    testWidgets('vazio: título, mensagem e "Registrar"', (tester) async {
      await _pumpMap(
        tester,
        repository: MockReparaRepository(
          scenario: MockScenario.empty,
          defaultDelay: Duration.zero,
        ),
      );

      expect(find.text('Nenhuma demanda por perto'), findsOneWidget);
      expect(find.text(MapLocationTexts.vazioMensagem), findsOneWidget);
      expect(find.byKey(MapPage.emptyRegisterKey), findsOneWidget);
      expect(find.byType(DemandMarker), findsNothing);
    });

    testWidgets('erro: mensagem tipada, sem texto técnico, e "Tentar '
        'novamente" recarrega', (tester) async {
      final repository = _SwitchableRepository(failing: true);
      await _pumpMap(tester, repository: repository);

      expect(find.text('Não foi possível carregar as demandas.'), findsOne);
      expect(
        find.text(
          'Não foi possível carregar as demandas próximas. '
          'Verifique sua conexão e tente novamente.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('ReparaFailure'), findsNothing);
      expect(find.textContaining('Exception'), findsNothing);
      expect(find.byType(DemandMarker), findsNothing);
      expect(repository.centros, hasLength(1));
      _expectAlvoMinimo(tester, find.byKey(MapPage.retryKey));

      repository.failing = false;
      await tester.tap(find.byKey(MapPage.retryKey));
      await tester.pumpAndSettle();

      expect(repository.centros, hasLength(2));
      expect(find.byKey(MapPage.retryKey), findsNothing);
      expect(find.byType(DemandMarker), findsWidgets);
    });

    testWidgets('filtro sem resultado: "Nenhuma demanda de <categoria> por '
        'perto" e "Ver todas" limpa o filtro (AC-8)', (tester) async {
      final so = kFixturesCategorias.first;
      final outra = kFixturesCategorias.last;
      final env = await _pumpMap(
        tester,
        repository: _SwitchableRepository(soCategoriaId: so.id),
      );
      expect(find.byKey(MapPage.verTodasKey), findsNothing);
      expect(_visiveis(env.container), isNotEmpty);

      await _tocarChip(tester, outra.id);

      expect(find.text('Nenhuma demanda de ${outra.nome} por perto'), findsOne);
      expect(find.byType(DemandMarker), findsNothing);
      _expectAlvoMinimo(tester, find.byKey(MapPage.verTodasKey));

      await tester.tap(find.byKey(MapPage.verTodasKey));
      await tester.pumpAndSettle();

      expect(find.byKey(MapPage.verTodasKey), findsNothing);
      expect(find.byType(DemandMarker), findsWidgets);
      expect(_chipSelecionado(tester, CategoryFilterChips.todasKey), isTrue);
    });
  });

  group('localização e origem do mapa', () {
    testWidgets('aguardando a primeira leitura: cartão, sem mapa e sem tiles '
        '(AC-11)', (tester) async {
      final repository = _SwitchableRepository();
      final env = await _pumpMap(tester, repository: repository, leitura: null);

      expect(find.text(MapLocationTexts.aguardando), findsOneWidget);
      expect(find.byType(FlutterMap), findsNothing);
      expect(find.byType(ReparaMapView), findsNothing);
      expect(env.tilesPedidos(), 0);
      expect(find.byType(DemandMarker), findsNothing);
      expect(repository.centros, isEmpty);
      expect(find.text(MapLocationTexts.semLocalizacaoTitulo), findsNothing);
      expect(find.byKey(MapPage.registerCtaKey), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('com a posição do usuário: mapa centrado na faixa visível e '
        'tiles pedidos (AC-1)', (tester) async {
      final env = await _pumpMap(tester);

      expect(find.text(MapLocationTexts.aguardando), findsNothing);
      expect(find.text(MapLocationTexts.semLocalizacaoTitulo), findsNothing);
      expect(env.tilesPedidos(), greaterThan(0));
      expect(_camera(tester).zoom, ReparaMapView.zoomInicial);

      // A origem fica no centro da faixa entre o topo e o CTA.
      final ponta = _pontaNaTela(tester, kFixturesCentro);
      final faixaTop = tester.getRect(find.byType(CategoryFilterChips)).bottom;
      final faixaBase = tester.getRect(find.byKey(MapPage.registerCtaKey)).top;
      expect(ponta.dy, greaterThan(faixaTop));
      expect(ponta.dy, lessThan(faixaBase));
    });

    testWidgets('ao abrir, a leitura não pede permissão e encerra (AC-7, '
        'AC-12)', (tester) async {
      final env = await _pumpMap(tester);

      expect(env.location.pedidosDePermissaoRecebidos, [false]);
      expect(env.location.temOuvinte, isFalse);
    });

    testWidgets('permissão negada: m13 no lugar do mapa, sem tiles, chips nem '
        'CTA; "Usar minha localização" de 48 dp pede a permissão só no toque '
        '(AC-6)', (tester) async {
      final env = await _pumpMap(
        tester,
        leitura: const LocationPermissaoNegada(),
      );

      expect(find.byType(MapNoLocationView), findsOneWidget);
      expect(find.byType(ReparaMapView), findsNothing);
      expect(find.byType(FlutterMap), findsNothing);
      expect(env.tilesPedidos(), 0);
      expect(find.byType(CategoryFilterChips), findsNothing);
      expect(find.byKey(MapPage.registerCtaKey), findsNothing);
      expect(find.textContaining('demonstração'), findsNothing);
      expect(find.text(MapLocationTexts.semLocalizacaoTitulo), findsOneWidget);
      expect(find.text(MapLocationTexts.semLocalizacaoTexto), findsOneWidget);
      expect(find.text(MapLocationTexts.ajudaConfiguracoes), findsOneWidget);
      _expectAlvoMinimo(
        tester,
        find.byKey(MapNoLocationView.usarMinhaLocalizacaoKey),
      );
      expect(env.location.pedidosDePermissaoRecebidos, [false]);

      await tester.tap(find.byKey(MapNoLocationView.usarMinhaLocalizacaoKey));
      await tester.pumpAndSettle();

      expect(env.location.pedidosDePermissaoRecebidos, [false, true]);
    });

    testWidgets('permissão negada: sem pedido de demandas nem cartão delas '
        '(AC-6)', (tester) async {
      final repository = _SwitchableRepository();
      await _pumpMap(
        tester,
        repository: repository,
        leitura: const LocationPermissaoNegada(),
      );

      expect(repository.centros, isEmpty);
      expect(find.byType(DemandMarker), findsNothing);
      expect(find.text(MapLocationTexts.carregandoDemandas), findsNothing);
    });

    testWidgets('lugar escolhido: mapa no lugar, sem ponto do usuário, '
        'demandas ao redor dele e "Usar minha localização" segue o motivo '
        '(AC-8)', (tester) async {
      final repository = _SwitchableRepository();
      final env = await _pumpMap(
        tester,
        repository: repository,
        leitura: const LocationPermissaoNegada(),
      );

      env.container
          .read(mapOriginControllerProvider.notifier)
          .escolherLugar(kFixturesCentro);
      await tester.pumpAndSettle();

      expect(find.byType(ReparaMapView), findsOneWidget);
      expect(find.byType(MapNoLocationView), findsNothing);
      expect(env.tilesPedidos(), greaterThan(0));
      expect(repository.centros, [kFixturesCentro]);
      expect(find.text(MapLocationTexts.semLocalizacaoTitulo), findsNothing);
      expect(
        tester.widget<ReparaMapView>(find.byType(ReparaMapView)).ultimaLeitura,
        isNull,
      );
      expect(find.byTooltip('Centralizar na minha localização'), findsNothing);

      await tester.tap(find.byTooltip(MapLocationTexts.usarMinhaLocalizacao));
      await tester.pumpAndSettle();

      // Permissão negada: a ação do motivo pede a permissão (diálogo do SO).
      expect(env.location.pedidosDePermissaoRecebidos, [false, true]);
    });

    testWidgets('recusou ("Agora não" na m12): m13 sem leitura nem linha de '
        'motivo; "Usar minha localização" pede a permissão', (tester) async {
      final env = await _pumpMap(
        tester,
        leitura: const LocationPermissaoNegada(),
      );
      env.container.read(mapOriginControllerProvider.notifier).recusar();
      await tester.pumpAndSettle();

      expect(find.byType(MapNoLocationView), findsOneWidget);
      expect(env.location.temOuvinte, isFalse);
      expect(env.location.pedidosDePermissaoRecebidos, [false]);
      for (final m in MapMotivoSemLocalizacao.values) {
        final texto = MapLocationTexts.mensagem(m);
        if (texto != null) expect(find.text(texto), findsNothing);
      }

      await tester.tap(find.text(MapLocationTexts.usarMinhaLocalizacao));
      await tester.pumpAndSettle();
      expect(env.location.pedidosDePermissaoRecebidos, [false, true]);
    });

    testWidgets('permissão negada permanente: "Usar minha localização" abre as '
        'configurações sem diálogo', (tester) async {
      final env = await _pumpMap(
        tester,
        leitura: const LocationPermissaoNegadaPermanente(),
      );

      expect(find.byType(MapNoLocationView), findsOneWidget);
      await tester.tap(find.byKey(MapNoLocationView.usarMinhaLocalizacaoKey));
      await tester.pumpAndSettle();

      expect(env.location.aberturasDeConfiguracoes, 1);
      expect(env.location.pedidosDePermissaoRecebidos, [false]);
    });

    testWidgets('serviço desligado: linha do motivo e "Usar minha '
        'localização" abre as configurações', (tester) async {
      final env = await _pumpMap(
        tester,
        leitura: const LocationServicoDesligado(),
      );

      expect(
        find.text(
          MapLocationTexts.mensagem(MapMotivoSemLocalizacao.servicoDesligado)!,
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(MapNoLocationView.usarMinhaLocalizacaoKey));
      await tester.pumpAndSettle();

      expect(env.location.aberturasDeConfiguracoes, 1);
    });

    testWidgets('indisponível: linha do motivo; "Usar minha localização" '
        'assina de novo e mostra "Tentando…" localmente', (tester) async {
      final env = await _pumpMap(tester, leitura: const LocationIndisponivel());
      expect(env.location.pedidosDePermissaoRecebidos, [false]);
      expect(
        find.text(
          MapLocationTexts.mensagem(MapMotivoSemLocalizacao.indisponivel)!,
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(MapNoLocationView.usarMinhaLocalizacaoKey));
      await tester.pump();

      expect(env.location.pedidosDePermissaoRecebidos, [false, false]);
      expect(find.text(MapLocationTexts.tentando), findsOneWidget);
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(MapNoLocationView.usarMinhaLocalizacaoKey),
            )
            .onPressed,
        isNull,
      );

      await tester.pump(MapPage.feedbackTentarDeNovo);
      await tester.pumpAndSettle();
      expect(find.text(MapLocationTexts.usarMinhaLocalizacao), findsOneWidget);
      expect(find.text(MapLocationTexts.tentando), findsNothing);
    });

    testWidgets('"Ver no mapa" sem localização abre o mapa no lugar da demanda '
        'e a ficha dela (AC-10)', (tester) async {
      final repository = _SwitchableRepository();
      final env = await _pumpMap(
        tester,
        repository: repository,
        leitura: const LocationPermissaoNegada(),
      );
      final alvo = kFixturesDemandas.firstWhere(
        (d) => d.status == StatusDemanda.aberta,
      );

      await env.container
          .read(nearbyDemandsControllerProvider.notifier)
          .mostrarDemanda(alvo.id);
      await tester.pumpAndSettle();

      final origem = env.container.read(mapOriginControllerProvider);
      expect(origem, isA<MapNoLugar>());
      expect((origem as MapNoLugar).centro, alvo.posicaoMapa);
      expect(repository.centros, [alvo.posicaoMapa]);
      expect(find.byType(MapNoLocationView), findsNothing);
      expect(find.byType(DemandSheet), findsOneWidget);
      final estado =
          env.container.read(nearbyDemandsControllerProvider).value!
              as NearbyDemandsSuccess;
      expect(estado.selectedId, alvo.id);
    });

    testWidgets('"Ver no mapa" de demanda inexistente sem localização mantém '
        'a m13', (tester) async {
      final env = await _pumpMap(
        tester,
        repository: _SwitchableRepository(),
        leitura: const LocationPermissaoNegada(),
      );

      await env.container
          .read(nearbyDemandsControllerProvider.notifier)
          .mostrarDemanda('nao-existe');
      await tester.pumpAndSettle();

      expect(find.byType(MapNoLocationView), findsOneWidget);
      expect(
        env.container.read(mapOriginControllerProvider),
        isA<MapSemLocalizacao>(),
      );
    });

    for (final escala in [1.0, 2.0]) {
      testWidgets('m13 em 360x640 com texto $escala x: sem overflow', (
        tester,
      ) async {
        await _pumpMap(
          tester,
          leitura: const LocationServicoDesligado(),
          screen: kSmallPhoneScreen,
          textScale: escala,
        );

        expect(tester.takeException(), isNull);
        expect(find.byType(MapNoLocationView), findsOneWidget);
      });
    }

    testWidgets('a posição que chega depois troca "Sem localização" pelo '
        'usuário e carrega as demandas uma vez (AC-9)', (tester) async {
      final repository = _SwitchableRepository();
      final env = await _pumpMap(
        tester,
        repository: repository,
        leitura: const LocationPermissaoNegada(),
      );
      expect(repository.centros, isEmpty);

      env.location.emitir(_longe);
      await tester.pumpAndSettle();

      expect(find.text(MapLocationTexts.semLocalizacaoTitulo), findsNothing);
      expect(repository.centros, [_longe.coordenada]);
      expect(
        tester
            .getRect(find.byType(FlutterMap))
            .contains(_pontaNaTela(tester, _longe.coordenada)),
        isTrue,
      );
      expect(_camera(tester).zoom, ReparaMapView.zoomInicial);
    });

    testWidgets('"Centralizar" até 1000 m da origem não recarrega as demandas '
        '(AC-3)', (tester) async {
      final repository = _SwitchableRepository();
      final env = await _pumpMap(tester, repository: repository, leitura: null);
      env.location.emitir(kLeituraDeTeste);
      await tester.pumpAndSettle();
      expect(repository.centros, hasLength(1));

      await tester.tap(find.byTooltip('Centralizar na minha localização'));
      await tester.pump(const Duration(milliseconds: 1));
      env.location.emitir(_pertoDoCentro);
      await tester.pumpAndSettle();

      expect(env.location.pedidosDePermissaoRecebidos, [false, false]);
      expect(repository.centros, hasLength(1));
    });

    testWidgets('"Centralizar" a mais de 1000 m muda a origem e recarrega as '
        'demandas (AC-3)', (tester) async {
      final repository = _SwitchableRepository();
      final env = await _pumpMap(tester, repository: repository, leitura: null);
      env.location.emitir(kLeituraDeTeste);
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Centralizar na minha localização'));
      await tester.pump(const Duration(milliseconds: 1));
      env.location.emitir(_longe);
      await tester.pumpAndSettle();

      expect(repository.centros, [kFixturesCentro, _longe.coordenada]);
    });

    testWidgets('fechar o mapa (dispose) encerra a leitura (AC-12)', (
      tester,
    ) async {
      final env = await _pumpMap(tester, leitura: null);
      expect(env.location.temOuvinte, isTrue);

      await _descartarPagina(tester, env);

      expect(env.location.temOuvinte, isFalse);
    });

    testWidgets('descartar a página cancela os avisos pendentes', (
      tester,
    ) async {
      final env = await _pumpMap(tester, leitura: const LocationIndisponivel());
      await tester.tap(find.byKey(MapNoLocationView.usarMinhaLocalizacaoKey));
      await tester.pump();
      expect(find.text(MapLocationTexts.tentando), findsOneWidget);

      await _descartarPagina(tester, env);

      expect(tester.takeException(), isNull);
    });

    testWidgets('nenhum cliente HTTP é criado: só tiles falsos (AC-20)', (
      tester,
    ) async {
      await HttpOverrides.runZoned(() async {
        final env = await _pumpMap(tester);
        await tester.tap(find.byTooltip('Aproximar'));
        await tester.pumpAndSettle();

        expect(env.tilesPedidos(), greaterThan(0));
        expect(tester.takeException(), isNull);
      }, createHttpClient: (_) => throw StateError('requisição de rede'));
    });
  });

  group('fluxo de registro e a leitura do mapa (Security M2)', () {
    Future<void> abrirEVoltar(WidgetTester tester) async {
      await tester.tap(find.byKey(MapPage.registerCtaKey));
      await tester.pumpAndSettle();
      expect(find.text('Nova ocorrência'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.text('Nova ocorrência'), findsNothing);
    }

    testWidgets('"Registrar" durante o aguardo para a leitura e a volta a '
        'retoma', (tester) async {
      final env = await _pumpMap(tester, leitura: null);
      expect(env.location.ouvintesAtivos, 1);

      await tester.tap(find.byKey(MapPage.registerCtaKey));
      await tester.pumpAndSettle();
      expect(env.location.ouvintesAtivos, 0);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(env.location.ouvintesAtivos, 1);
      expect(env.location.pedidosDePermissaoRecebidos, [false, false]);
      expect(find.text(MapLocationTexts.aguardando), findsOneWidget);
      env.location.emitir(kLeituraDeTeste);
      await tester.pumpAndSettle();
      expect(find.text(MapLocationTexts.aguardando), findsNothing);
      expect(find.byType(FlutterMap), findsOneWidget);
    });

    testWidgets('a volta por go("/") também retoma a leitura', (tester) async {
      final env = await _pumpMap(tester, leitura: null);
      await tester.tap(find.byKey(MapPage.registerCtaKey));
      await tester.pumpAndSettle();
      expect(env.location.ouvintesAtivos, 0);

      GoRouter.of(tester.element(find.text('Nova ocorrência'))).go('/');
      await tester.pumpAndSettle();

      expect(env.location.ouvintesAtivos, 1);
    });

    testWidgets('quem disse "Agora não" continua sem leitura na volta', (
      tester,
    ) async {
      final env = await _pumpMap(
        tester,
        leitura: const LocationPermissaoNegada(),
      );
      env.container.read(mapOriginControllerProvider.notifier).recusar();
      await tester.pumpAndSettle();
      expect(env.location.ouvintesAtivos, 0);

      // A m13 não tem o CTA: o registro é aberto pela rota.
      GoRouter.of(tester.element(find.byType(MapNoLocationView)))
          .go(AppRoutes.reportCapture);
      await tester.pumpAndSettle();
      expect(find.text('Nova ocorrência'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.text('Nova ocorrência'), findsNothing);

      expect(env.location.ouvintesAtivos, 0);
      expect(env.location.pedidosDePermissaoRecebidos, [false]);
    });

    testWidgets('com o usuário já posicionado não assina de novo na volta', (
      tester,
    ) async {
      final env = await _pumpMap(tester);

      await abrirEVoltar(tester);

      expect(env.location.ouvintesAtivos, 0);
      expect(env.location.pedidosDePermissaoRecebidos, [false]);
    });
  });

  group('seleção de pinos e câmera (AC-18)', () {
    testWidgets('tocar um pino seleciona a demanda e leva a câmera até ele', (
      tester,
    ) async {
      final env = await _pumpMap(tester);
      final livres = _pinosLivres(tester);
      expect(livres, isNotEmpty);
      final id = livres.first.id;

      await tester.tapAt(tester.getRect(livres.first.finder).center);
      await tester.pumpAndSettle();

      final estado =
          env.container.read(nearbyDemandsControllerProvider).value!
              as NearbyDemandsSuccess;
      expect(estado.selectedId, id);
      expect(tester.widget<DemandMarker>(pinoDaDemanda(id)).selected, isTrue);
    });

    testWidgets('"Ver no mapa" (seleção de fora) leva a câmera até o pino', (
      tester,
    ) async {
      final env = await _pumpMap(tester);
      final alvo = _visiveis(env.container).last;

      env.container
          .read(nearbyDemandsControllerProvider.notifier)
          .selectDemanda(alvo.id);
      await tester.pumpAndSettle();

      final pino = pinoDaDemanda(alvo.id);
      expect(pino, findsOneWidget);
      final rect = tester.getRect(pino);
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(kPhoneScreen.height));
    });

    testWidgets('a atualização depois de um envio (mesma seleção) não puxa a '
        'câmera de volta ao pino', (tester) async {
      final env = await _pumpMap(
        tester,
        repository: _ProcessadoRepository(),
        overridesExtras: [esperarProvider.overrideWithValue((_) async {})],
      );
      final alvo = _visiveis(env.container).first;
      _selecionar(env, alvo.id);
      await tester.pumpAndSettle();
      final focado = _camera(tester).center;

      // O usuário arrasta o mapa para longe do pino.
      final controle = tester
          .widget<FlutterMap>(find.byType(FlutterMap))
          .mapController!;
      controle.move(
        controle.camera.screenOffsetToLatLng(const Offset(40, 40)),
        controle.camera.zoom,
      );
      await tester.pumpAndSettle();
      final arrastado = _camera(tester).center;
      expect(arrastado, isNot(focado));

      await env.container
          .read(nearbyDemandsControllerProvider.notifier)
          .acompanharEnvio(
            codigo: '0000003V',
            status: StatusOcorrencia.recebida,
          );
      await tester.pumpAndSettle();

      expect(_selecionadaNoControle(env), alvo.id);
      expect(_camera(tester).center, arrastado);
    });

    testWidgets('cada pino é desenhado com a ponta na coordenada (AC-16)', (
      tester,
    ) async {
      final env = await _pumpMap(tester);

      final pinos = pinosNoMapa(tester);
      expect(pinos, isNotEmpty);
      final demandas = {for (final d in _visiveis(env.container)) d.id: d};
      for (final pino in pinos) {
        final ponta = tester.getRect(pino.finder).bottomCenter;
        final esperada = _pontaNaTela(tester, demandas[pino.id]!.posicaoMapa);
        expect(
          (ponta - esperada).distance,
          lessThanOrEqualTo(1.0),
          reason: pino.id,
        );
      }
    });
  });

  group('"Ver no mapa" com filtro e semântica sob a ficha (M1, M2)', () {
    testWidgets('selecionar uma demanda fora do filtro ativo volta o filtro '
        'para "Todas" e o pino aparece e é focado', (tester) async {
      final env = await _pumpFixas(tester);
      final alvo = _fixa('d-001');
      final outra = kFixturesCategorias.firstWhere(
        (c) => c.id != alvo.categoria.id,
      );
      await _tocarChip(tester, outra.id);
      expect(pinoDaDemanda(alvo.id), findsNothing);

      _selecionar(env, alvo.id);
      await tester.pumpAndSettle();

      expect(_chipSelecionado(tester, CategoryFilterChips.todasKey), isTrue);
      expect(_visiveis(env.container), contains(alvo));
      expect(_selecionadaNoControle(env), alvo.id);
      expect(find.byType(DemandSheet), findsOneWidget);
      expect(pinoDaDemanda(alvo.id), findsOneWidget);
      _expectPinoAcimaDaFicha(tester, alvo.id, kPhoneScreen);
    });

    testWidgets('selecionar um id desconhecido não abre ficha nem deixa '
        'seleção pendurada', (tester) async {
      final env = await _pumpFixas(tester);

      _selecionar(env, 'nao-existe');
      await tester.pumpAndSettle();

      expect(find.byType(DemandSheet), findsNothing);
      expect(_selecionadaNoControle(env), isNull);
      expect(find.byKey(MapPage.registerCtaKey), findsOneWidget);
    });

    testWidgets('com a ficha aberta, chips, controles do mapa e pinos saem da '
        'semântica; fechada, voltam', (tester) async {
      final handle = tester.ensureSemantics();
      final env = await _pumpFixas(tester);
      final ocultaveis = [
        'Todas',
        ReparaMapView.rotuloAproximar,
        ReparaMapView.rotuloCentralizar,
        MapPage.ctaLabel,
      ];
      for (final r in ocultaveis) {
        expect(_naSemantica(tester, r), isTrue, reason: r);
      }

      _selecionar(env, 'd-001');
      await tester.pumpAndSettle();
      expect(find.byType(DemandSheet), findsOneWidget);

      for (final r in ocultaveis) {
        expect(_naSemantica(tester, r), isFalse, reason: r);
      }
      // A própria ficha continua acessível.
      expect(_naSemantica(tester, 'Fechar'), isTrue);

      await tester.tap(find.byKey(DemandSheet.fecharKey));
      await tester.pumpAndSettle();

      expect(find.byType(DemandSheet), findsNothing);
      for (final r in ocultaveis) {
        expect(_naSemantica(tester, r), isTrue, reason: r);
      }
      handle.dispose();
    });

    testWidgets('o modo lista também tira o que está sob ele da semântica', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pumpCluster(tester);
      expect(_naSemantica(tester, 'Todas'), isTrue);
      expect(_naSemantica(tester, ReparaMapView.rotuloAproximar), isTrue);

      await tester.tap(find.byType(ClusterMarker));
      await tester.pumpAndSettle();
      expect(find.byType(DemandListSheet), findsOneWidget);

      expect(_naSemantica(tester, 'Todas'), isFalse);
      expect(_naSemantica(tester, ReparaMapView.rotuloAproximar), isFalse);
      handle.dispose();
    });
  });

  group('ficha da demanda (AC-14)', () {
    testWidgets('tocar um pino abre a ficha da demanda, com véu e sem o CTA', (
      tester,
    ) async {
      final env = await _pumpFixas(tester);
      expect(find.byType(DemandSheet), findsNothing);
      final pino = _pinosLivres(tester).first;

      await tester.tapAt(tester.getRect(pino.finder).center);
      await tester.pumpAndSettle();

      final demanda = _fixa(pino.id);
      expect(find.byType(DemandSheet), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(DemandSheet),
          matching: find.text(demanda.categoria.nome),
        ),
        findsOneWidget,
      );
      expect(_selecionadaNoControle(env), pino.id);
      expect(find.byKey(MapPage.scrimKey), findsOneWidget);
      expect(find.byKey(MapPage.registerCtaKey), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('mostra relatos, dias, datas e protocolo da demanda', (
      tester,
    ) async {
      final env = await _pumpFixas(tester);

      // d-001: 4 relatos, 14 dias, EM_ANDAMENTO com protocolo.
      _selecionar(env, 'd-001');
      await tester.pumpAndSettle();

      final d = _fixa('d-001');
      Finder em(Key chave, String texto) =>
          find.descendant(of: find.byKey(chave), matching: find.text(texto));
      expect(em(DemandSheet.relatosKey, '4'), findsOneWidget);
      expect(em(DemandSheet.diasKey, '14 dias'), findsOneWidget);
      expect(
        em(DemandSheet.linhaDoTempoKey, formatarDiaMes(d.criadoEm)),
        findsOneWidget,
      );
      expect(
        em(
          DemandSheet.linhaDoTempoKey,
          formatarDiaMes(d.historico.last.alteradoEm),
        ),
        findsOneWidget,
      );
      expect(em(DemandSheet.protocoloKey, 'DEMO-2026-000101'), findsOneWidget);
    });

    testWidgets('demanda sem protocolo: "Ainda não emitido"', (tester) async {
      final env = await _pumpFixas(tester);

      // d-002: ABERTA, sem protocolo.
      _selecionar(env, 'd-002');
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(DemandSheet.protocoloKey),
          matching: find.text('Ainda não emitido'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a câmera deixa o pino selecionado visível acima da ficha', (
      tester,
    ) async {
      final env = await _pumpFixas(tester);
      final alvo = _visiveis(env.container).last;

      _selecionar(env, alvo.id);
      await tester.pumpAndSettle();

      _expectPinoAcimaDaFicha(tester, alvo.id, kPhoneScreen);
    });

    testWidgets('a atribuição fica acima da ficha', (tester) async {
      final env = await _pumpFixas(tester);

      _selecionar(env, 'd-001');
      await tester.pumpAndSettle();

      final ficha = _molduraDaFicha(tester);
      final atribuicao = tester.getRect(find.text(_atribuicao));
      expect(atribuicao.bottom, lessThanOrEqualTo(ficha.top));
    });

    testWidgets('a seleção vem de fora (Ver no mapa): a ficha abre igual', (
      tester,
    ) async {
      final env = await _pumpFixas(tester);

      _selecionar(env, 'd-004');
      await tester.pumpAndSettle();

      expect(find.byType(DemandSheet), findsOneWidget);
      expect(find.byKey(MapPage.scrimKey), findsOneWidget);
    });

    testWidgets('trocar a seleção troca o conteúdo da ficha', (tester) async {
      final env = await _pumpFixas(tester);

      _selecionar(env, 'd-001');
      await tester.pumpAndSettle();
      final primeira = _fixa('d-001').categoria.nome;
      expect(find.text(primeira), findsWidgets);

      _selecionar(env, 'd-003');
      await tester.pumpAndSettle();
      expect(find.byType(DemandSheet), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(DemandSheet),
          matching: find.text(_fixa('d-003').categoria.nome),
        ),
        findsOneWidget,
      );
    });
  });

  group('fechar a ficha, 4 jeitos (AC-15)', () {
    final jeitos = <String, Future<void> Function(WidgetTester)>{
      'botão Fechar': (tester) async {
        await tester.tap(find.byKey(DemandSheet.fecharKey));
      },
      'toque no véu': (tester) async {
        // Acima da ficha: o véu cobre a tela toda, a ficha só a base.
        await tester.tapAt(const Offset(195, 24));
      },
      'arrastar para baixo': (tester) async {
        await tester.drag(
          find.byKey(DemandSheet.arrastarKey),
          const Offset(0, 500),
        );
      },
      'voltar do sistema': (tester) async {
        await tester.binding.handlePopRoute();
      },
    };

    for (final jeito in jeitos.entries) {
      testWidgets('${jeito.key}: limpa a seleção e devolve o mapa', (
        tester,
      ) async {
        final env = await _pumpFixas(tester);
        final pino = _pinosLivres(tester).first;
        await tester.tapAt(tester.getRect(pino.finder).center);
        await tester.pumpAndSettle();
        expect(find.byType(DemandSheet), findsOneWidget);
        expect(_selecionadaNoControle(env), pino.id);

        await jeito.value(tester);
        await tester.pumpAndSettle();

        expect(find.byType(DemandSheet), findsNothing);
        expect(find.byKey(MapPage.scrimKey), findsNothing);
        expect(_selecionadaNoControle(env), isNull);
        expect(find.byType(MapPage), findsOneWidget);
        expect(find.byKey(MapPage.registerCtaKey), findsOneWidget);
        expect(
          tester.widget<DemandMarker>(pinoDaDemanda(pino.id)).selected,
          isFalse,
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('voltar do sistema fecha a ficha antes de sair da tela', (
      tester,
    ) async {
      final env = await _pumpFixas(tester);
      _selecionar(env, 'd-001');
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // A ficha fechou e a tela do mapa continua lá (não houve navegação).
      expect(find.byType(DemandSheet), findsNothing);
      expect(find.byType(MapPage), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
    });

    testWidgets('fechar mantém o filtro de categoria e os dados', (
      tester,
    ) async {
      final env = await _pumpFixas(tester);
      await _tocarChip(tester, kFixturesCategorias.first.id);
      final visiveisAntes = _visiveis(env.container).map((d) => d.id).toList();
      _selecionar(env, visiveisAntes.first);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(DemandSheet.fecharKey));
      await tester.pumpAndSettle();

      final estado =
          env.container.read(nearbyDemandsControllerProvider).value!
              as NearbyDemandsSuccess;
      expect(estado.categoriaFiltroId, kFixturesCategorias.first.id);
      expect(estado.visiveis.map((d) => d.id).toList(), visiveisAntes);
    });
  });

  group('"Também vi este problema"', () {
    testWidgets('abre a captura como o CTA: descarta rascunho e suspende o '
        'GPS', (tester) async {
      final env = await _pumpFixas(tester);
      env.container.read(reportDraftControllerProvider.notifier)
        ..adicionarFoto(jpegParaTestes())
        ..definirCategoria(kFixturesCategorias.first)
        ..definirDescricao('relato velho');
      _selecionar(env, 'd-001');
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(DemandSheet.tambemViKey));
      await tester.tap(find.byKey(DemandSheet.tambemViKey));
      await tester.pumpAndSettle();

      expect(find.text('Nova ocorrência'), findsOneWidget);
      expect(
        env.container.read(reportDraftControllerProvider),
        const ReportDraftState(),
      );
      expect(
        env.container.read(reportSubmissionControllerProvider),
        isA<EnvioOcioso>(),
      );
      expect(
        env.container.read(mapOriginControllerProvider.notifier).emRegistro,
        isTrue,
      );
      // A seleção não fica presa: ao voltar o mapa está limpo.
      expect(_selecionadaNoControle(env), isNull);
    });
  });

  group('modo lista do cluster (AC-7)', () {
    testWidgets('cluster que não se separa no zoom máximo, com mais de 8 '
        'membros, abre a lista com os membros (AC-14)', (tester) async {
      await _pumpCluster(tester);
      expect(find.byType(ClusterMarker), findsOneWidget);
      expect(find.byType(DemandListSheet), findsNothing);

      await tester.tap(find.byType(ClusterMarker));
      await tester.pumpAndSettle();

      expect(find.byType(DemandListSheet), findsOneWidget);
      expect(find.byType(DemandSheet), findsNothing);
      expect(find.byType(FanOverlay), findsNothing);
      expect(find.text('$_naLista demandas nesta região'), findsOneWidget);
      for (final id in _idsDoCluster().take(2)) {
        expect(find.byKey(DemandListSheet.itemKey(id)), findsOneWidget);
      }
      expect(find.byKey(MapPage.scrimKey), findsOneWidget);
      expect(find.byKey(MapPage.registerCtaKey), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tocar num item abre a ficha dele e seleciona a demanda', (
      tester,
    ) async {
      final env = await _pumpCluster(tester);
      await tester.tap(find.byType(ClusterMarker));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(DemandListSheet.itemKey('c-2')));
      await tester.pumpAndSettle();

      expect(find.byType(DemandListSheet), findsNothing);
      expect(find.byType(DemandSheet), findsOneWidget);
      expect(_selecionadaNoControle(env), 'c-2');
      expect(
        tester.widget<DemandSheet>(find.byType(DemandSheet)).demanda.id,
        'c-2',
      );
    });

    final jeitos = <String, Future<void> Function(WidgetTester)>{
      'botão': (t) => t.tap(find.byKey(DemandListSheet.fecharKey)),
      'véu': (t) => t.tapAt(const Offset(195, 24)),
      'arrastar': (t) =>
          t.drag(find.byKey(DemandListSheet.arrastarKey), const Offset(0, 500)),
      'voltar do sistema': (t) => t.binding.handlePopRoute(),
    };
    for (final jeito in jeitos.entries) {
      testWidgets('fechar a lista (${jeito.key}) devolve o mapa', (
        tester,
      ) async {
        await _pumpCluster(tester);
        await tester.tap(find.byType(ClusterMarker));
        await tester.pumpAndSettle();
        expect(find.byType(DemandListSheet), findsOneWidget);

        await jeito.value(tester);
        await tester.pumpAndSettle();

        expect(find.byType(DemandListSheet), findsNothing);
        expect(find.byKey(MapPage.scrimKey), findsNothing);
        expect(find.byKey(MapPage.registerCtaKey), findsOneWidget);
        expect(find.byType(ClusterMarker), findsOneWidget);
      });
    }

    testWidgets('trocar o filtro fecha a lista e ela não volta ao limpar o '
        'filtro (L6)', (tester) async {
      final env = await _pumpCluster(tester);
      await tester.tap(find.byType(ClusterMarker));
      await tester.pumpAndSettle();
      expect(find.byType(DemandListSheet), findsOneWidget);
      final controller = env.container.read(
        nearbyDemandsControllerProvider.notifier,
      );

      controller.selecionarCategoria(kFixturesCategorias[0].id);
      await tester.pumpAndSettle();
      expect(find.byType(DemandListSheet), findsNothing);

      controller.selecionarCategoria(null);
      await tester.pumpAndSettle();
      expect(find.byType(DemandListSheet), findsNothing);
      expect(find.byKey(MapPage.scrimKey), findsNothing);
      expect(find.byKey(MapPage.registerCtaKey), findsOneWidget);
    });

    testWidgets('recarregar as demandas fecha a lista e ela não volta com os '
        'dados novos (L6)', (tester) async {
      final env = await _pumpCluster(tester);
      await tester.tap(find.byType(ClusterMarker));
      await tester.pumpAndSettle();
      expect(find.byType(DemandListSheet), findsOneWidget);

      unawaited(
        env.container.read(nearbyDemandsControllerProvider.notifier).reload(),
      );
      await tester.pumpAndSettle();

      expect(find.byType(DemandListSheet), findsNothing);
      expect(find.byType(ClusterMarker), findsOneWidget);
    });

    testWidgets('fechar a ficha aberta pela lista não volta à lista', (
      tester,
    ) async {
      await _pumpCluster(tester);
      await tester.tap(find.byType(ClusterMarker));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(DemandListSheet.itemKey('c-1')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(DemandSheet.fecharKey));
      await tester.pumpAndSettle();

      expect(find.byType(DemandSheet), findsNothing);
      expect(find.byType(DemandListSheet), findsNothing);
    });
  });

  group('leque (AC-14, AC-15, AC-17)', () {
    Future<_Env> abrirLeque(
      WidgetTester tester, {
      Size screen = kPhoneScreen,
      double textScale = 1.0,
    }) async {
      final env = await _pumpCluster(
        tester,
        quantidade: _noLeque,
        screen: screen,
        textScale: textScale,
      );
      expect(find.byType(ClusterMarker), findsOneWidget);
      await tester.tap(find.byType(ClusterMarker));
      await tester.pumpAndSettle();
      expect(find.byType(FanOverlay), findsOneWidget);
      return env;
    }

    void expectLequeFechado(WidgetTester tester) {
      expect(find.byType(FanOverlay), findsNothing);
      expect(find.byKey(ReparaMapView.lequeVeuKey), findsNothing);
      expect(find.text(MapPage.lequeAjuda), findsNothing);
      expect(find.byKey(MapPage.registerCtaKey), findsOneWidget);
      expect(find.byTooltip(ReparaMapView.rotuloAproximar), findsOneWidget);
    }

    /// Ponto do véu longe do leque: logo abaixo dos chips, na esquerda.
    Offset pontoDoVeu(WidgetTester tester) => Offset(
      12,
      tester.getRect(find.byType(CategoryFilterChips)).bottom + 24,
    );

    testWidgets('cluster inseparável com até 8 membros: rótulo "no mesmo '
        'ponto ... Abrir" e o toque abre o leque (AC-13, AC-14)', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pumpCluster(tester, quantidade: _noLeque);
      expect(
        find.bySemanticsLabel(
          RegExp(r'^3 demandas no mesmo ponto: .+\. Abrir$'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byType(ClusterMarker));
      await tester.pumpAndSettle();

      expect(find.byType(FanOverlay), findsOneWidget);
      expect(find.byType(DemandListSheet), findsNothing);
      expect(find.byType(DemandSheet), findsNothing);
      handle.dispose();
    });

    testWidgets('leque aberto: véu, pílulas, botão central, cartão no lugar '
        'do CTA, demais marcadores apagados e atribuição visível (AC-15)', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await abrirLeque(tester);

      expect(find.byKey(ReparaMapView.lequeVeuKey), findsOneWidget);
      for (final id in _idsDoCluster(_noLeque)) {
        expect(find.byKey(FanOverlay.pilulaKey(id)), findsOneWidget);
      }
      // Pílula: "<Categoria>, N relato(s)" (c-2 tem 2 relatos).
      expect(
        find.bySemanticsLabel('${kFixturesCategorias[0].nome}, 1 relato'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('${kFixturesCategorias[1].nome}, 2 relatos'),
        findsOneWidget,
      );
      // Botão central: 40 dp desenhados, alvo de 48 dp.
      expect(find.bySemanticsLabel(FanOverlay.rotuloFechar), findsOneWidget);
      final alvo = tester.getSize(find.byKey(FanOverlay.fecharKey));
      expect(alvo.width, greaterThanOrEqualTo(48));
      expect(alvo.height, greaterThanOrEqualTo(48));
      // Cartão no lugar do CTA.
      expect(find.text(MapPage.lequeTitulo(_noLeque)), findsOneWidget);
      expect(find.text(MapPage.lequeAjuda), findsOneWidget);
      expect(find.byKey(MapPage.lequeFecharKey), findsOneWidget);
      expect(find.byKey(MapPage.registerCtaKey), findsNothing);
      // Controles do mapa ocultos; marcadores apagados e sem toque.
      expect(find.byTooltip(ReparaMapView.rotuloAproximar), findsNothing);
      final apagado = tester.widget<Opacity>(
        find
            .ancestor(
              of: find.byType(ClusterMarker),
              matching: find.byType(Opacity),
            )
            .first,
      );
      expect(apagado.opacity, ReparaMapView.opacidadeSobLeque);
      expect(
        tester
            .widgetList<IgnorePointer>(
              find.ancestor(
                of: find.byType(ClusterMarker),
                matching: find.byType(IgnorePointer),
              ),
            )
            .any((w) => w.ignoring),
        isTrue,
      );
      // Atribuição inteira acima do cartão.
      final atribuicao = tester.getRect(find.text(_atribuicao));
      final cartao = tester.getRect(
        find
            .ancestor(
              of: find.text(MapPage.lequeAjuda),
              matching: find.byType(MapFloatingCard),
            )
            .first,
      );
      expect(atribuicao.bottom, lessThanOrEqualTo(cartao.top));
      expect(atribuicao.top, greaterThanOrEqualTo(0));
      expect(tester.takeException(), isNull);
      handle.dispose();
    });

    testWidgets('tocar uma pílula fecha o leque e abre a ficha dela (AC-17)', (
      tester,
    ) async {
      final env = await abrirLeque(tester);

      await tester.tap(find.byKey(FanOverlay.pilulaKey('c-2')));
      await tester.pumpAndSettle();

      expect(find.byType(FanOverlay), findsNothing);
      expect(find.byType(DemandSheet), findsOneWidget);
      expect(_selecionadaNoControle(env), 'c-2');
      expect(find.text(MapPage.lequeAjuda), findsNothing);
    });

    final jeitos = <String, Future<void> Function(WidgetTester, _Env)>{
      'botão central': (t, _) => t.tap(find.byKey(FanOverlay.fecharKey)),
      '"Fechar" do cartão': (t, _) => t.tap(find.byKey(MapPage.lequeFecharKey)),
      'toque no véu': (t, _) => t.tapAt(pontoDoVeu(t)),
      'voltar do sistema': (t, _) => t.binding.handlePopRoute(),
      'gesto que move a câmera': (t, _) =>
          t.dragFrom(pontoDoVeu(t), const Offset(40, 60)),
      'troca de filtro': (t, env) async => env.container
          .read(nearbyDemandsControllerProvider.notifier)
          .selecionarCategoria(kFixturesCategorias[0].id),
      'troca de aba': (t, _) async {
        await t.tap(find.text('Meus protocolos'));
        await t.pumpAndSettle();
        await t.tap(find.widgetWithText(NavigationDestination, 'Mapa'));
      },
    };
    for (final jeito in jeitos.entries) {
      testWidgets('fecha por ${jeito.key} (AC-17)', (tester) async {
        final env = await abrirLeque(tester);

        await jeito.value(tester, env);
        // O toque que passa ao mapa deixa o timer do duplo toque (250 ms).
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();

        expectLequeFechado(tester);
        expect(find.byType(DemandListSheet), findsNothing);
        expect(find.byType(DemandSheet), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('recarga em que um membro some fecha o leque; recarga com os '
        'mesmos membros não (AC-17)', (tester) async {
      final repo = _DemandasEmCluster(_noLeque);
      final env = await _pumpMap(
        tester,
        repository: repo,
        overridesExtras: [
          mapClockProvider.overrideWithValue(() => kFixturesReferencia),
        ],
      );
      await tester.tap(find.byType(ClusterMarker));
      await tester.pumpAndSettle();
      expect(find.byType(FanOverlay), findsOneWidget);
      final controller = env.container.read(
        nearbyDemandsControllerProvider.notifier,
      );

      unawaited(controller.reload());
      await tester.pumpAndSettle();
      expect(find.byType(FanOverlay), findsOneWidget);

      repo.quantidade = _noLeque - 1;
      unawaited(controller.reload());
      await tester.pumpAndSettle();
      expect(find.byType(FanOverlay), findsNothing);
      expect(find.text(MapPage.lequeAjuda), findsNothing);
      expect(find.byKey(MapPage.registerCtaKey), findsOneWidget);
    });

    testWidgets('uma seleção vinda de fora ("Ver no mapa") fecha o leque', (
      tester,
    ) async {
      final env = await abrirLeque(tester);

      _selecionar(env, 'c-3');
      await tester.pumpAndSettle();

      expect(find.byType(FanOverlay), findsNothing);
      expect(find.byType(DemandSheet), findsOneWidget);
      expect(find.text(MapPage.lequeAjuda), findsNothing);
    });

    testWidgets('voltar do sistema com o leque aberto não sai da tela', (
      tester,
    ) async {
      await abrirLeque(tester);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byType(MapPage), findsOneWidget);
      expectLequeFechado(tester);
    });

    testWidgets('sem disableAnimations as pílulas saem do centro em 200 ms', (
      tester,
    ) async {
      await _pumpCluster(tester, quantidade: _noLeque);
      await tester.tap(find.byType(ClusterMarker));
      await tester.pump();
      final centro = tester.getCenter(find.byKey(FanOverlay.fecharKey));
      final inicio = tester.getCenter(find.byKey(FanOverlay.pilulaKey('c-1')));
      expect((inicio - centro).distance, lessThan(1));

      await tester.pump(FanOverlay.duracao);
      final fim = tester.getCenter(find.byKey(FanOverlay.pilulaKey('c-1')));
      expect((fim - centro).distance, greaterThanOrEqualTo(94));
      await tester.pumpAndSettle();
      expect(tester.getCenter(find.byKey(FanOverlay.pilulaKey('c-1'))), fim);
    });

    testWidgets('com disableAnimations abre já aberto', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await _pumpCluster(tester, quantidade: _noLeque);
      await tester.tap(find.byType(ClusterMarker));
      await tester.pump();

      final centro = tester.getCenter(find.byKey(FanOverlay.fecharKey));
      final pilula = tester.getCenter(find.byKey(FanOverlay.pilulaKey('c-1')));
      expect((pilula - centro).distance, greaterThanOrEqualTo(94));
    });

    testWidgets('360x640 com texto x2.0: sem overflow, pílulas na tela e '
        'atribuição visível', (tester) async {
      await abrirLeque(tester, screen: kSmallPhoneScreen, textScale: 2.0);

      expect(tester.takeException(), isNull);
      for (final id in _idsDoCluster(_noLeque)) {
        final r = tester.getRect(find.byKey(FanOverlay.pilulaKey(id)));
        expect(r.left, greaterThanOrEqualTo(0));
        expect(r.right, lessThanOrEqualTo(kSmallPhoneScreen.width));
      }
      final atribuicao = tester.getRect(find.text(_atribuicao));
      expect(atribuicao.top, greaterThanOrEqualTo(0));
      expect(atribuicao.bottom, lessThanOrEqualTo(kSmallPhoneScreen.height));
    });
  });

  group('ficha em 360x640: sem overflow, pino e atribuição à vista', () {
    for (final escala in [1.3, 2.0]) {
      testWidgets('ficha com texto x$escala', (tester) async {
        final env = await _pumpFixas(
          tester,
          screen: kSmallPhoneScreen,
          textScale: escala,
        );
        final alvo = _visiveis(env.container).last;

        _selecionar(env, alvo.id);
        await tester.pumpAndSettle();

        expect(find.byType(DemandSheet), findsOneWidget);
        expect(tester.takeException(), isNull);
        final ficha = _molduraDaFicha(tester);
        expect(ficha.top, greaterThanOrEqualTo(0));
        expect(ficha.bottom, lessThanOrEqualTo(kSmallPhoneScreen.height));
        _expectPinoAcimaDaFicha(tester, alvo.id, kSmallPhoneScreen);
        final atribuicao = tester.getRect(find.text(_atribuicao));
        expect(atribuicao.bottom, lessThanOrEqualTo(ficha.top));

        // "Também vi" e a nota estão ao alcance da rolagem.
        await tester.ensureVisible(find.byKey(DemandSheet.tambemViKey));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final botao = tester.getSize(find.byKey(DemandSheet.tambemViKey));
        expect(botao.height, greaterThanOrEqualTo(48));
        final fechar = tester.getSize(find.byKey(DemandSheet.fecharKey));
        expect(fechar.width, greaterThanOrEqualTo(48));
        expect(fechar.height, greaterThanOrEqualTo(48));
      });
    }

    testWidgets('modo lista com texto x2.0', (tester) async {
      await _pumpCluster(tester, screen: kSmallPhoneScreen, textScale: 2.0);
      await tester.tap(find.byType(ClusterMarker));
      await tester.pumpAndSettle();

      expect(find.byType(DemandListSheet), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('360x640: atribuição, alvos e overflow (AC-13)', () {
    final estados = <String, LocationState?>{
      'aguardando': null,
      'usuário': kLeituraDeTeste,
      'permissão negada': const LocationPermissaoNegada(),
      'negada permanente': const LocationPermissaoNegadaPermanente(),
      'serviço desligado': const LocationServicoDesligado(),
      'indisponível': const LocationIndisponivel(),
    };

    for (final textScale in [1.3, 2.0]) {
      for (final estado in estados.entries) {
        testWidgets('${estado.key} com textScale $textScale: sem overflow e '
            'alvos de 48 dp', (tester) async {
          await _pumpMap(
            tester,
            screen: kSmallPhoneScreen,
            textScale: textScale,
            leitura: estado.value,
          );

          expect(tester.takeException(), isNull);
          _expectBotoesDe48(tester);
          final tela = Offset.zero & kSmallPhoneScreen;
          if (find.byType(MapNoLocationView).evaluate().isNotEmpty) {
            // M13: sem CTA; "Usar minha localização" alcançável pela rolagem.
            expect(find.byKey(MapPage.registerCtaKey), findsNothing);
            await tester.ensureVisible(
              find.byKey(MapNoLocationView.usarMinhaLocalizacaoKey),
            );
            await tester.pumpAndSettle();
            final acao = tester.getRect(
              find.byKey(MapNoLocationView.usarMinhaLocalizacaoKey),
            );
            expect(tela.contains(acao.topLeft), isTrue);
            expect(tela.contains(acao.bottomRight), isTrue);
            return;
          }
          final cta = tester.getRect(find.byKey(MapPage.registerCtaKey));
          expect(tela.contains(cta.topLeft), isTrue);
          expect(tela.contains(cta.bottomRight), isTrue);
        });
      }
    }

    for (final estado in estados.entries) {
      if (estado.key == 'aguardando') continue;
      // Sem localização o mapa (e a atribuição) não existe: a atribuição é
      // conferida com o mapa aberto num lugar escolhido, com cada motivo.
      final semLocalizacao = estado.key != 'usuário';
      testWidgets('${estado.key}${semLocalizacao ? ' (lugar escolhido)' : ''} '
          'com textScale 1.3: a atribuição fica inteira '
          'e não é coberta por CTA, chips, cartões nem controles', (
        tester,
      ) async {
        final env = await _pumpMap(
          tester,
          screen: kSmallPhoneScreen,
          textScale: 1.3,
          leitura: estado.value,
        );
        if (semLocalizacao) {
          env.container
              .read(mapOriginControllerProvider.notifier)
              .escolherLugar(kFixturesCentro);
          await tester.pumpAndSettle();
          expect(find.byType(ReparaMapView), findsOneWidget);
        }

        _expectAtribuicaoLivre(tester);
      });
    }

    testWidgets('erro das demandas com textScale 1.3: atribuição livre e '
        '"Tentar novamente" na tela', (tester) async {
      await _pumpMap(
        tester,
        repository: _SwitchableRepository(failing: true),
        screen: kSmallPhoneScreen,
        textScale: 1.3,
      );

      _expectAtribuicaoLivre(tester);
      final acao = tester.getRect(find.byKey(MapPage.retryKey));
      expect(
        (Offset.zero & kSmallPhoneScreen).contains(acao.bottomRight),
        isTrue,
      );
    });

    testWidgets('filtro sem resultado com textScale 1.3: atribuição livre', (
      tester,
    ) async {
      await _pumpMap(
        tester,
        repository: _SwitchableRepository(
          soCategoriaId: kFixturesCategorias.first.id,
        ),
        screen: kSmallPhoneScreen,
        textScale: 1.3,
      );
      await _tocarChip(tester, kFixturesCategorias.last.id);

      expect(find.byKey(MapPage.verTodasKey), findsOneWidget);
      _expectAtribuicaoLivre(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('erro e filtro vazio com textScale 2.0: sem overflow', (
      tester,
    ) async {
      await _pumpMap(
        tester,
        repository: _SwitchableRepository(failing: true),
        screen: kSmallPhoneScreen,
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
      _expectBotoesDe48(tester);
    });
  });
}

/// Algum nó da ÁRVORE de semântica (não só um widget `Semantics`) tem [rotulo]
/// no texto. Exige `ensureSemantics` ativo.
bool _naSemantica(WidgetTester tester, String rotulo) {
  var achou = false;
  void visitar(SemanticsNode no) {
    final dados = no.getSemanticsData();
    if (dados.label.contains(rotulo) || dados.tooltip.contains(rotulo)) {
      achou = true;
    }
    no.visitChildren((filho) {
      visitar(filho);
      return true;
    });
  }

  final dono = tester.renderObject(find.byType(MapPage)).owner!;
  visitar(dono.semanticsOwner!.rootSemanticsNode!);
  return achou;
}

/// Mapa com as fixtures (datas âncora fixas) e o relógio do mapa nelas, para os
/// dias da ficha serem determinísticos (d-001 tem 14 dias).
Future<_Env> _pumpFixas(
  WidgetTester tester, {
  Size screen = kPhoneScreen,
  double textScale = 1.0,
}) => _pumpMap(
  tester,
  repository: _SwitchableRepository(),
  screen: screen,
  textScale: textScale,
  overridesExtras: [
    mapClockProvider.overrideWithValue(() => kFixturesReferencia),
  ],
);

/// Fixture [id].
DemandaProxima _fixa(String id) =>
    kFixturesDemandas.firstWhere((d) => d.id == id);

/// Seleciona [id] como o "Ver no mapa" do acompanhamento faz.
void _selecionar(_Env env, String id) => env.container
    .read(nearbyDemandsControllerProvider.notifier)
    .selectDemanda(id);

/// Id selecionado no controller de demandas.
String? _selecionadaNoControle(_Env env) =>
    (env.container.read(nearbyDemandsControllerProvider).value!
            as NearbyDemandsSuccess)
        .selectedId;

/// Retângulo da moldura (a `Material`) da ficha ou da lista aberta.
Rect _molduraDaFicha(WidgetTester tester) {
  final ficha = find.byWidgetPredicate(
    (w) => w is DemandSheet || w is DemandListSheet,
  );
  return tester.getRect(
    find.descendant(of: ficha, matching: find.byType(Material)).first,
  );
}

/// O pino de [id] está inteiro entre os chips e o topo da ficha.
void _expectPinoAcimaDaFicha(WidgetTester tester, String id, Size tela) {
  final pino = tester.getRect(pinoDaDemanda(id));
  final ficha = _molduraDaFicha(tester);
  final chips = tester.getRect(find.byType(CategoryFilterChips));
  expect(pino.bottom, lessThanOrEqualTo(ficha.top), reason: 'ficha $ficha');
  expect(pino.top, greaterThanOrEqualTo(chips.bottom), reason: 'chips $chips');
  expect(pino.left, greaterThanOrEqualTo(0));
  expect(pino.right, lessThanOrEqualTo(tela.width));
}

/// Ids das [quantidade] demandas empilhadas no mesmo ponto por [_pumpCluster].
List<String> _idsDoCluster([int quantidade = _naLista]) => [
  for (var i = 1; i <= quantidade; i++) 'c-$i',
];

/// Membros de um cluster inseparável que abre a lista (acima do leque).
const _naLista = ReparaMapView.maximoNoLeque + 1;

/// Membros de um cluster inseparável que abre o leque.
const _noLeque = 3;

/// Repositório com [quantidade] demandas no MESMO ponto (centro do mapa):
/// formam um cluster que nenhum zoom separa.
class _DemandasEmCluster extends _SwitchableRepository {
  _DemandasEmCluster(this.quantidade);

  /// Quantas demandas a próxima busca devolve (a recarga pode tirar membros).
  int quantidade;

  @override
  Future<List<DemandaProxima>> demandasProximas({
    required Coordenada centro,
    double raioMetros = 2000,
  }) async => [
    for (var i = 0; i < quantidade; i++)
      DemandaProxima(
        id: _idsDoCluster(quantidade)[i],
        categoria: kFixturesCategorias[i % kFixturesCategorias.length],
        tituloExibicao: 'Demanda ${i + 1}',
        enderecoFormatado: 'Local de demonstração',
        relatos: i + 1,
        distanciaMetros: 0,
        status: i.isEven ? StatusDemanda.aberta : StatusDemanda.emAndamento,
        posicaoMapa: kFixturesCentro,
        criadoEm: kFixturesReferencia.subtract(Duration(days: i)),
        historico: historicoDemonstracao(
          i.isEven ? StatusDemanda.aberta : StatusDemanda.emAndamento,
          kFixturesReferencia.subtract(Duration(days: i)),
        ),
      ),
  ];
}

Future<_Env> _pumpCluster(
  WidgetTester tester, {
  Size screen = kPhoneScreen,
  double textScale = 1.0,
  int quantidade = _naLista,
}) => _pumpMap(
  tester,
  repository: _DemandasEmCluster(quantidade),
  screen: screen,
  textScale: textScale,
  overridesExtras: [
    mapClockProvider.overrideWithValue(() => kFixturesReferencia),
  ],
);

/// Rola a fileira até o chip da categoria [id] e o toca.
Future<void> _tocarChip(WidgetTester tester, int id) async {
  final chip = find.byKey(CategoryFilterChips.chaveDaCategoria(id));
  await tester.ensureVisible(chip);
  await tester.pumpAndSettle();
  await tester.tap(chip);
  await tester.pumpAndSettle();
}

/// Demandas visíveis (após o filtro) do controller.
List<DemandaProxima> _visiveis(ProviderContainer container) {
  final estado = container.read(nearbyDemandsControllerProvider).value;
  return (estado! as NearbyDemandsSuccess).visiveis;
}

/// Se o chip [chave] anuncia "selecionado" na árvore de semântica.
bool _chipSelecionado(WidgetTester tester, Key chave) {
  final handle = tester.ensureSemantics();
  final selecionado = tester
      .getSemantics(find.byKey(chave))
      .getSemanticsData()
      .flagsCollection
      .isSelected;
  handle.dispose();
  return selecionado == Tristate.isTrue;
}

/// Câmera do mapa da tela.
MapCamera _camera(WidgetTester tester) =>
    tester.widget<FlutterMap>(find.byType(FlutterMap)).mapController!.camera;

/// Ponta esperada, na tela, de um pino em [coordenada].
Offset _pontaNaTela(WidgetTester tester, Coordenada coordenada) =>
    tester.getTopLeft(find.byType(FlutterMap)) +
    _camera(tester).latLngToScreenOffset(coordenada.toLatLng());

/// Pinos inteiros na faixa livre (abaixo do topo, acima do CTA, fora dos
/// controles).
List<PinoNoMapa> _pinosLivres(WidgetTester tester) {
  final topo = tester.getRect(find.byType(CategoryFilterChips)).bottom;
  final cta = tester.getRect(find.byKey(MapPage.registerCtaKey));
  final largura = tester.view.physicalSize.width;
  return pinosNoMapa(tester).where((m) {
    final r = tester.getRect(m.finder);
    return r.top >= topo &&
        r.bottom <= cta.top &&
        r.right <= largura - 72 &&
        !r.overlaps(cta);
  }).toList();
}

void _expectAlvoMinimo(WidgetTester tester, Finder acao) {
  final botao = find.ancestor(
    of: acao,
    matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
  );
  final rect = tester.getRect(botao.evaluate().isEmpty ? acao : botao.first);
  expect(rect.width, greaterThanOrEqualTo(ReparaSizes.minTouchTarget));
  expect(rect.height, greaterThanOrEqualTo(ReparaSizes.minTouchTarget));
}

/// Todo botão de ação dos cartões tem pelo menos 48 dp.
void _expectBotoesDe48(WidgetTester tester) {
  for (final botao
      in find.byWidgetPredicate((w) => w is ButtonStyleButton).evaluate()) {
    final rect = tester.getRect(find.byElementPredicate((e) => e == botao));
    expect(rect.height, greaterThanOrEqualTo(48));
    expect(rect.width, greaterThanOrEqualTo(48));
  }
}

/// Parte do cartão [e] que aparece: a caixa dele recortada pela área rolável
/// que o contém.
Rect _parteVisivel(WidgetTester tester, Element e) {
  final caixa = tester.getRect(find.byElementPredicate((x) => x == e));
  final area = find.ancestor(
    of: find.byElementPredicate((x) => x == e),
    matching: find.byType(SingleChildScrollView),
  );
  return area.evaluate().isEmpty
      ? caixa
      : caixa.intersect(tester.getRect(area.first));
}

/// A atribuição está inteira na tela e nada a cobre: nem o CTA, nem os chips,
/// nem os cartões, nem os controles do mapa (AC-13).
void _expectAtribuicaoLivre(WidgetTester tester) {
  final tela = Offset.zero & kSmallPhoneScreen;
  final atribuicao = tester.getRect(find.text(_atribuicao));
  expect(tela.contains(atribuicao.topLeft), isTrue);
  expect(tela.contains(atribuicao.bottomRight), isTrue);

  final coberturas = <String, Rect>{
    'CTA': tester.getRect(find.byKey(MapPage.registerCtaKey)),
    'chips': tester.getRect(find.byType(CategoryFilterChips)),
    // Os cartões rolam dentro de uma área limitada: vale a parte visível.
    for (final (i, e) in find.byType(MapFloatingCard).evaluate().indexed)
      'cartão $i': _parteVisivel(tester, e),
    for (final dica in [
      'Aproximar',
      'Afastar',
      'Centralizar na minha localização',
      // Num lugar escolhido o botão de centralizar tem este rótulo (AC-8).
      MapLocationTexts.usarMinhaLocalizacao,
    ])
      if (find.byTooltip(dica).evaluate().isNotEmpty)
        dica: tester.getRect(find.byTooltip(dica)),
  };
  for (final c in coberturas.entries) {
    expect(
      c.value.overlaps(atribuicao),
      isFalse,
      reason: '${c.key}: ${c.value} x atribuição $atribuicao',
    );
  }
}

/// Troca a árvore por uma vazia (mesmo container): só o dispose da `MapPage`.
Future<void> _descartarPagina(WidgetTester tester, _Env env) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: env.container,
      child: const SizedBox(),
    ),
  );
  await tester.pump();
}

/// Ambiente de uma tela de mapa de teste.
class _Env {
  _Env({
    required this.container,
    required this.location,
    required this.tileProviders,
  });

  final ProviderContainer container;
  final FakeLocationService location;
  final List<FakeTileProvider> tileProviders;

  /// Quantos tiles o mapa pediu ao provedor falso.
  int tilesPedidos() => tileProviders.fold(0, (soma, p) => soma + p.pedidos);
}

/// Abre o app na tela do mapa com [repository] (padrão: mock de sucesso sem
/// latência), na [screen] e [textScale] dados. A localização é o
/// `FakeLocationService` que entrega [leitura] logo depois de
/// `LocationAdquirindo` (padrão: o usuário no centro das fixtures; `null` = o
/// fake nunca responde e o mapa fica em "Obtendo sua localização…").
///
/// [screen] é a área útil do mapa (sem a bottom nav do shell): a tela física
/// ganha [ReparaSizes.bottomNavHeight] a mais.
Future<_Env> _pumpMap(
  WidgetTester tester, {
  ReparaRepository? repository,
  Size screen = kPhoneScreen,
  double textScale = 1.0,
  bool settle = true,
  LocationState? leitura = kLeituraDeTeste,
  List<Override> overridesExtras = const <Override>[],
}) async {
  useTestScreen(
    tester,
    size: Size(screen.width, screen.height + ReparaSizes.bottomNavHeight),
    textScale: textScale,
  );

  final location = FakeLocationService(inicial: leitura);
  final tileProviders = <FakeTileProvider>[];
  final tiles = fakeTileSource(
    criarTileProvider: () {
      final provider = FakeTileProvider();
      tileProviders.add(provider);
      return provider;
    },
  );
  final container = ProviderContainer(
    overrides: [
      reparaRepositoryProvider.overrideWithValue(
        repository ??
            MockReparaRepository(
              scenario: MockScenario.success,
              defaultDelay: Duration.zero,
            ),
      ),
      mapTileSourceProvider.overrideWithValue(tiles),
      locationServiceProvider.overrideWithValue(location),
      ...overridesExtras,
    ],
  );
  addTearDown(() async {
    container.dispose();
    await location.fechar();
  });

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: buildAppRouter()),
    ),
  );
  if (settle) await tester.pumpAndSettle();
  return _Env(
    container: container,
    location: location,
    tileProviders: tileProviders,
  );
}
