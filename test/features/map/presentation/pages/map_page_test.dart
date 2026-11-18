// Widget tests for MapPage (screen 390 x 844 unless stated otherwise).
//
// Sem rede e sem plugin de localização (AC-20): tiles falsos e
// `FakeLocationService`. A posição do usuário padrão é o centro das fixtures
// (`kLeituraDeTeste`).
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:repara/app/router/app_router.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/core/widgets/app_error_view.dart';
import 'package:repara/core/widgets/app_skeleton.dart';
import 'package:repara/core/widgets/demo_badge.dart';
import 'package:repara/core/widgets/location_pill.dart';
import 'package:repara/core/widgets/primary_button.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/application/nearby_demands_controller.dart';
import 'package:repara/features/demands/application/nearby_demands_state.dart';
import 'package:repara/features/demands/data/mock/demo_layout.dart';
import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/data/mock/mock_scenario.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/demanda_semelhante.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/demands/domain/repositories/repara_repository.dart';
import 'package:repara/features/map/data/map_tile_source.dart';
import 'package:repara/features/map/presentation/latlng.dart';
import 'package:repara/features/map/presentation/pages/map_page.dart';
import 'package:repara/features/map/presentation/widgets/demand_card.dart';
import 'package:repara/features/map/presentation/widgets/map_header.dart';
import 'package:repara/features/map/presentation/widgets/map_marker.dart';
import 'package:repara/features/map/presentation/widgets/nearby_demands_sheet.dart';
import 'package:repara/features/map/presentation/widgets/repara_map_view.dart';
import 'package:repara/features/map/presentation/widgets/stylized_map.dart';
import 'package:repara/features/report/application/report_draft_state.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/application/report_submission_state.dart';
import 'package:repara/features/report/data/location_service.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';
import 'package:repara/features/tracking/domain/acompanhamento_demanda.dart';

import '../../../../helpers/fakes/fake_location_service.dart';
import '../../../../helpers/fakes/fake_tile_provider.dart';
import '../../../../helpers/map_overrides.dart';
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

