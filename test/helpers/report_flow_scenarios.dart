// Cenários do fluxo completo de registro (AC-22, AC-24), compartilhados entre
// `integration_test/report_flow_test.dart` (app real em plataforma) e
// `test/integration_like/report_flow_test.dart` (mesmos cenários via
// `flutter test`, coberto pelos gates).
//
// App real (`ReparaApp` + roteador + telas) com câmera, GPS e galeria
// substituídos por fakes nos providers de hardware e um repositório mock com
// relógio e contador determinísticos. Nada aqui usa plugin nativo.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/app/app.dart';
import 'package:repara/core/formatting/codigo_protocolo.dart';
import 'package:repara/core/widgets/primary_button.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_detalhe.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/demanda_semelhante.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/demands/domain/repositories/repara_repository.dart';
import 'package:repara/features/map/data/map_tile_source.dart';
import 'package:repara/features/map/presentation/pages/map_page.dart';
import 'package:repara/features/report/application/report_draft_state.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/data/camera_session.dart';
import 'package:repara/features/report/data/location_service.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';
import 'package:repara/features/report/presentation/pages/capture_page.dart';
import 'package:repara/features/report/presentation/pages/details_page.dart';
import 'package:repara/features/report/presentation/pages/similar_demands_page.dart';
import 'package:repara/features/report/presentation/pages/success_page.dart';
import 'package:repara/features/report/presentation/widgets/capture_controls.dart';
import 'package:repara/features/report/presentation/widgets/foto_miniaturas.dart';
import 'package:repara/features/report/presentation/widgets/similar_demand_card.dart';
import 'package:repara/features/tracking/domain/acompanhamento_demanda.dart';
import 'package:repara/features/tracking/domain/etapas_acompanhamento.dart';
import 'package:repara/features/tracking/domain/ocorrencia_resumo.dart';
import 'package:repara/features/tracking/presentation/pages/my_protocols_page.dart';
import 'package:repara/features/tracking/presentation/pages/protocol_detail_page.dart';
import 'package:repara/features/tracking/presentation/widgets/protocol_summary_card.dart';
import 'package:repara/features/tracking/presentation/widgets/protocol_timeline.dart';

import 'acesso_overrides.dart';
import 'fakes/fake_camera_session.dart';
import 'fakes/fake_gallery_picker.dart';
import 'fakes/fake_location_service.dart';
import 'fakes/fake_tile_provider.dart';
import 'test_screen.dart';

/// PNG 1x1 válido: a foto "tirada" pelo fake e escolhida na galeria.
final Uint8List _foto = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

/// Coordenada fictícia, longe das fixtures do mapa (só as 2 semelhantes geradas
/// relativas a ela entram na duplicidade).
const Coordenada _local = Coordenada(latitude: -10, longitude: -50);
const Coordenada _outroLocal = Coordenada(
  latitude: -10.001,
  longitude: -50.001,
);

const LocationPronto _gpsPronto = LocationPronto(
  coordenada: _local,
  precisaoMetros: 8.4,
);

const CameraPronta _cameraComFlash = CameraPronta(
  modosFlash: [ModoFlash.desligado, ModoFlash.automatico, ModoFlash.ligado],
);

/// Relógio do app e do mock: dia fixo.
final DateTime _agora = DateTime(2026, 11, 17, 10);

const String _descricao = 'Buraco fundo na faixa da direita';
const String _primeiroCodigo = '00000001';

/// Id da semelhante mais próxima gerada pelo mock (≈12 m, 3 relatos, há 2 dias).
const String _idSemelhante = 'demo-sim-001';

/// Repositório que delega ao mock, mas falha nas [falhas] primeiras tentativas
/// de envio (para exercitar o banner de falha com "Tentar novamente").
final class _RepositorioComFalhaNoEnvio implements ReparaRepository {
  _RepositorioComFalhaNoEnvio(this._base, {required this.falhas});

  final ReparaRepository _base;
  int falhas;
  int tentativasDeEnvio = 0;

