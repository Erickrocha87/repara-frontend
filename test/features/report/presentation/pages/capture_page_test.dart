// Testes da tela de captura (T10, AC-7 a AC-12). Câmera, GPS e galeria são
// fakes; o preview real não renderiza em teste.
import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/app/router/app_router.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/data/mock/mock_scenario.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/map/data/map_tile_source.dart';
import 'package:repara/features/map/presentation/pages/map_page.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/data/camera_session.dart';
import 'package:repara/features/report/data/gallery_picker.dart';
import 'package:repara/features/report/data/location_service.dart';
import 'package:repara/features/report/domain/origem_localizacao.dart';
import 'package:repara/features/report/domain/validacao_foto.dart';
import 'package:repara/features/report/presentation/pages/capture_page.dart';
import 'package:repara/features/report/presentation/pages/details_page.dart';
import 'package:repara/features/report/presentation/widgets/foto_miniaturas.dart';

import '../../../../helpers/fakes/fake_camera_session.dart';
import '../../../../helpers/fakes/fake_gallery_picker.dart';
import '../../../../helpers/fakes/fake_location_service.dart';
import '../../../../helpers/fakes/fake_tile_provider.dart';
import '../../../../helpers/fotos_para_testes.dart';
import '../../../../helpers/map_overrides.dart';
import '../../../../helpers/test_screen.dart';

const _coordenada = Coordenada(latitude: -30.03, longitude: -51.23);
const _todosOsModos = CameraPronta(
  modosFlash: [ModoFlash.desligado, ModoFlash.automatico, ModoFlash.ligado],
);

/// [LocationService] que conta assinaturas e cancelamentos de `observar()`.
class _RecordingLocationService implements LocationService {
  int assinaturas = 0;
  int cancelamentos = 0;
  int aberturasDeConfiguracoes = 0;
  final List<bool> pedidosRecebidos = <bool>[];
  late StreamController<LocationState> _atual;

  void emitir(LocationState estado) => _atual.add(estado);

  @override
  Stream<LocationState> observar({bool pedirPermissao = true}) {
    assinaturas++;
    pedidosRecebidos.add(pedirPermissao);
    _atual = StreamController<LocationState>(
      sync: true,
      onCancel: () => cancelamentos++,
    )..add(const LocationAdquirindo());
    return _atual.stream;
  }

  @override
  Future<PermissaoLocalizacao> permissao() async =>
      PermissaoLocalizacao.concedida;

  @override
  Future<PermissaoLocalizacao> pedirPermissao() async =>
      PermissaoLocalizacao.concedida;

  @override
  Future<void> abrirConfiguracoes() async => aberturasDeConfiguracoes++;
}

/// [GalleryPicker] que só responde quando o teste completa [completer].
class _DeferredGallery implements GalleryPicker {
  final Completer<Uint8List?> completer = Completer<Uint8List?>();
  int aberturas = 0;

  @override
  Future<Uint8List?> escolher() {
    aberturas++;
    return completer.future;
  }
}

Future<void> _abrirCaptura(
  WidgetTester tester, {
  required FakeCameraSession camera,
  required LocationService location,
  GalleryPicker? gallery,
  Size size = kPhoneScreen,
  double textScale = 1.0,
  bool continuar = true,
}) async {
  useTestScreen(tester, size: size, textScale: textScale);
  addTearDown(() async {
    // Desmonta a tela antes de descartar o fake: o dispose da tela chama
    // `liberar()` na sessão.
    await tester.pumpWidget(const SizedBox());
    camera.fechar();
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        // Sem rede (AC-20) e sem leitura de localização do mapa: estes testes
        // contam as assinaturas do GPS só da captura (AC-19). O mapa em si é
        // coberto em `map_page_test.dart`.
        mapTileSourceProvider.overrideWithValue(fakeTileSource()),
        origemDeTeste(),
        reparaRepositoryProvider.overrideWithValue(
          MockReparaRepository(
            scenario: MockScenario.success,
            defaultDelay: Duration.zero,
          ),
        ),
        cameraSessionProvider.overrideWithValue(camera),
        locationServiceProvider.overrideWithValue(location),
        galleryPickerProvider.overrideWithValue(gallery ?? FakeGalleryPicker()),
      ],
      child: MaterialApp.router(routerConfig: buildAppRouter()),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(MapPage.registerCtaKey));
  await tester.pumpAndSettle();
  if (continuar) {
    // Com texto grande o painel rola e o botão pode começar fora da vista.
    await tester.ensureVisible(find.byKey(CapturePage.continueKey));
    await tester.tap(find.byKey(CapturePage.continueKey));
    await tester.pumpAndSettle();
  }
}