void main() {
  testWidgets('renders map, header, location pill, CTA and sheet', (
    WidgetTester tester,
  ) async {
    await _pumpMap(tester);

    // Cabeçalho com wordmark "Repara".
    expect(find.text('Repara'), findsOneWidget);

    // Mapa de tiles reais (não o mapa estilizado) com a atribuição do OSM.
    expect(find.byType(ReparaMapView), findsOneWidget);
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.byType(StylizedMapCanvas), findsNothing);
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);

    // Pill com a posição do usuário, sem "Trocar" (AC-10).
    expect(find.text('Perto de você'), findsOneWidget);
    expect(find.text('Trocar'), findsNothing);
    expect(find.text('Região de demonstração · Porto Alegre'), findsNothing);

    // CTA "Registrar" (por chave, não por texto).
    expect(find.byKey(MapPage.registerCtaKey), findsOneWidget);
    expect(find.byType(PrimaryButton), findsOneWidget);

    // Bottom sheet com o selo de demonstração (AC-15).
    expect(find.text('12 demandas por perto'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(NearbyDemandsSheet),
        matching: find.byType(DemoBadge),
      ),
      findsOneWidget,
    );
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
      final env = await _pumpMap(
        tester,
        repository: MockReparaRepository(
          scenario: porSheet ? MockScenario.empty : MockScenario.success,
          defaultDelay: Duration.zero,
        ),
      );
      final container = env.container;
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

  testWidgets('os pinos das demandas são desenhados no mapa (os que cabem na '
      'tela)', (WidgetTester tester) async {
    await _pumpMap(tester);

    // O mapa só desenha os pinos dentro da área visível em zoom 16; a lista
    // do sheet tem todas.
    expect(find.byType(MapMarker), findsWidgets);
    expect(find.byType(MapMarker).evaluate().length, lessThanOrEqualTo(12));
    expect(find.byType(DemandCard, skipOffstage: false), findsNWidgets(12));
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
    expect(find.byType(MapMarker), findsWidgets);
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

  group('localização e origem do mapa', () {
    testWidgets('aguardando a primeira leitura: "Obtendo sua localização…", '
        'sheet em loading e nenhum tile pedido (AC-11)', (tester) async {
      final repository = _SwitchableRepository();
      final env = await _pumpMap(tester, repository: repository, leitura: null);

      expect(find.text('Obtendo sua localização…'), findsOneWidget);
      expect(find.byType(FlutterMap), findsNothing);
      expect(find.byType(ReparaMapView), findsNothing);
      expect(env.tilesPedidos(), 0);
      expect(find.byType(AppSkeleton), findsWidgets);
      expect(find.byType(MapMarker), findsNothing);
      expect(find.text('Localizando você…'), findsOneWidget);
      // O repositório não é chamado sem origem (e não há salto para Porto
      // Alegre).
      expect(repository.centros, isEmpty);
      expect(find.text('Região de demonstração · Porto Alegre'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('com a posição do usuário: mapa centrado na faixa visível, '
        'pill "Perto de você" e tiles pedidos (AC-1, AC-10)', (tester) async {
      final env = await _pumpMap(tester);

      expect(find.text('Perto de você'), findsOneWidget);
      expect(find.text('Obtendo sua localização…'), findsNothing);
      expect(env.tilesPedidos(), greaterThan(0));

      // A origem (o usuário) fica no centro da faixa visível: entre o fim do
      // pill e o topo do sheet colapsado + CTA.
      final mapa = tester.getRect(find.byType(FlutterMap));
      final real =
          mapa.topLeft +
          _camera(tester).latLngToScreenOffset(kFixturesCentro.toLatLng());
      expect((real - _centroDaFaixa(tester)).distance, lessThanOrEqualTo(1.5));
      expect(_camera(tester).zoom, ReparaMapView.zoomInicial);
    });

    testWidgets('o mapa ocupa a tela toda, atrás do cabeçalho e do pill, e o '
        'cabeçalho tem fundo para o contraste (H1)', (tester) async {
      await _pumpMap(tester);

      final mapa = tester.getRect(find.byType(FlutterMap));
      expect(mapa.top, 0);
      expect(mapa.left, 0);
      expect(mapa.width, kPhoneScreen.width);
      expect(mapa.height, kPhoneScreen.height);
      // Cabeçalho e pill desenhados sobre o mapa, não ao lado dele.
      final header = tester.getRect(find.byType(MapHeader));
      final pill = tester.getRect(find.byType(LocationPill));
      expect(header.top, 0);
      expect(mapa.overlaps(header), isTrue);
      expect(mapa.overlaps(pill), isTrue);
      // Degradê atrás do cabeçalho (o wordmark fica legível sobre os tiles).
      final fundo = find
          .ancestor(
            of: find.byType(MapHeader),
            matching: find.byWidgetPredicate(
              (w) =>
                  w is DecoratedBox &&
                  w.decoration is BoxDecoration &&
                  (w.decoration as BoxDecoration).gradient != null,
            ),
          )
          .evaluate();
      expect(fundo, hasLength(1));
    });

    testWidgets('a faixa visível desconta a altura medida de cabeçalho e pill: '
        'o pill de demonstração (mais alto) reenquadra o mapa sem animar', (
      tester,
    ) async {
      final env = await _pumpMap(
        tester,
        leitura: const LocationPermissaoNegada(),
      );

      final pill = tester.getRect(find.byType(LocationPill));
      // Pill de demonstração tem selo e ação abaixo do rótulo: mais alto que a
      // estimativa de uma linha usada antes da primeira medição.
      expect(pill.height, greaterThan(ReparaSizes.locationPillHeight));
      expect(
        (_pontaNaTela(tester, regiaoDemonstracao.centro) -
                _centroDaFaixa(tester))
            .distance,
        lessThanOrEqualTo(1.5),
      );

      // Chega a posição do usuário: pill de uma linha, faixa maior. A câmera
      // salta para a origem nova, de novo no centro da faixa.
      env.location.emitir(kLeituraDeTeste);
      await tester.pumpAndSettle();
      expect(
        (_pontaNaTela(tester, kFixturesCentro) - _centroDaFaixa(tester))
            .distance,
        lessThanOrEqualTo(1.5),
      );
    });

    testWidgets('ao abrir, a leitura não pede permissão (AC-7)', (
      tester,
    ) async {
      final env = await _pumpMap(tester);

      expect(env.location.pedidosDePermissaoRecebidos, [false]);
    });

    testWidgets('a primeira leitura encerra a assinatura (AC-12)', (
      tester,
    ) async {
      final env = await _pumpMap(tester);

      expect(env.location.temOuvinte, isFalse);
    });

    testWidgets('permissão negada: região de demonstração, cartão com o motivo '
        'e a permissão só pelo toque (AC-8, AC-10)', (tester) async {
      final env = await _pumpMap(
        tester,
        leitura: const LocationPermissaoNegada(),
      );

      expect(find.byType(ReparaMapView), findsOneWidget);
      expect(
        find.text(
          'Permita a localização para ver o mapa onde você está; só enquanto '
          'o app está aberto',
        ),
        findsOneWidget,
      );
      expect(find.text('Permitir localização'), findsOneWidget);
      expect(find.text('Agora não'), findsOneWidget);
      _expectAlvoMinimo(tester, find.text('Permitir localização'));
      _expectAlvoMinimo(tester, find.text('Agora não'));

      // Pill de demonstração com selo e a ação "Usar minha localização".
      expect(
        find.text('Região de demonstração · Porto Alegre'),
        findsOneWidget,
      );
      expect(find.text('Usar minha localização'), findsOneWidget);
      expect(find.text('Trocar'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(LocationPill),
          matching: find.byType(DemoBadge),
        ),
        findsOneWidget,
      );
      // Nenhum diálogo do SO: só leituras sem pedido de permissão.
      expect(env.location.pedidosDePermissaoRecebidos, [false]);

      await tester.tap(find.text('Permitir localização'));
      await tester.pumpAndSettle();

      expect(env.location.pedidosDePermissaoRecebidos, [false, true]);
    });

    testWidgets('permissão negada: as demandas vêm da região de demonstração '
        '(AC-10)', (tester) async {
      final repository = _SwitchableRepository();
      await _pumpMap(
        tester,
        repository: repository,
        leitura: const LocationPermissaoNegada(),
      );

      expect(repository.centros, [regiaoDemonstracao.centro]);
    });

    testWidgets('"Agora não" fecha o cartão e para a leitura; o pill continua '
        'oferecendo "Usar minha localização"', (tester) async {
      final env = await _pumpMap(
        tester,
        leitura: const LocationPermissaoNegada(),
      );

      await tester.tap(find.text('Agora não'));
      await tester.pumpAndSettle();

      expect(find.text('Permitir localização'), findsNothing);
      expect(find.text('Agora não'), findsNothing);
      expect(
        find.text('Região de demonstração · Porto Alegre'),
        findsOneWidget,
      );
      expect(env.location.temOuvinte, isFalse);
      expect(env.location.pedidosDePermissaoRecebidos, [false]);

      // O pill é o caminho de volta: pede a permissão por toque explícito.
      await tester.tap(find.text('Usar minha localização'));
      await tester.pumpAndSettle();
      expect(env.location.pedidosDePermissaoRecebidos, [false, true]);
    });

    testWidgets('permissão negada permanente: "Abrir configurações"', (
      tester,
    ) async {
      final env = await _pumpMap(
        tester,
        leitura: const LocationPermissaoNegadaPermanente(),
      );

      expect(
        find.textContaining('A permissão de localização está bloqueada'),
        findsOneWidget,
      );
      expect(find.text('Permitir localização'), findsNothing);
      expect(find.text('Agora não'), findsNothing);
      _expectAlvoMinimo(tester, find.text('Abrir configurações'));

      await tester.tap(find.text('Abrir configurações'));
      await tester.pumpAndSettle();

      expect(env.location.aberturasDeConfiguracoes, 1);
      expect(env.location.pedidosDePermissaoRecebidos, [false]);
    });

    testWidgets('serviço de localização desligado: "Ativar localização"', (
      tester,
    ) async {
      final env = await _pumpMap(
        tester,
        leitura: const LocationServicoDesligado(),
      );

      expect(
        find.textContaining('A localização do aparelho está desligada'),
        findsOneWidget,
      );
      _expectAlvoMinimo(tester, find.text('Ativar localização'));

      await tester.tap(find.text('Ativar localização'));
      await tester.pumpAndSettle();

      expect(env.location.aberturasDeConfiguracoes, 1);
    });

    testWidgets('localização indisponível: "Tentar de novo" assina de novo e '
        'mostra "Tentando…" localmente', (tester) async {
      final env = await _pumpMap(tester, leitura: const LocationIndisponivel());

      expect(
        find.text('Não foi possível obter sua localização agora'),
        findsOneWidget,
      );
      expect(env.location.pedidosDePermissaoRecebidos, [false]);

      await tester.tap(find.text('Tentar de novo'));
      await tester.pump();

      // Nova leitura, ainda sem pedir permissão, e feedback local.
      expect(env.location.pedidosDePermissaoRecebidos, [false, false]);
      expect(find.text('Tentando…'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Tentando…'),
            )
            .onPressed,
        isNull,
      );

      // Falhou de novo (o estado não mudou): o botão volta depois do prazo.
      await tester.pump(MapPage.feedbackTentarDeNovo);
      await tester.pumpAndSettle();
      expect(find.text('Tentar de novo'), findsOneWidget);
      expect(find.text('Tentando…'), findsNothing);
    });

    testWidgets('a posição que chega depois troca a demonstração pelo usuário, '
        'recentra e recarrega as demandas uma vez (AC-9)', (tester) async {
      final repository = _SwitchableRepository();
      final env = await _pumpMap(
        tester,
        repository: repository,
        leitura: const LocationPermissaoNegada(),
      );
      expect(repository.centros, [regiaoDemonstracao.centro]);
      expect(
        find.text('Região de demonstração · Porto Alegre'),
        findsOneWidget,
      );

      env.location.emitir(_longe);
      await tester.pumpAndSettle();

      expect(find.text('Perto de você'), findsOneWidget);
      expect(find.text('Permitir localização'), findsNothing);
      expect(repository.centros, [
        regiaoDemonstracao.centro,
        _longe.coordenada,
      ]);
      // A câmera está sobre o usuário (origem nova, zoom inicial).
      final ponta = _pontaNaTela(tester, _longe.coordenada);
      final mapa = tester.getRect(find.byType(FlutterMap));
      expect(mapa.contains(ponta), isTrue);
      expect(_camera(tester).zoom, ReparaMapView.zoomInicial);
    });

    testWidgets('"Centralizar" até 1000 m da origem não recarrega as demandas '
        '(AC-3)', (tester) async {
      final repository = _SwitchableRepository();
      final env = await _pumpMap(tester, repository: repository, leitura: null);
      env.location.emitir(kLeituraDeTeste);
      await tester.pumpAndSettle();
      expect(repository.centros, hasLength(1));

      await tester.tap(find.byTooltip('Centralizar no meu local'));
      await tester.pump(const Duration(milliseconds: 1));
      env.location.emitir(_pertoDoCentro);
      await tester.pumpAndSettle();

      // Nova leitura, sem diálogo de permissão.
      expect(env.location.pedidosDePermissaoRecebidos, [false, false]);
      expect(repository.centros, hasLength(1));
      expect(find.text('Perto de você'), findsOneWidget);
      // A câmera foi até a nova posição: ela está no centro da faixa visível.
      expect(
        (_pontaNaTela(tester, _pertoDoCentro.coordenada) -
                _centroDaFaixa(tester))
            .distance,
        lessThanOrEqualTo(1.5),
      );
    });

    testWidgets('"Centralizar" a mais de 1000 m muda a origem e recarrega as '
        'demandas (AC-3)', (tester) async {
      final repository = _SwitchableRepository();
      final env = await _pumpMap(tester, repository: repository, leitura: null);
      env.location.emitir(kLeituraDeTeste);
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Centralizar no meu local'));
      await tester.pump(const Duration(milliseconds: 1));
      env.location.emitir(_longe);
      await tester.pumpAndSettle();

      expect(repository.centros, [kFixturesCentro, _longe.coordenada]);
      expect(
        (_pontaNaTela(tester, _longe.coordenada) - _centroDaFaixa(tester))
            .distance,
        lessThanOrEqualTo(1.5),
      );
    });

    testWidgets('abrir o registro encerra a leitura do mapa (AC-12)', (
      tester,
    ) async {
      final env = await _pumpMap(tester, leitura: null);
      // Sem a primeira leitura, a assinatura do mapa segue aberta.
      expect(env.location.temOuvinte, isTrue);

      await tester.tap(find.byKey(MapPage.registerCtaKey));
      await tester.pumpAndSettle();

      expect(find.text('Nova ocorrência'), findsOneWidget);
      // A captura só assina depois de "Continuar".
      expect(env.location.temOuvinte, isFalse);
    });

    testWidgets('fechar o mapa (dispose) encerra a leitura (AC-12)', (
      tester,
    ) async {
      final env = await _pumpMap(tester, leitura: null);
      expect(env.location.temOuvinte, isTrue);

      // Mesma árvore de providers, sem a tela: só o dispose da `MapPage`.
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: env.container,
          child: const SizedBox(),
        ),
      );
      await tester.pump();

      expect(env.location.temOuvinte, isFalse);
    });

    testWidgets('nenhum cliente HTTP é criado: o mapa usa só tiles falsos '
        '(AC-20)', (tester) async {
      await HttpOverrides.runZoned(() async {
        final env = await _pumpMap(tester);
        await tester.tap(find.byTooltip('Aproximar'));
        await tester.pumpAndSettle();

        // O mapa pediu tiles (ao provedor falso) e nenhum HTTP foi tentado:
        // `createHttpClient` lançaria.
        expect(env.tilesPedidos(), greaterThan(0));
        expect(tester.takeException(), isNull);
      }, createHttpClient: (_) => throw StateError('requisição de rede'));
    });

    testWidgets('descartar a página cancela o aviso de "Tentar de novo" '
        'pendente', (tester) async {
      final env = await _pumpMap(tester, leitura: const LocationIndisponivel());
      await tester.tap(find.text('Tentar de novo'));
      await tester.pump();
      expect(find.text('Tentando…'), findsOneWidget);

      await _descartarPagina(tester, env);

      // O teste só termina sem "Timer ainda pendente" se o dispose o cancelou.
      expect(tester.takeException(), isNull);
    });

    testWidgets('descartar a página cancela o prazo do "Centralizar" '
        'pendente', (tester) async {
      final env = await _pumpMap(tester, leitura: null);
      env.location.emitir(kLeituraDeTeste);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Centralizar no meu local'));
      await tester.pump();

      await _descartarPagina(tester, env);

      expect(tester.takeException(), isNull);
    });

    testWidgets('"Centralizar" que não recebe leitura no prazo desiste: uma '
        'leitura tardia não move a câmera (falha silenciosa)', (tester) async {
      final env = await _pumpMap(tester, leitura: null);
      env.location.emitir(kLeituraDeTeste);
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Centralizar no meu local'));
      await tester.pumpAndSettle();
      // Nenhuma leitura chega (falha ou GPS lento). Passa o prazo.
      await tester.pump(MapPage.prazoCentralizar + const Duration(seconds: 1));
      final antes = _camera(tester).center;

      env.location.emitir(_pertoDoCentro);
      await tester.pumpAndSettle();

      expect(_camera(tester).center, antes);
      // A leitura tardia a ~110 m ao norte não foi para o centro da faixa.
      expect(
        (_pontaNaTela(tester, _pertoDoCentro.coordenada) -
                _centroDaFaixa(tester))
            .distance,
        greaterThan(20),
      );
    });

    testWidgets('"Centralizar" cuja leitura chega no prazo leva a câmera '
        'até ela', (tester) async {
      final env = await _pumpMap(tester, leitura: null);
      env.location.emitir(kLeituraDeTeste);
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Centralizar no meu local'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 10));
      env.location.emitir(_pertoDoCentro);
      await tester.pumpAndSettle();

      expect(
        (_pontaNaTela(tester, _pertoDoCentro.coordenada) -
                _centroDaFaixa(tester))
            .distance,
        lessThanOrEqualTo(1.5),
      );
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
        'retoma: o mapa sai do aguardo', (tester) async {
      final env = await _pumpMap(tester, leitura: null);
      expect(env.location.ouvintesAtivos, 1);

      await tester.tap(find.byKey(MapPage.registerCtaKey));
      await tester.pumpAndSettle();
      expect(env.location.ouvintesAtivos, 0);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      // Retomou sem pedir permissão e a posição que chega tira o mapa do
      // aguardo.
      expect(env.location.ouvintesAtivos, 1);
      expect(env.location.pedidosDePermissaoRecebidos, [false, false]);
      expect(find.text('Obtendo sua localização…'), findsOneWidget);
      env.location.emitir(kLeituraDeTeste);
      await tester.pumpAndSettle();
      expect(find.text('Obtendo sua localização…'), findsNothing);
      expect(find.byType(FlutterMap), findsOneWidget);
      expect(find.text('Perto de você'), findsOneWidget);
    });

    testWidgets('a volta por go("/") (fim do fluxo) também retoma a leitura', (
      tester,
    ) async {
      final env = await _pumpMap(tester, leitura: null);
      await tester.tap(find.byKey(MapPage.registerCtaKey));
      await tester.pumpAndSettle();
      expect(env.location.ouvintesAtivos, 0);

      GoRouter.of(tester.element(find.text('Nova ocorrência'))).go('/');
      await tester.pumpAndSettle();

      expect(env.location.ouvintesAtivos, 1);
    });

    testWidgets('demonstração por permissão negada: a volta retoma', (
      tester,
    ) async {
      final env = await _pumpMap(
        tester,
        leitura: const LocationPermissaoNegada(),
      );
      expect(env.location.ouvintesAtivos, 1);

      await abrirEVoltar(tester);

      expect(env.location.ouvintesAtivos, 1);
      expect(env.location.pedidosDePermissaoRecebidos, [false, false]);
    });

    testWidgets('quem disse "Agora não" continua sem leitura na volta', (
      tester,
    ) async {
      final env = await _pumpMap(
        tester,
        leitura: const LocationPermissaoNegada(),
      );
      await tester.tap(find.text('Agora não'));
      await tester.pumpAndSettle();
      expect(env.location.ouvintesAtivos, 0);

      await abrirEVoltar(tester);

      expect(env.location.ouvintesAtivos, 0);
      expect(env.location.pedidosDePermissaoRecebidos, [false]);
    });

    testWidgets('com o usuário já posicionado não assina de novo na volta', (
      tester,
    ) async {
      final env = await _pumpMap(tester);
      expect(env.location.ouvintesAtivos, 0);

      await abrirEVoltar(tester);

      expect(env.location.ouvintesAtivos, 0);
      expect(env.location.pedidosDePermissaoRecebidos, [false]);
    });
  });

  group('seleção externa e câmera', () {
    testWidgets('seleção feita antes de o mapa existir é enquadrada quando ele '
        'aparece (Low)', (tester) async {
      final demandas = demandasDemonstracaoAoRedor(kFixturesCentro, 2000);
      // A mais distante: fora da tela em zoom 16 até a câmera ir até ela.
      final alvo = demandas.last;
      final env = await _pumpMap(
        tester,
        leitura: null,
        overridesExtras: [
          nearbyDemandsControllerProvider.overrideWith(
            () => _NearbyComSelecao(demandas, alvo.id),
          ),
        ],
      );
      expect(find.byType(FlutterMap), findsNothing);

      env.location.emitir(kLeituraDeTeste);
      await tester.pumpAndSettle();

      _expectPinoNaFaixa(tester, alvo.id);
    });
  });

  group('seleção de demanda e câmera (AC-18)', () {
    testWidgets('tocar um pino seleciona a demanda, rola o card e leva a '
        'câmera até o pino', (tester) async {
      await _pumpMap(tester);

      final listRect = tester.getRect(find.byType(ListView));
      // Visível = o centro do card está dentro da área da lista (o viewport
      // do sheet colapsado é menor que a lista toda).
      bool cardVisible(String id) =>
          listRect.contains(tester.getRect(_card(id)).center);

      final livres = _pinosLivres(tester);
      expect(livres, isNotEmpty);
      // Prefere um pino cujo card começa fora da área visível da lista.
      final marker = livres.firstWhere(
        (m) => !cardVisible(m.demand.id),
        orElse: () => livres.first,
      );
      final id = marker.demand.id;

      await tester.tapAt(tester.getRect(find.byWidget(marker)).center);
      await tester.pumpAndSettle();

      final selectedMarker = tester.widget<MapMarker>(
        find.byWidgetPredicate((w) => w is MapMarker && w.demand.id == id),
      );
      expect(selectedMarker.selected, isTrue);
      expect(tester.widget<DemandCard>(_card(id)).selected, isTrue);
      expect(cardVisible(id), isTrue);
      _expectPinoNaFaixa(tester, id);
    });

    testWidgets('tocar um card seleciona a demanda e leva a câmera até o '
        'pino', (tester) async {
      final env = await _pumpMap(tester);
      final demandas = _demandas(env.container);
      // A mais distante: o pino começa fora da tela.
      final alvo = demandas.last;

      await tester.ensureVisible(_card(alvo.id));
      await tester.pumpAndSettle();
      await tester.tap(_card(alvo.id));
      await tester.pumpAndSettle();

      expect(tester.widget<DemandCard>(_card(alvo.id)).selected, isTrue);
      _expectPinoNaFaixa(tester, alvo.id);
    });

    testWidgets('"Ver no mapa" (seleção vinda de fora) leva a câmera até o '
        'pino', (tester) async {
      final env = await _pumpMap(tester);
      final alvo = _demandas(env.container).last;

      // É o que `protocol_detail_page` faz em `_verNoMapa`.
      env.container
          .read(nearbyDemandsControllerProvider.notifier)
          .selectDemanda(alvo.id);
      await tester.pumpAndSettle();

      _expectPinoNaFaixa(tester, alvo.id);
    });

    testWidgets('cada pino é desenhado com a ponta na coordenada (AC-16)', (
      tester,
    ) async {
      await _pumpMap(tester);

      final pinos = tester.widgetList<MapMarker>(find.byType(MapMarker));
      expect(pinos, isNotEmpty);
      for (final pino in pinos) {
        final ponta = tester.getRect(find.byWidget(pino)).bottomCenter;
        final esperada = _pontaNaTela(tester, pino.demand.posicaoMapa);
        expect(
          (ponta - esperada).distance,
          lessThanOrEqualTo(1.0),
          reason: pino.demand.id,
        );
      }
    });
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
      expect(find.byType(MapMarker), findsWidgets);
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
      expect(find.byType(DemoBadge), findsOneWidget);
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
          final sheet = tester.getRect(_sheet);
          final ctaFinder = find.byKey(MapPage.registerCtaKey);

          // Com texto 2.0 e o sheet expandido, o CTA cede o lugar à atribuição
          // do mapa (AC-5) quando a faixa não comporta os dois; recolhido, o
          // CTA sempre aparece.
          if (!expandSheet) {
            expect(ctaFinder, findsOneWidget);
          }
          if (ctaFinder.evaluate().isNotEmpty) {
            final cta = tester.getRect(ctaFinder);
            expect(pill.bottom, lessThanOrEqualTo(cta.top));
            expect(cta.bottom, lessThanOrEqualTo(sheet.top));
          }

          expect(header.bottom, lessThanOrEqualTo(pill.top));
          expect(sheet.bottom, lessThanOrEqualTo(screen.height));
          expect(header.top, greaterThanOrEqualTo(0));
        },
      );
    }
  }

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

  group('estados de localização em 360x640 (AC-22)', () {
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
        testWidgets('${estado.key} com textScale $textScale: sem overflow, '
            'alvos de 48 dp e atribuição visível', (tester) async {
          await _pumpMap(
            tester,
            screen: kSmallPhoneScreen,
            textScale: textScale,
            leitura: estado.value,
          );

          expect(tester.takeException(), isNull);
          final tela = Offset.zero & kSmallPhoneScreen;
          final sheet = tester.getRect(_sheet);

          // Todo botão do pill e do cartão tem pelo menos 48 dp.
          for (final texto in [
            'Usar minha localização',
            'Permitir localização',
            'Agora não',
            'Abrir configurações',
            'Ativar localização',
            'Tentar de novo',
          ]) {
            final botoes = find.ancestor(
              of: find.text(texto),
              matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
            );
            for (final botao in botoes.evaluate()) {
              final rect = tester.getRect(
                find.byElementPredicate((e) => e == botao),
              );
              expect(rect.height, greaterThanOrEqualTo(48), reason: texto);
              expect(rect.width, greaterThanOrEqualTo(48), reason: texto);
            }
          }

          // O CTA, quando existe, não encosta no sheet (e nenhum fica fora da
          // tela).
          final cta = find.byKey(MapPage.registerCtaKey);
          if (cta.evaluate().isNotEmpty) {
            expect(tester.getRect(cta).bottom, lessThanOrEqualTo(sheet.top));
          }
          expect(tela.contains(sheet.topLeft), isTrue);

          // Com mapa (tiles), a atribuição está sempre inteira na tela e acima
          // do sheet.
          if (find.byType(FlutterMap).evaluate().isNotEmpty) {
            final atribuicao = tester.getRect(
              find.text('© OpenStreetMap contributors'),
            );
            expect(tela.contains(atribuicao.topLeft), isTrue);
            expect(tela.contains(atribuicao.bottomRight), isTrue);
            expect(atribuicao.bottom, lessThanOrEqualTo(sheet.top));
          }
        });
      }
    }
  });

  group('atribuição visível com o sheet expandido em 360x640 (AC-5)', () {
    final cenarios = <String, ReparaRepository Function()>{
      'Ver lista': () => MockReparaRepository(
        scenario: MockScenario.success,
        defaultDelay: Duration.zero,
      ),
      'erro (expande sozinho)': () => _SwitchableRepository(failing: true),
      'vazio (expande sozinho)': () => MockReparaRepository(
        scenario: MockScenario.empty,
        defaultDelay: Duration.zero,
      ),
    };

    testWidgets('colapsado com textScale 1.3: entre o pill e o CTA', (
      tester,
    ) async {
      await _pumpMap(tester, screen: kSmallPhoneScreen, textScale: 1.3);

      final pill = tester.getRect(find.byType(LocationPill));
      final cta = tester.getRect(find.byKey(MapPage.registerCtaKey));
      final atribuicao = tester.getRect(
        find.text('© OpenStreetMap contributors'),
      );
      expect(atribuicao.top, greaterThanOrEqualTo(pill.bottom));
      expect(atribuicao.bottom, lessThanOrEqualTo(cta.top));
    });

    testWidgets('o CTA cede o lugar à atribuição enquanto o sheet está '
        'expandido e volta ao recolher (360x640, 1.3)', (tester) async {
      await _pumpMap(tester, screen: kSmallPhoneScreen, textScale: 1.3);
      expect(find.byKey(MapPage.registerCtaKey), findsOneWidget);

      await tester.tap(find.text('Ver lista'));
      await tester.pumpAndSettle();
      expect(find.byKey(MapPage.registerCtaKey), findsNothing);
      expect(find.text('© OpenStreetMap contributors'), findsOneWidget);

      await tester.tap(find.text('Ver menos'));
      await tester.pumpAndSettle();
      expect(find.byKey(MapPage.registerCtaKey), findsOneWidget);
    });

    for (final textScale in [1.3, 2.0]) {
      for (final cenario in cenarios.entries) {
        testWidgets('${cenario.key} com textScale $textScale', (tester) async {
          await _pumpMap(
            tester,
            repository: cenario.value(),
            screen: kSmallPhoneScreen,
            textScale: textScale,
          );
          if (cenario.key == 'Ver lista') {
            await tester.tap(find.text('Ver lista'));
            await tester.pumpAndSettle();
          }
          // O sheet está expandido (ou no máximo possível).
          expect(find.text('Ver menos'), findsOneWidget);
          expect(tester.takeException(), isNull);

          final tela = Offset.zero & kSmallPhoneScreen;
          final sheet = tester.getRect(_sheet);
          final pill = tester.getRect(find.byType(LocationPill));
          final atribuicao = tester.getRect(
            find.text('© OpenStreetMap contributors'),
          );

          // Inteira na tela, abaixo do pill e acima do sheet atual.
          expect(tela.contains(atribuicao.topLeft), isTrue);
          expect(tela.contains(atribuicao.bottomRight), isTrue);
          expect(atribuicao.bottom, lessThanOrEqualTo(sheet.top));
          expect(atribuicao.top, greaterThanOrEqualTo(pill.bottom));

          // Nem o CTA (quando existe) nem os controles a cobrem.
          final cta = find.byKey(MapPage.registerCtaKey);
          if (cta.evaluate().isNotEmpty) {
            expect(tester.getRect(cta).overlaps(atribuicao), isFalse);
          }
          for (final dica in [
            'Aproximar',
            'Afastar',
            'Centralizar no meu local',
          ]) {
            expect(
              tester.getRect(find.byTooltip(dica)).overlaps(atribuicao),
              isFalse,
              reason: dica,
            );
          }
        });
      }
    }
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

/// Câmera do mapa da tela.
MapCamera _camera(WidgetTester tester) =>
    tester.widget<FlutterMap>(find.byType(FlutterMap)).mapController!.camera;

/// Ponta esperada, na tela, de um pino em [coordenada] (mesma projeção da
/// câmera do mapa).
Offset _pontaNaTela(WidgetTester tester, Coordenada coordenada) =>
    tester.getTopLeft(find.byType(FlutterMap)) +
    _camera(tester).latLngToScreenOffset(coordenada.toLatLng());

/// Centro da faixa visível do mapa, em coordenadas da tela: entre o fim do pill
/// (o mapa vai atrás do cabeçalho e do pill) e o topo do sheet colapsado + CTA.
/// Só vale com o sheet colapsado.
Offset _centroDaFaixa(WidgetTester tester) {
  final mapa = tester.getRect(find.byType(FlutterMap));
  final fimDoPill = tester.getRect(find.byType(LocationPill)).bottom;
  final sheetColapsado = tester.getSize(_sheet).height;
  const ctaRoom = ReparaSizes.primaryButtonHeight + 2 * ReparaSpacing.md;
  return Offset(
    mapa.left + mapa.width / 2,
    (fimDoPill + (mapa.bottom - (sheetColapsado + ctaRoom))) / 2,
  );
}

/// Demandas carregadas no controller.
List<DemandaProxima> _demandas(ProviderContainer container) {
  final estado = container.read(nearbyDemandsControllerProvider).value;
  return (estado! as NearbyDemandsSuccess).demands;
}

/// Pinos desenhados inteiros na faixa livre do mapa (abaixo do pill, acima do
/// CTA e do sheet, fora da coluna de controles).
List<MapMarker> _pinosLivres(WidgetTester tester) {
  final pillBottom = tester.getRect(find.byType(LocationPill)).bottom;
  final sheetTop = tester.getRect(_sheet).top;
  final cta = tester.getRect(find.byKey(MapPage.registerCtaKey));
  final largura = tester.view.physicalSize.width;
  return tester.widgetList<MapMarker>(find.byType(MapMarker)).where((m) {
    final r = tester.getRect(find.byWidget(m));
    return r.top >= pillBottom &&
        r.bottom <= sheetTop &&
        r.right <= largura - 72 &&
        !r.overlaps(cta);
  }).toList();
}

/// O pino de [id] existe e a caixa inteira dele está na faixa visível, entre o
/// pill e o sheet colapsado.
void _expectPinoNaFaixa(WidgetTester tester, String id) {
  final pino = find.byWidgetPredicate(
    (w) => w is MapMarker && w.demand.id == id,
  );
  expect(pino, findsOneWidget, reason: 'pino $id deve estar na tela');
  final rect = tester.getRect(pino);
  final pillBottom = tester.getRect(find.byType(LocationPill)).bottom;
  final sheetTop = tester.getRect(_sheet).top;
  expect(rect.top, greaterThanOrEqualTo(pillBottom), reason: 'topo do pino');
  expect(rect.bottom, lessThanOrEqualTo(sheetTop), reason: 'base do pino');
  expect(rect.left, greaterThanOrEqualTo(0));
  expect(rect.right, lessThanOrEqualTo(tester.view.physicalSize.width));
}

void _expectAlvoMinimo(WidgetTester tester, Finder texto) {
  final botao = find.ancestor(
    of: texto,
    matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
  );
  final rect = tester.getRect(botao.first);
  expect(rect.width, greaterThanOrEqualTo(ReparaSizes.minTouchTarget));
  expect(rect.height, greaterThanOrEqualTo(ReparaSizes.minTouchTarget));
}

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

/// Demandas já carregadas, com [selectedId] selecionado (como depois de um
/// "Ver no mapa" feito antes de o mapa existir).
class _NearbyComSelecao extends NearbyDemandsController {
  _NearbyComSelecao(this._demandas, this._selectedId);

  final List<DemandaProxima> _demandas;
  final String _selectedId;

  @override
  Future<NearbyDemandsState> build() async =>
      NearbyDemandsSuccess(demands: _demandas, selectedId: _selectedId);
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
/// ganha [ReparaSizes.bottomNavHeight] a mais, para os cálculos de layout
/// destes testes (definidos para 390x844 e 360x640 de mapa) continuarem
/// valendo. O comportamento com a nav numa tela real de 360x640 (cabeçalho e
/// primeiro card inteiros no sheet colapsado, textScale 1.0 e 1.3) é coberto
/// em `test/app/app_shell_test.dart`.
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