  /// Chave de idempotência de cada tentativa de envio, na ordem.
  final List<String> chavesRecebidas = [];

  @override
  Future<List<DemandaProxima>> demandasProximas({
    required Coordenada centro,
    double raioMetros = 2000,
  }) => _base.demandasProximas(centro: centro, raioMetros: raioMetros);

  @override
  Future<List<Categoria>> categorias() => _base.categorias();

  @override
  Future<DemandaDetalhe> demandaDetalhe(String id) => _base.demandaDetalhe(id);

  @override
  Future<List<DemandaSemelhante>> demandasSemelhantes(
    NovaOcorrenciaDraft draft,
  ) => _base.demandasSemelhantes(draft);

  @override
  Future<ResultadoEnvio> registrarOcorrencia(
    NovaOcorrenciaDraft draft, {
    required String chaveIdempotencia,
    String? demandaExistenteId,
  }) async {
    tentativasDeEnvio++;
    chavesRecebidas.add(chaveIdempotencia);
    if (falhas > 0) {
      falhas--;
      throw const ReparaFailure.envioFalhou(
        message: 'Não foi possível enviar sua ocorrência. Tente novamente.',
      );
    }
    return _base.registrarOcorrencia(
      draft,
      chaveIdempotencia: chaveIdempotencia,
      demandaExistenteId: demandaExistenteId,
    );
  }

  @override
  Future<AcompanhamentoDemanda> acompanhamento(String codigo) =>
      _base.acompanhamento(codigo);

  @override
  Future<PaginaOcorrencias> minhasOcorrencias({String? cursor}) =>
      _base.minhasOcorrencias(cursor: cursor);
}

/// Tudo o que um cenário controla: fakes de hardware, repositório e clipboard.
class _Ambiente {
  _Ambiente({
    required this.camera,
    required this.location,
    required this.gallery,
    required this.copiados,
  });

  final FakeCameraSession camera;
  final FakeLocationService location;
  final FakeGalleryPicker gallery;

  /// Textos gravados no clipboard (mockado).
  final List<String> copiados;
}

/// Monta o app real com fakes e abre no mapa.
Future<_Ambiente> _abrirApp(
  WidgetTester tester, {
  ReparaRepository? repositorio,
  Size size = kPhoneScreen,
  double textScale = 1.0,
}) async {
  useTestScreen(tester, size: size, textScale: textScale);

  final camera = FakeCameraSession(
    estadoAposInicializar: _cameraComFlash,
    bytesCapturados: _foto,
  );
  final location = FakeLocationService();
  final gallery = FakeGalleryPicker(resultado: _foto);
  final copiados = <String>[];

  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'Clipboard.setData') {
        final args = call.arguments as Map<Object?, Object?>;
        copiados.add(args['text']! as String);
      }
      return null;
    },
  );
  addTearDown(() async {
    // Desmonta o app antes de descartar os fakes: o dispose das telas chama
    // `liberar()` na câmera e cancela as assinaturas do GPS.
    await tester.pumpWidget(const SizedBox());
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    );
    camera.fechar();
    await location.fechar();
  });

  final repository =
      repositorio ??
      MockReparaRepository(defaultDelay: Duration.zero, agora: () => _agora);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        // O fluxo já começa depois da tela Entrar (T18).
        acessoOverride(),
        reparaRepositoryProvider.overrideWithValue(repository),
        reportClockProvider.overrideWithValue(() => _agora),
        cameraSessionProvider.overrideWithValue(camera),
        locationServiceProvider.overrideWithValue(location),
        galleryPickerProvider.overrideWithValue(gallery),
        // Sem rede nos testes (AC-20).
        mapTileSourceProvider.overrideWithValue(fakeTileSource()),
      ],
      child: const ReparaApp(),
    ),
  );
  await tester.pumpAndSettle();
  expect(find.byType(MapPage), findsOneWidget);
  return _Ambiente(
    camera: camera,
    location: location,
    gallery: gallery,
    copiados: copiados,
  );
}

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(ReparaApp)));