ProviderContainer _container(WidgetTester tester) => ProviderScope.containerOf(
  tester.element(find.byType(CapturePage, skipOffstage: false)),
);

Future<void> _emitir(
  WidgetTester tester,
  FakeLocationService location,
  LocationState estado,
) async {
  // O fake só assina o controller interno depois de um giro do relógio
  // (Future.delayed), senão o evento se perde.
  await tester.pump(const Duration(milliseconds: 1));
  location.emitir(estado);
  await tester.pump(const Duration(milliseconds: 1));
}

const _pronto = LocationPronto(coordenada: _coordenada, precisaoMetros: 8.4);

final _shutter = find.byKey(CapturePage.shutterKey);

bool _shutterEnabled(WidgetTester tester) =>
    tester
        .getSemantics(_shutter)
        .getSemanticsData()
        .flagsCollection
        .isEnabled ==
    Tristate.isTrue;

void main() {
  late FakeCameraSession camera;
  late FakeLocationService location;

  setUp(() {
    camera = FakeCameraSession(estadoAposInicializar: _todosOsModos);
    location = FakeLocationService();
    addTearDown(location.fechar);
  });

  group('permissões (AC-7)', () {
    testWidgets('não chama câmera nem GPS antes do Continuar', (tester) async {
      final gps = _RecordingLocationService();
      await _abrirCaptura(
        tester,
        camera: camera,
        location: gps,
        continuar: false,
      );

      expect(
        find.textContaining(
          'Precisamos da câmera e da sua localização para registrar a '
          'ocorrência',
        ),
        findsOneWidget,
      );
      expect(camera.inicializacoes, 0);
      expect(gps.assinaturas, 0);

      await tester.tap(find.byKey(CapturePage.continueKey));
      await tester.pumpAndSettle();

      expect(camera.inicializacoes, 1);
      expect(gps.assinaturas, 1);
      expect(find.byKey(CapturePage.continueKey), findsNothing);
    });

    testWidgets('a captura observa o GPS com pedirPermissao true', (
      tester,
    ) async {
      final gps = _RecordingLocationService();
      await _abrirCaptura(tester, camera: camera, location: gps);

      expect(gps.pedidosRecebidos, [true]);
    });

    testWidgets('com o texto já aceito, inicia direto ao entrar', (
      tester,
    ) async {
      await _abrirCaptura(tester, camera: camera, location: location);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(camera.inicializacoes, 1);

      await tester.tap(find.byKey(MapPage.registerCtaKey));
      await tester.pumpAndSettle();

      expect(find.byKey(CapturePage.continueKey), findsNothing);
      expect(camera.inicializacoes, 2);
    });

    testWidgets('câmera negada: tentar de novo e abrir configurações', (
      tester,
    ) async {
      camera.estadoAposInicializar = const CameraPermissaoNegada();
      await _abrirCaptura(tester, camera: camera, location: location);

      expect(find.textContaining('Sem permissão para usar a câmera'), findsOne);
      await tester.tap(find.text('Tentar novamente'));
      await tester.pumpAndSettle();
      expect(camera.inicializacoes, 2);

      await tester.tap(find.text('Abrir configurações'));
      await tester.pump();
      expect(camera.aberturasDeConfiguracoes, 1);
      expect(_shutterEnabled(tester), isFalse);
    });

    testWidgets('câmera negada permanentemente: só abrir configurações', (
      tester,
    ) async {
      camera.estadoAposInicializar = const CameraPermissaoNegadaPermanente();
      await _abrirCaptura(tester, camera: camera, location: location);

      expect(find.textContaining('acesso à câmera está bloqueado'), findsOne);
      expect(find.text('Tentar novamente'), findsNothing);
      await tester.tap(find.text('Abrir configurações'));
      await tester.pump();
      expect(camera.aberturasDeConfiguracoes, 1);
    });

    testWidgets('câmera indisponível: mensagem, e a galeria segue disponível', (
      tester,
    ) async {
      camera.estadoAposInicializar = const CameraIndisponivel();
      final gallery = FakeGalleryPicker(resultado: jpegParaTestes(9));
      await _abrirCaptura(
        tester,
        camera: camera,
        location: location,
        gallery: gallery,
      );
      await _emitir(tester, location, _pronto);

      expect(find.textContaining('câmera não está disponível'), findsOneWidget);
      await tester.tap(find.byTooltip('Escolher da galeria'));
      await tester.pumpAndSettle();

      expect(gallery.aberturas, 1);
      expect(find.byType(DetailsPage), findsOneWidget);
    });

    testWidgets('localização negada: tentar de novo assina outra vez', (
      tester,
    ) async {
      final gps = _RecordingLocationService();
      await _abrirCaptura(tester, camera: camera, location: gps);
      gps.emitir(const LocationPermissaoNegada());
      await tester.pump();

      expect(find.textContaining('Sem permissão de localização'), findsOne);
      expect(_shutterEnabled(tester), isFalse);
      await tester.tap(find.text('Tentar de novo'));
      await tester.pump();

      expect(gps.assinaturas, 2);
      expect(gps.cancelamentos, 1);
      expect(find.text('Obtendo localização…'), findsOneWidget);
    });

    for (final (nome, estado) in <(String, LocationState)>[
      ('negada permanentemente', const LocationPermissaoNegadaPermanente()),
      ('serviço desligado', const LocationServicoDesligado()),
    ]) {
      testWidgets('localização $nome: abrir configurações', (tester) async {
        final gps = _RecordingLocationService();
        await _abrirCaptura(tester, camera: camera, location: gps);
        gps.emitir(estado);
        await tester.pump();

        await tester.tap(find.text('Abrir configurações'));
        await tester.pump();

        expect(gps.aberturasDeConfiguracoes, 1);
        expect(find.text('Tentar de novo'), findsOneWidget);
        expect(_shutterEnabled(tester), isFalse);
      });
    }

    testWidgets('localização indisponível: tentar de novo', (tester) async {
      final gps = _RecordingLocationService();
      await _abrirCaptura(tester, camera: camera, location: gps);
      gps.emitir(const LocationIndisponivel());
      await tester.pump();

      expect(find.text('Não foi possível obter sua localização.'), findsOne);
      expect(find.text('Abrir configurações'), findsNothing);
      await tester.tap(find.text('Tentar de novo'));
      await tester.pump();

      expect(gps.assinaturas, 2);
    });
  });

  group('layout e GPS (AC-8)', () {
    testWidgets('mostra os textos da tela 02 e o preview', (tester) async {
      await _abrirCaptura(tester, camera: camera, location: location);

      expect(find.text('Cancelar'), findsOneWidget);
      expect(find.text('Nova ocorrência'), findsOneWidget);
      expect(find.text('1 de 3'), findsOneWidget);
      expect(find.byKey(const Key('fake-camera-preview')), findsOneWidget);
      expect(
        find.text('Enquadre o problema dentro das marcas'),
        findsOneWidget,
      );
      expect(
        find.text('Sem cadastro. Você pode se identificar depois.'),
        findsOneWidget,
      );
    });

    testWidgets('pill vai de "Obtendo…" a "Local capturado" com a precisão', (
      tester,
    ) async {
      await _abrirCaptura(tester, camera: camera, location: location);
      expect(find.text('Obtendo localização…'), findsOneWidget);

      await _emitir(tester, location, _pronto);

      expect(find.text('Obtendo localização…'), findsNothing);
      expect(find.text('Local capturado · precisão ±8 m'), findsOneWidget);
    });
  });

  group('obturador (AC-9)', () {
    testWidgets('desabilitado sem GPS pronto e habilita com ele', (
      tester,
    ) async {
      await _abrirCaptura(tester, camera: camera, location: location);

      expect(_shutterEnabled(tester), isFalse);
      await tester.tap(_shutter);
      await tester.pump();
      expect(camera.capturas, 0);

      await _emitir(tester, location, _pronto);
      expect(_shutterEnabled(tester), isTrue);
    });

    testWidgets('desabilitado sem o preview pronto', (tester) async {
      camera.estadoAposInicializar = const CameraIndisponivel();
      await _abrirCaptura(tester, camera: camera, location: location);
      await _emitir(tester, location, _pronto);

      expect(_shutterEnabled(tester), isFalse);
      await tester.tap(_shutter);
      await tester.pump();
      expect(camera.capturas, 0);
    });

    testWidgets('dois toques geram uma foto e uma navegação', (tester) async {
      await _abrirCaptura(tester, camera: camera, location: location);
      await _emitir(tester, location, _pronto);

      await tester.tap(_shutter);
      await tester.tap(_shutter);
      await tester.pumpAndSettle();

      expect(camera.capturas, 1);
      expect(find.byType(DetailsPage), findsOneWidget);
      // Um único push: um voltar devolve a captura.
      await tester.tap(find.byTooltip('Voltar'));
      await tester.pumpAndSettle();
      expect(find.byType(DetailsPage), findsNothing);
      expect(find.byType(CapturePage), findsOneWidget);
    });

    testWidgets('foto, coordenada e precisão vão para o rascunho', (
      tester,
    ) async {
      camera.bytesCapturados = jpegParaTestes(9);
      await _abrirCaptura(tester, camera: camera, location: location);
      await _emitir(tester, location, _pronto);

      await tester.tap(_shutter);
      await tester.pumpAndSettle();

      final draft = _container(tester).read(reportDraftControllerProvider);
      expect(draft.fotos, [jpegParaTestes(9)]);
      expect(draft.coordenada, _coordenada);
      expect(draft.precisaoMetros, 8.4);
      expect(draft.origemLocalizacao, OrigemLocalizacao.gps);
    });

    testWidgets('erro de captura mostra aviso sem texto cru e reabilita', (
      tester,
    ) async {
      camera.erroNaCaptura = StateError('detalhe-interno-do-plugin');
      await _abrirCaptura(tester, camera: camera, location: location);
      await _emitir(tester, location, _pronto);

      await tester.tap(_shutter);
      await tester.pumpAndSettle();

      expect(
        find.text('Não foi possível tirar a foto. Tente novamente.'),
        findsOneWidget,
      );
      expect(find.textContaining('detalhe-interno'), findsNothing);
      expect(find.byType(DetailsPage), findsNothing);
      expect(
        _container(tester).read(reportDraftControllerProvider).sujo,
        false,
      );
      expect(_shutterEnabled(tester), isTrue);

      camera.erroNaCaptura = null;
      await tester.tap(_shutter);
      await tester.pumpAndSettle();
      expect(find.byType(DetailsPage), findsOneWidget);
    });

    testWidgets(
      'ao avançar, solta a câmera e cancela o GPS; ao voltar reabre',
      (tester) async {
        final gps = _RecordingLocationService();
        await _abrirCaptura(tester, camera: camera, location: gps);
        gps.emitir(_pronto);
        await tester.pump();

        await tester.tap(_shutter);
        await tester.pumpAndSettle();

        expect(gps.cancelamentos, 1);
        expect(camera.liberacoes, 1);

        await tester.tap(find.byTooltip('Voltar'));
        await tester.pumpAndSettle();

        expect(camera.inicializacoes, 2);
        // A coordenada do rascunho vale: sem nova assinatura do GPS.
        expect(gps.assinaturas, 1);
        expect(find.text('Local capturado · precisão ±8 m'), findsOneWidget);
        expect(_shutterEnabled(tester), isTrue);
      },
    );
  });

  group('fotos: validação, limite e miniaturas (AC-18)', () {
    testWidgets('foto da câmera fora de JPEG/PNG é recusada com aviso e não '
        'avança', (tester) async {
      camera.bytesCapturados = Uint8List.fromList([7, 8, 9]);
      await _abrirCaptura(tester, camera: camera, location: location);
      await _emitir(tester, location, _pronto);

      await tester.tap(_shutter);
      await tester.pumpAndSettle();

      expect(
        find.text(FalhaValidacaoFoto.formatoNaoSuportado.mensagem),
        findsOneWidget,
      );
      expect(find.byType(DetailsPage), findsNothing);
      expect(
        _container(tester).read(reportDraftControllerProvider).fotos,
        isEmpty,
      );
      expect(_shutterEnabled(tester), isTrue);
    });

    testWidgets('foto da galeria acima de 10 MiB é recusada com aviso', (
      tester,
    ) async {
      final gallery = FakeGalleryPicker(
        resultado: jpegComTamanhoParaTestes(maxBytesPorFoto + 1),
      );
      await _abrirCaptura(
        tester,
        camera: camera,
        location: location,
        gallery: gallery,
      );
      await _emitir(tester, location, _pronto);

      await tester.tap(find.byTooltip('Escolher da galeria'));
      await tester.pumpAndSettle();

      expect(
        find.text(FalhaValidacaoFoto.grandeDemais.mensagem),
        findsOneWidget,
      );
      expect(find.byType(DetailsPage), findsNothing);
      expect(
        _container(tester).read(reportDraftControllerProvider).fotos,
        isEmpty,
      );
    });

    testWidgets('voltando de Detalhes aparecem a miniatura e o Continuar; '
        'tirar outra foto soma duas', (tester) async {
      await _abrirCaptura(tester, camera: camera, location: location);
      await _emitir(tester, location, _pronto);
      expect(find.byKey(FotoMiniaturas.contadorKey), findsNothing);

      await tester.tap(_shutter);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Voltar'));
      await tester.pumpAndSettle();

      expect(find.byType(CapturePage), findsOneWidget);
      expect(find.byKey(FotoMiniaturas.removerKey(0)), findsOneWidget);
      expect(find.byKey(FotoMiniaturas.addKey), findsNothing);
      expect(find.byKey(CapturePage.advanceKey), findsOneWidget);

      await tester.tap(_shutter);
      await tester.pumpAndSettle();
      expect(find.byType(DetailsPage), findsOneWidget);
      expect(
        _container(tester).read(reportDraftControllerProvider).fotos,
        hasLength(2),
      );
    });

    testWidgets('"Continuar" na captura abre Detalhes com as fotos', (
      tester,
    ) async {
      await _abrirCaptura(tester, camera: camera, location: location);
      await _emitir(tester, location, _pronto);
      await tester.tap(_shutter);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Voltar'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(CapturePage.advanceKey));
      await tester.pumpAndSettle();

      expect(find.byType(DetailsPage), findsOneWidget);
    });

    testWidgets('a 6ª foto é bloqueada com aviso, na câmera e na galeria', (
      tester,
    ) async {
      final gallery = FakeGalleryPicker(resultado: jpegParaTestes(5));
      await _abrirCaptura(
        tester,
        camera: camera,
        location: location,
        gallery: gallery,
      );
      await _emitir(tester, location, _pronto);
      for (var i = 0; i < 5; i++) {
        await tester.tap(_shutter);
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Voltar'));
        await tester.pumpAndSettle();
      }
      expect(camera.capturas, 5);

      await tester.tap(_shutter);
      await tester.pumpAndSettle();
      expect(
        find.text(FalhaValidacaoFoto.limiteDeFotos.mensagem),
        findsOneWidget,
      );
      expect(camera.capturas, 5);
      expect(find.byType(DetailsPage), findsNothing);

      await tester.tap(find.byTooltip('Escolher da galeria'));
      await tester.pumpAndSettle();
      expect(find.byType(DetailsPage), findsNothing);
      expect(
        _container(tester).read(reportDraftControllerProvider).fotos,
        hasLength(5),
      );
    });

    testWidgets('remover uma foto na captura mantém as outras e libera o '
        'limite', (tester) async {
      await _abrirCaptura(tester, camera: camera, location: location);
      await _emitir(tester, location, _pronto);
      for (var i = 0; i < 2; i++) {
        await tester.tap(_shutter);
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Voltar'));
        await tester.pumpAndSettle();
      }

      await tester.tap(find.byKey(FotoMiniaturas.removerKey(0)));
      await tester.pumpAndSettle();

      expect(
        _container(tester).read(reportDraftControllerProvider).fotos,
        hasLength(1),
      );
      expect(find.byKey(FotoMiniaturas.removerKey(1)), findsNothing);
    });

    testWidgets('remover a última foto na captura relê o GPS', (tester) async {
      final gps = _RecordingLocationService();
      await _abrirCaptura(tester, camera: camera, location: gps);
      gps.emitir(_pronto);
      await tester.pump();
      await tester.tap(_shutter);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Voltar'));
      await tester.pumpAndSettle();
      expect(gps.assinaturas, 1);

      await tester.tap(find.byKey(FotoMiniaturas.removerKey(0)));
      await tester.pumpAndSettle();

      final draft = _container(tester).read(reportDraftControllerProvider);
      expect(draft.fotos, isEmpty);
      expect(draft.coordenada, isNull);
      expect(gps.assinaturas, 2);
      expect(find.byKey(CapturePage.advanceKey), findsNothing);
    });
  });

  group('remover a última foto relê a localização (AC-15)', () {
    const outroLugar = Coordenada(latitude: -30.1, longitude: -51.3);

    testWidgets('mantém categoria e descrição, assina o GPS de novo e a nova '
        'coordenada vale', (tester) async {
      final gps = _RecordingLocationService();
      await _abrirCaptura(tester, camera: camera, location: gps);
      gps.emitir(_pronto);
      await tester.pump();
      await tester.tap(_shutter);
      await tester.pumpAndSettle();
      expect(find.byType(DetailsPage), findsOneWidget);
      expect(gps.assinaturas, 1);

      _container(tester).read(reportDraftControllerProvider.notifier)
        ..definirCategoria(kFixturesCategorias.last)
        ..definirDescricao('Descrição mantida');
      await tester.pump();

      await tester.tap(find.byKey(FotoMiniaturas.removerKey(0)));
      await tester.pumpAndSettle();

      // De volta à captura: categoria e descrição ficam, o local velho não.
      expect(find.byType(CapturePage), findsOneWidget);
      var draft = _container(tester).read(reportDraftControllerProvider);
      expect(draft.fotos, isEmpty);
      expect(draft.categoria, kFixturesCategorias.last);
      expect(draft.descricao, 'Descrição mantida');
      expect(draft.coordenada, isNull);
      // A captura assinou o GPS de novo e espera a leitura.
      expect(gps.assinaturas, 2);
      expect(find.text('Obtendo localização…'), findsOneWidget);
      expect(_shutterEnabled(tester), isFalse);

      gps.emitir(
        const LocationPronto(coordenada: outroLugar, precisaoMetros: 5),
      );
      await tester.pump();
      expect(_shutterEnabled(tester), isTrue);
      await tester.tap(_shutter);
      await tester.pumpAndSettle();

      expect(find.byType(DetailsPage), findsOneWidget);
      draft = _container(tester).read(reportDraftControllerProvider);
      expect(draft.coordenada, outroLugar);
      expect(draft.precisaoMetros, 5);
      expect(draft.categoria, kFixturesCategorias.last);
      expect(draft.descricao, 'Descrição mantida');
    });
  });

  group('galeria e flash (AC-10)', () {
    testWidgets('imagem escolhida vai para o rascunho e avança', (
      tester,
    ) async {
      final gallery = FakeGalleryPicker(resultado: pngMagicParaTestes(5));
      await _abrirCaptura(
        tester,
        camera: camera,
        location: location,
        gallery: gallery,
      );
      await _emitir(tester, location, _pronto);

      await tester.tap(find.byTooltip('Escolher da galeria'));
      await tester.pumpAndSettle();

      final draft = _container(tester).read(reportDraftControllerProvider);
      expect(draft.fotos, [pngMagicParaTestes(5)]);
      expect(draft.coordenada, _coordenada);
      expect(camera.capturas, 0);
      expect(find.byType(DetailsPage), findsOneWidget);
    });

    testWidgets('cancelar o seletor não muda nada', (tester) async {
      final gallery = FakeGalleryPicker();
      await _abrirCaptura(
        tester,
        camera: camera,
        location: location,
        gallery: gallery,
      );
      await _emitir(tester, location, _pronto);

      await tester.tap(find.byTooltip('Escolher da galeria'));
      await tester.pumpAndSettle();

      expect(gallery.aberturas, 1);
      expect(find.byType(DetailsPage), findsNothing);
      expect(
        _container(tester).read(reportDraftControllerProvider).sujo,
        false,
      );
      expect(_shutterEnabled(tester), isTrue);
    });

    testWidgets(
      'adquirindo a localização: "Aguardando…" e não abre o seletor',
      (tester) async {
        final gallery = FakeGalleryPicker(resultado: Uint8List.fromList([1]));
        await _abrirCaptura(
          tester,
          camera: camera,
          location: location,
          gallery: gallery,
        );

        await tester.tap(find.byTooltip('Escolher da galeria'));
        await tester.pumpAndSettle();

        expect(find.text('Aguardando a localização para continuar.'), findsOne);
        expect(gallery.aberturas, 0);
        expect(find.byType(DetailsPage), findsNothing);
      },
    );

    for (final (nome, estado, mensagem) in <(String, LocationState, String)>[
      (
        'negada',
        const LocationPermissaoNegada(),
        'Permita a localização para continuar.',
      ),
      (
        'negada permanentemente',
        const LocationPermissaoNegadaPermanente(),
        'Ative a permissão de localização nas configurações do aparelho para '
            'continuar.',
      ),
      (
        'serviço desligado',
        const LocationServicoDesligado(),
        'Ligue a localização do aparelho para continuar.',
      ),
      (
        'indisponível',
        const LocationIndisponivel(),
        'Não foi possível obter sua localização. Toque em Tentar de novo para '
            'continuar.',
      ),
    ]) {
      testWidgets('localização $nome: mensagem específica, sem "Aguardando"', (
        tester,
      ) async {
        final gps = _RecordingLocationService();
        final gallery = FakeGalleryPicker(resultado: Uint8List.fromList([1]));
        await _abrirCaptura(
          tester,
          camera: camera,
          location: gps,
          gallery: gallery,
        );
        gps.emitir(estado);
        await tester.pump();

        await tester.tap(find.byTooltip('Escolher da galeria'));
        await tester.pump();

        expect(find.text(mensagem), findsOneWidget);
        expect(find.textContaining('Aguardando'), findsNothing);
        expect(gallery.aberturas, 0);
        expect(find.byType(DetailsPage), findsNothing);
      });
    }

    testWidgets('antes do Continuar a galeria manda tocar em Continuar', (
      tester,
    ) async {
      final gallery = FakeGalleryPicker(resultado: Uint8List.fromList([1]));
      await _abrirCaptura(
        tester,
        camera: camera,
        location: location,
        gallery: gallery,
        continuar: false,
      );

      await tester.tap(find.byTooltip('Escolher da galeria'));
      await tester.pump();

      expect(
        find.text('Toque em Continuar para permitir a localização.'),
        findsOneWidget,
      );
      expect(gallery.aberturas, 0);
    });

    testWidgets('GPS some durante a escolha: não avança nem grava a foto', (
      tester,
    ) async {
      final gps = _RecordingLocationService();
      final gallery = _DeferredGallery();
      await _abrirCaptura(
        tester,
        camera: camera,
        location: gps,
        gallery: gallery,
      );
      gps.emitir(_pronto);
      await tester.pump();

      await tester.tap(find.byTooltip('Escolher da galeria'));
      await tester.pump();
      expect(gallery.aberturas, 1);

      // Enquanto o seletor está aberto o GPS falha.
      gps.emitir(const LocationIndisponivel());
      await tester.pump();
      gallery.completer.complete(Uint8List.fromList([4, 5]));
      await tester.pumpAndSettle();

      expect(find.text(CapturePage.noLocationMessage), findsOneWidget);
      expect(find.byType(DetailsPage), findsNothing);
      expect(find.byType(CapturePage), findsOneWidget);
      final draft = _container(tester).read(reportDraftControllerProvider);
      expect(draft.fotos, isEmpty);
      expect(draft.sujo, isFalse);
    });

    testWidgets('flash alterna os três modos com rótulo semântico', (
      tester,
    ) async {
      await _abrirCaptura(tester, camera: camera, location: location);

      expect(find.byTooltip('Flash desligado'), findsOneWidget);
      await tester.tap(find.byTooltip('Flash desligado'));
      await tester.pump();
      expect(find.byTooltip('Flash automático'), findsOneWidget);
      await tester.tap(find.byTooltip('Flash automático'));
      await tester.pump();
      expect(find.byTooltip('Flash ligado'), findsOneWidget);
      await tester.tap(find.byTooltip('Flash ligado'));
      await tester.pump();
      expect(find.byTooltip('Flash desligado'), findsOneWidget);
    });

    testWidgets('sem modos de flash o controle some', (tester) async {
      camera.estadoAposInicializar = const CameraPronta();
      await _abrirCaptura(tester, camera: camera, location: location);

      expect(find.byIcon(Icons.flash_off), findsNothing);
      expect(find.byIcon(Icons.flash_auto), findsNothing);
      expect(find.byIcon(Icons.flash_on), findsNothing);
    });
  });

  group('cancelar e voltar (AC-12)', () {
    testWidgets('sem rascunho sujo volta direto ao mapa', (tester) async {
      await _abrirCaptura(tester, camera: camera, location: location);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(find.text('Descartar ocorrência?'), findsNothing);
      expect(find.byType(CapturePage), findsNothing);
      expect(find.byType(MapPage), findsOneWidget);
    });

    testWidgets('com rascunho sujo pede confirmação; Manter mantém tudo', (
      tester,
    ) async {
      await _abrirCaptura(tester, camera: camera, location: location);
      _container(tester)
          .read(reportDraftControllerProvider.notifier)
          .definirDescricao('Buraco na rua');
      await tester.pump();

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.text('Descartar ocorrência?'), findsOneWidget);

      await tester.tap(find.text('Manter'));
      await tester.pumpAndSettle();

      expect(find.byType(CapturePage), findsOneWidget);
      expect(
        _container(tester).read(reportDraftControllerProvider).descricao,
        'Buraco na rua',
      );
    });

    testWidgets('Descartar limpa o rascunho e volta ao mapa', (tester) async {
      await _abrirCaptura(tester, camera: camera, location: location);
      final container = _container(tester);
      container
          .read(reportDraftControllerProvider.notifier)
          .definirDescricao('Buraco na rua');
      await tester.pump();

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Descartar'));
      await tester.pumpAndSettle();

      expect(container.read(reportDraftControllerProvider).sujo, isFalse);
      expect(find.byType(CapturePage), findsNothing);
      expect(find.byType(MapPage), findsOneWidget);
    });

    testWidgets('voltar do sistema sem rascunho sujo sai direto', (
      tester,
    ) async {
      await _abrirCaptura(tester, camera: camera, location: location);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('Descartar ocorrência?'), findsNothing);
      expect(find.byType(MapPage), findsOneWidget);
    });

    testWidgets('voltar do sistema com rascunho sujo pede confirmação', (
      tester,
    ) async {
      await _abrirCaptura(tester, camera: camera, location: location);
      _container(tester)
          .read(reportDraftControllerProvider.notifier)
          .definirDescricao('Buraco na rua');
      await tester.pump();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('Descartar ocorrência?'), findsOneWidget);
      expect(find.byType(CapturePage), findsOneWidget);

      await tester.tap(find.text('Descartar'));
      await tester.pumpAndSettle();
      expect(find.byType(MapPage), findsOneWidget);
    });
  });

  group('ciclo de vida (AC-11)', () {
    testWidgets('ao sair, solta a câmera e cancela o GPS', (tester) async {
      final gps = _RecordingLocationService();
      await _abrirCaptura(tester, camera: camera, location: gps);
      expect(gps.cancelamentos, 0);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(camera.liberacoes, greaterThanOrEqualTo(1));
      expect(gps.cancelamentos, 1);
    });
  });

  group('acessibilidade (AC-24)', () {
    testWidgets('semântica e alvos de toque', (tester) async {
      final handle = tester.ensureSemantics();
      await _abrirCaptura(tester, camera: camera, location: location);
      await _emitir(tester, location, _pronto);

      expect(find.bySemanticsLabel('Tirar foto'), findsOneWidget);
      expect(find.bySemanticsLabel('Etapa 1 de 3'), findsOneWidget);
      expect(find.byTooltip('Escolher da galeria'), findsOneWidget);
      expect(find.byTooltip('Flash desligado'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Local capturado · precisão ±8 m'),
        findsOneWidget,
      );

      final shutter = tester.getSize(_shutter);
      expect(shutter.width, 76);
      for (final alvo in [
        find.widgetWithIcon(IconButton, Icons.photo_library_outlined),
        find.widgetWithIcon(IconButton, Icons.flash_off),
        find.widgetWithText(TextButton, 'Cancelar'),
      ]) {
        final size = tester.getSize(alvo);
        expect(size.width, greaterThanOrEqualTo(48));
        expect(size.height, greaterThanOrEqualTo(48));
      }
      handle.dispose();
    });

    for (final (nome, escala) in <(String, double)>[
      ('permissões explicadas', 1.3),
      ('preview e GPS prontos', 1.3),
      ('câmera e localização com falha', 1.3),
      ('permissões explicadas', 2.0),
      ('preview e GPS prontos', 2.0),
      ('câmera e localização com falha', 2.0),
    ]) {
      testWidgets('360x640 com texto ${escala}x sem overflow: $nome', (
        tester,
      ) async {
        if (nome == 'câmera e localização com falha') {
          camera.estadoAposInicializar = const CameraPermissaoNegada();
        }
        await _abrirCaptura(
          tester,
          camera: camera,
          location: location,
          size: kSmallPhoneScreen,
          textScale: escala,
          continuar: nome != 'permissões explicadas',
        );
        if (nome == 'preview e GPS prontos') {
          await _emitir(tester, location, _pronto);
        }
        if (nome == 'câmera e localização com falha') {
          await _emitir(tester, location, const LocationServicoDesligado());
        }

        expect(tester.takeException(), isNull);
        expect(
          find.text('Sem cadastro. Você pode se identificar depois.'),
          findsOneWidget,
        );
      });
    }
  });
}