ReportDraftState _rascunho(WidgetTester tester) =>
    _container(tester).read(reportDraftControllerProvider);

void _semExcecao(WidgetTester tester, String etapa) {
  expect(tester.takeException(), isNull, reason: 'etapa: $etapa');
}

/// Rola até [finder], toca e deixa o frame assentar.
Future<void> _tocar(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Alvo de toque de pelo menos 48 x 48 (AC-24).
void _alvoMinimo(WidgetTester tester, Finder finder, String nome) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48), reason: '$nome (largura)');
  expect(size.height, greaterThanOrEqualTo(48), reason: '$nome (altura)');
}

/// O fake só assina o controller interno depois de um giro do relógio
/// (`async*`); emitir antes perderia o evento.
Future<void> _emitir(
  WidgetTester tester,
  FakeLocationService location,
  LocationState estado,
) async {
  await tester.pump(const Duration(milliseconds: 1));
  location.emitir(estado);
  await tester.pump(const Duration(milliseconds: 1));
}

final Finder _obturador = find.byKey(CapturePage.shutterKey);

bool _obturadorHabilitado(WidgetTester tester) =>
    tester.widget<CaptureShutterButton>(_obturador).onPressed != null;

/// Mapa -> "Registrar" -> texto de permissões -> "Continuar" (preview).
Future<void> _abrirCapturaEAceitarPermissoes(
  WidgetTester tester,
  _Ambiente env,
) async {
  await tester.tap(find.byKey(MapPage.registerCtaKey));
  await tester.pumpAndSettle();
  expect(find.byType(CapturePage), findsOneWidget);
  expect(find.text('Nova ocorrência'), findsOneWidget);
  expect(find.text('1 de 3'), findsOneWidget);
  expect(
    find.textContaining('Precisamos da câmera e da sua localização'),
    findsOneWidget,
  );
  // AC-7: nada de hardware antes de "Continuar".
  expect(env.camera.inicializacoes, 0);
  expect(_obturadorHabilitado(tester), isFalse);

  await _tocar(tester, find.byKey(CapturePage.continueKey));
  expect(env.camera.inicializacoes, 1);
  expect(find.byKey(const Key('fake-camera-preview')), findsOneWidget);
  expect(find.text('Obtendo localização…'), findsOneWidget);
  _semExcecao(tester, 'captura: permissões aceitas');
}

/// GPS pronto -> pill "Local capturado" e obturador habilitado.
Future<void> _fixarGps(
  WidgetTester tester,
  _Ambiente env, [
  LocationPronto gps = _gpsPronto,
]) async {
  await _emitir(tester, env.location, gps);
  expect(
    find.text('Local capturado · precisão ±${gps.precisaoMetros.round()} m'),
    findsOneWidget,
  );
  expect(_obturadorHabilitado(tester), isTrue);
}

/// Obturador -> Detalhes (2 de 3) com a foto no rascunho.
Future<void> _tirarFoto(WidgetTester tester, _Ambiente env) async {
  _alvoMinimo(tester, _obturador, 'obturador');
  await tester.tap(_obturador);
  await tester.pumpAndSettle();
  expect(env.camera.capturas, greaterThanOrEqualTo(1));
  expect(find.byType(DetailsPage), findsOneWidget);
  expect(find.text('2 de 3'), findsOneWidget);
  expect(_rascunho(tester).fotos, isNotEmpty);
  _semExcecao(tester, 'detalhes: foto tirada');
}

/// Detalhes: categoria sugerida, "Continuar" desabilitado sem descrição;
/// preenche e segue para a duplicidade.
Future<void> _preencherDetalhesEContinuar(WidgetTester tester) async {
  final categoria = kFixturesCategorias.first;
  expect(find.text(categoria.nome), findsWidgets);
  expect(find.text('Alterar'), findsOneWidget);

  final continuar = find.byKey(DetailsPage.continueKey);
  expect(tester.widget<PrimaryButton>(continuar).onPressed, isNull);
  expect(find.text(DetailsPage.reasonDescription), findsOneWidget);

  await tester.ensureVisible(find.byKey(DetailsPage.descriptionKey));
  await tester.enterText(find.byKey(DetailsPage.descriptionKey), _descricao);
  await tester.pumpAndSettle();
  expect(tester.widget<PrimaryButton>(continuar).onPressed, isNotNull);
  _alvoMinimo(tester, continuar, 'Continuar (detalhes)');

  await _tocar(tester, continuar);
  expect(find.byType(SimilarDemandsPage), findsOneWidget);
  expect(find.text('3 de 3'), findsOneWidget);
  _semExcecao(tester, 'duplicidade: aberta');
}

/// Duplicidade: as 2 semelhantes do mock.
void _conferirDuplicidade(WidgetTester tester) {
  expect(find.text(SimilarDemandsPage.title), findsOneWidget);
  expect(find.text(SimilarDemandCard.closestLabel), findsOneWidget);
  expect(
    find.byKey(SimilarDemandCard.sameProblemKey(_idSemelhante)),
    findsOneWidget,
  );
  expect(
    find.byKey(SimilarDemandCard.sameProblemKey('demo-sim-002')),
    findsOneWidget,
  );
  expect(find.text(SimilarDemandCard.sameProblemLabel), findsNWidgets(2));
  expect(find.byKey(SimilarDemandsPage.registerNewKey), findsOneWidget);
}

String _codigoNaTela(WidgetTester tester, Key key) =>
    tester.widget<SelectableText>(find.byKey(key)).data ?? '';

/// Protocolo: código, copiar (clipboard mockado) e "Acompanhar demanda".
Future<void> _protocoloCopiarEAcompanhar(
  WidgetTester tester,
  _Ambiente env, {
  required String frase,
}) async {
  expect(find.byType(SuccessPage), findsOneWidget);
  expect(find.text(SuccessPage.title), findsOneWidget);
  expect(find.text(frase), findsOneWidget);
  expect(
    _codigoNaTela(tester, SuccessPage.codeKey),
    formatarCodigo(_primeiroCodigo),
  );
  expect(find.textContaining(SuccessPage.anonymousEmphasis), findsOneWidget);

  expect(find.text(SuccessPage.copyLabel), findsOneWidget);
  _alvoMinimo(tester, find.byKey(SuccessPage.copyKey), 'Copiar código');
  await tester.ensureVisible(find.byKey(SuccessPage.copyKey));
  await tester.tap(find.byKey(SuccessPage.copyKey));
  await tester.pump();
  expect(env.copiados, [_primeiroCodigo]);
  expect(find.text(SuccessPage.copiedLabel), findsOneWidget);
  // O rótulo volta depois de 2,2 s (timer curto, sem espera real longa).
  await tester.pump(SuccessPage.copiedDuration);
  await tester.pump();
  expect(find.text(SuccessPage.copyLabel), findsOneWidget);
  _semExcecao(tester, 'protocolo: copiar');

  _alvoMinimo(tester, find.byKey(SuccessPage.trackKey), 'Acompanhar demanda');
  await _tocar(tester, find.byKey(SuccessPage.trackKey));
  expect(find.byType(ProtocolDetailPage), findsOneWidget);
  _semExcecao(tester, 'acompanhamento: aberto');
}

/// Frase da situação e etapa atual do acompanhamento (o mock registra o
/// envio, então a etapa atual é [etapaAtual] e não existe fila nem órgão).
void _situacao(WidgetTester tester, String frase, TipoEtapa etapaAtual) {
  expect(
    tester.widget<Text>(find.byKey(ProtocolSummaryCard.situationKey)).data,
    frase,
  );
  expect(find.byKey(ProtocolTimeline.stepKey(etapaAtual)), findsOneWidget);
  expect(find.textContaining('na fila'), findsNothing);
  expect(find.textContaining('Encaminhada'), findsNothing);
}

/// Acompanhamento -> "Ver no mapa" -> mapa; aba "Meus protocolos" lista o
/// código e abre o acompanhamento de novo.
Future<void> _verNoMapaEListarProtocolo(WidgetTester tester) async {
  expect(
    _codigoNaTela(tester, ProtocolDetailPage.codeKey),
    formatarCodigo(_primeiroCodigo),
  );
  _alvoMinimo(tester, find.byKey(ProtocolDetailPage.copyKey), 'Copiar código');
  await _tocar(tester, find.byKey(ProtocolDetailPage.mapKey));
  expect(find.byType(MapPage), findsOneWidget);
  expect(find.byType(ProtocolDetailPage), findsNothing);
  expect(find.byType(NavigationBar), findsOneWidget);
  _semExcecao(tester, 'mapa: Ver no mapa');

  await tester.tap(
    find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text(MyProtocolsPage.title),
    ),
  );
  await tester.pumpAndSettle();
  expect(find.byType(MyProtocolsPage), findsOneWidget);
  final item = find.byKey(MyProtocolsPage.itemKey(_primeiroCodigo));
  expect(item, findsOneWidget);
  _alvoMinimo(tester, item, 'item de Meus protocolos');
  _semExcecao(tester, 'meus protocolos');

  await _tocar(tester, item);
  expect(find.byType(ProtocolDetailPage), findsOneWidget);
  expect(
    _codigoNaTela(tester, ProtocolDetailPage.codeKey),
    formatarCodigo(_primeiroCodigo),
  );
  _semExcecao(tester, 'acompanhamento: reaberto da lista');
}

/// Mapa até a duplicidade (a base dos cenários de envio).
Future<void> _ateDuplicidade(WidgetTester tester, _Ambiente env) async {
  await _abrirCapturaEAceitarPermissoes(tester, env);
  await _fixarGps(tester, env);
  await _tirarFoto(tester, env);
  await _preencherDetalhesEContinuar(tester);
  _conferirDuplicidade(tester);
}

/// Fluxo "registrar como novo": mapa -> ... -> protocolo -> acompanhamento ->
/// mapa -> Meus protocolos. Usado em tela comum e em 360x640 com texto 1.3x.
Future<void> _fluxoNovo(
  WidgetTester tester, {
  Size size = kPhoneScreen,
  double textScale = 1.0,
}) async {
  final env = await _abrirApp(tester, size: size, textScale: textScale);
  await _ateDuplicidade(tester, env);

  await _tocar(tester, find.byKey(SimilarDemandsPage.registerNewKey));
  await _protocoloCopiarEAcompanhar(
    tester,
    env,
    frase: SuccessPage.sentenceNew,
  );

  // Novo: nova demanda aberta (demonstração), sem fila.
  _situacao(tester, SuccessPage.sentenceNew, TipoEtapa.demandaAberta);
  // O fluxo terminou: câmera solta e rascunho limpo.
  expect(env.camera.liberacoes, greaterThanOrEqualTo(1));
  expect(_rascunho(tester).sujo, isFalse);

  await _verNoMapaEListarProtocolo(tester);
}

/// Registra o mesmo fluxo, mas escolhendo "É o mesmo problema".
Future<void> _fluxoMesmoProblema(WidgetTester tester) async {
  final env = await _abrirApp(tester);
  await _ateDuplicidade(tester, env);

  _alvoMinimo(
    tester,
    find.byKey(SimilarDemandCard.sameProblemKey(_idSemelhante)),
    'É o mesmo problema',
  );
  await _tocar(
    tester,
    find.byKey(SimilarDemandCard.sameProblemKey(_idSemelhante)),
  );
  // 3 relatos da semelhante + este = 4.
  await _protocoloCopiarEAcompanhar(
    tester,
    env,
    frase: SuccessPage.sentenceJoined,
  );

  _situacao(tester, SuccessPage.sentenceJoined, TipoEtapa.somadoADemanda);
  expect(_rascunho(tester).sujo, isFalse);

  await _verNoMapaEListarProtocolo(tester);
}

/// Registra os cenários do fluxo. Chamado por `main()` dos dois arquivos.
void defineReportFlowScenarios() {
  group('fluxo de registro (app real, hardware por fakes)', () {
    testWidgets(
      'mapa -> captura -> detalhes -> duplicidade (registrar novo) -> '
      'protocolo -> acompanhamento -> mapa -> Meus protocolos',
      (tester) => _fluxoNovo(tester),
    );

    testWidgets(
      'duplicidade "É o mesmo problema" soma o relato e o acompanhamento '
      'mostra a demanda existente',
      _fluxoMesmoProblema,
    );

    testWidgets(
      'AC-24: o mesmo fluxo em 360x640 com texto 1.3x não estoura o layout',
      (tester) => _fluxoNovo(tester, size: kSmallPhoneScreen, textScale: 1.3),
    );

    testWidgets('galeria: foto escolhida segue para Detalhes sem usar o '
        'obturador', (tester) async {
      final env = await _abrirApp(tester);
      await _abrirCapturaEAceitarPermissoes(tester, env);
      await _fixarGps(tester, env);

      await tester.tap(find.byTooltip('Escolher da galeria'));
      await tester.pumpAndSettle();

      expect(env.gallery.aberturas, 1);
      expect(env.camera.capturas, 0);
      expect(find.byType(DetailsPage), findsOneWidget);
      expect(_rascunho(tester).fotos, isNotEmpty);
      _semExcecao(tester, 'galeria');
    });

    testWidgets('cancelar sem dados não pede confirmação e volta ao mapa', (
      tester,
    ) async {
      final env = await _abrirApp(tester);
      await tester.tap(find.byKey(MapPage.registerCtaKey));
      await tester.pumpAndSettle();
      expect(find.byType(CapturePage), findsOneWidget);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(find.text('Descartar ocorrência?'), findsNothing);
      expect(find.byType(MapPage), findsOneWidget);
      expect(env.camera.inicializacoes, 0);
    });

    testWidgets('cancelar com rascunho sujo pede confirmação: Manter preserva '
        'e Descartar limpa', (tester) async {
      final env = await _abrirApp(tester);
      await _abrirCapturaEAceitarPermissoes(tester, env);
      await _fixarGps(tester, env);
      await _tirarFoto(tester, env);

      // Volta de Detalhes pela seta: o rascunho continua inteiro (AC-15).
      await tester.tap(find.byTooltip('Voltar'));
      await tester.pumpAndSettle();
      expect(find.byType(CapturePage), findsOneWidget);
      expect(_rascunho(tester).sujo, isTrue);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.text('Descartar ocorrência?'), findsOneWidget);

      await tester.tap(find.text('Manter'));
      await tester.pumpAndSettle();
      expect(find.text('Descartar ocorrência?'), findsNothing);
      expect(find.byType(CapturePage), findsOneWidget);
      expect(_rascunho(tester).fotos, isNotEmpty);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Descartar'));
      await tester.pumpAndSettle();

      expect(find.byType(MapPage), findsOneWidget);
      expect(find.byType(CapturePage), findsNothing);
      expect(_rascunho(tester).sujo, isFalse);
      _semExcecao(tester, 'descartar');
    });

    testWidgets('remover a última foto volta à captura, relê a localização e '
        'preserva a descrição', (tester) async {
      final env = await _abrirApp(tester);
      await _abrirCapturaEAceitarPermissoes(tester, env);
      await _fixarGps(tester, env);
      await _tirarFoto(tester, env);

      await tester.ensureVisible(find.byKey(DetailsPage.descriptionKey));
      await tester.enterText(
        find.byKey(DetailsPage.descriptionKey),
        _descricao,
      );
      await tester.pumpAndSettle();

      await _tocar(tester, find.byKey(FotoMiniaturas.removerKey(0)));

      // Captura de novo, sem foto nem localização; a leitura do GPS recomeça.
      expect(find.byType(CapturePage), findsOneWidget);
      expect(find.byType(DetailsPage), findsNothing);
      expect(_rascunho(tester).fotos, isEmpty);
      expect(_rascunho(tester).temLocalizacao, isFalse);
      expect(_rascunho(tester).descricao, _descricao);
      expect(find.text('Obtendo localização…'), findsOneWidget);
      expect(_obturadorHabilitado(tester), isFalse);
      // A câmera foi liberada ao ir a Detalhes e reaberta na volta.
      expect(env.camera.inicializacoes, 2);

      await _fixarGps(
        tester,
        env,
        const LocationPronto(coordenada: _outroLocal, precisaoMetros: 5),
      );
      await _tirarFoto(tester, env);
      expect(env.camera.capturas, 2);
      expect(_rascunho(tester).coordenada, _outroLocal);
      final campo = tester.widget<TextField>(
        find.byKey(DetailsPage.descriptionKey),
      );
      expect(campo.controller?.text, _descricao);
    });

    testWidgets('sem localização o obturador e a galeria ficam sem efeito até '
        'o GPS responder', (tester) async {
      final env = await _abrirApp(tester);
      await _abrirCapturaEAceitarPermissoes(tester, env);

      // Câmera pronta, GPS ainda adquirindo.
      expect(_obturadorHabilitado(tester), isFalse);

      await _emitir(tester, env.location, const LocationServicoDesligado());
      expect(
        find.text(
          'A localização do aparelho está desligada. Ative para continuar.',
        ),
        findsOneWidget,
      );
      expect(_obturadorHabilitado(tester), isFalse);

      // Tocar no obturador desabilitado não captura nem navega.
      await tester.tap(_obturador, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(env.camera.capturas, 0);
      expect(find.byType(DetailsPage), findsNothing);

      // A galeria também não abre sem localização.
      await tester.tap(find.byTooltip('Escolher da galeria'));
      await tester.pump();
      expect(
        find.text(
          CapturePage.galleryBlockedMessage(const LocationServicoDesligado()),
        ),
        findsOneWidget,
      );
      expect(env.gallery.aberturas, 0);
      expect(find.byType(DetailsPage), findsNothing);

      // "Tentar de novo" relê o GPS; com a posição o obturador habilita.
      await tester.tap(find.text('Tentar de novo'));
      await tester.pump();
      await _emitir(tester, env.location, _gpsPronto);
      expect(_obturadorHabilitado(tester), isTrue);
      _semExcecao(tester, 'sem localização');
    });

    testWidgets('falha de envio mostra o banner, preserva o rascunho e o '
        '"Tentar novamente" conclui o registro', (tester) async {
      final repositorio = _RepositorioComFalhaNoEnvio(
        MockReparaRepository(defaultDelay: Duration.zero, agora: () => _agora),
        falhas: 1,
      );
      final env = await _abrirApp(tester, repositorio: repositorio);
      await _ateDuplicidade(tester, env);

      await _tocar(tester, find.byKey(SimilarDemandsPage.registerNewKey));

      expect(repositorio.tentativasDeEnvio, 1);
      expect(find.byKey(SimilarDemandsPage.retryKey), findsOneWidget);
      expect(find.byType(SimilarDemandsPage), findsOneWidget);
      expect(find.byType(SuccessPage), findsNothing);
      expect(find.textContaining('Exception'), findsNothing);
      expect(find.textContaining('ReparaFailure'), findsNothing);
      expect(_rascunho(tester).completo, isTrue);
      _semExcecao(tester, 'falha de envio');

      await _tocar(tester, find.byKey(SimilarDemandsPage.retryKey));

      expect(repositorio.tentativasDeEnvio, 2);
      expect(repositorio.chavesRecebidas, hasLength(2));
      expect(
        repositorio.chavesRecebidas.first,
        repositorio.chavesRecebidas.last,
        reason: '"Tentar novamente" reutiliza a chave de idempotência',
      );
      expect(find.byType(SuccessPage), findsOneWidget);
      expect(
        _codigoNaTela(tester, SuccessPage.codeKey),
        formatarCodigo(_primeiroCodigo),
      );
      _semExcecao(tester, 'retry do envio');
    });
  });
}
