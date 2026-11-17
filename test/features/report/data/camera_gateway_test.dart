import 'package:camera/camera.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:repara/features/report/data/camera_gateway.dart';
import 'package:repara/features/report/data/camera_session.dart';

const _traseira = CameraDescription(
  name: '0',
  lensDirection: CameraLensDirection.back,
  sensorOrientation: 90,
);
const _frontal = CameraDescription(
  name: '1',
  lensDirection: CameraLensDirection.front,
  sensorOrientation: 270,
);

class _MockController extends Mock implements CameraController {}

void main() {
  setUpAll(() => registerFallbackValue(FlashMode.off));

  group('abrir', () {
    late _MockController controller;
    late List<({CameraDescription camera, ResolutionPreset preset, bool audio})>
    criacoes;

    setUp(() {
      controller = _MockController();
      criacoes =
          <({CameraDescription camera, ResolutionPreset preset, bool audio})>[];
      when(controller.initialize).thenAnswer((_) async {});
      when(controller.dispose).thenAnswer((_) async {});
      when(() => controller.setFlashMode(any())).thenAnswer((_) async {});
    });

    PluginCameraGateway gateway({
      List<CameraDescription> cameras = const [_frontal, _traseira],
      Future<List<CameraDescription>> Function()? listar,
    }) => PluginCameraGateway(
      listarCameras: listar ?? () async => cameras,
      criarController: (camera, preset, {required enableAudio}) {
        criacoes.add((camera: camera, preset: preset, audio: enableAudio));
        return controller;
      },
    );

    test(
      'cria o controller da traseira SEM áudio e com resolução alta',
      () async {
        await gateway().abrir();

        expect(criacoes, hasLength(1));
        expect(criacoes.single.camera, _traseira);
        expect(
          criacoes.single.audio,
          isFalse,
        ); // nunca pede microfone (ADR-002)
        expect(criacoes.single.preset, ResolutionPreset.high);
        verify(controller.initialize).called(1);
      },
    );

    test(
      'expõe sempre os três modos de flash, sem sondar o hardware',
      () async {
        final ativa = await gateway().abrir();

        expect(ativa.modosFlash, const [
          ModoFlash.desligado,
          ModoFlash.automatico,
          ModoFlash.ligado,
        ]);
        // Única chamada: `off`, para o hardware bater com "desligado".
        final modos = verify(() => controller.setFlashMode(captureAny()))
            .captured;
        expect(modos, [FlashMode.off]);
      },
    );

    test('falha ao forçar flash off não derruba a abertura (Exception e '
        'Error)', () async {
      when(() => controller.setFlashMode(any()))
          .thenThrow(CameraException('setFlashModeFailed', 'texto interno'));
      expect(await gateway().abrir(), isA<CameraAtiva>());

      when(() => controller.setFlashMode(any())).thenThrow(StateError('x'));
      expect(await gateway().abrir(), isA<CameraAtiva>());

      verifyNever(controller.dispose);
    });

    test('liberar descarta o controller', () async {
      final ativa = await gateway().abrir();

      await ativa.liberar();

      verify(controller.dispose).called(1);
    });

    test('sem câmeras: indisponivel e nada é criado', () async {
      final erro = await _falhaDe(gateway(cameras: const []).abrir());

      expect(erro, FalhaCamera.indisponivel);
      expect(criacoes, isEmpty);
    });

    test('permissão negada na inicialização: traduz e descarta', () async {
      when(controller.initialize)
          .thenThrow(CameraException('CameraAccessDenied', 'texto interno'));

      final erro = await _falhaDe(gateway().abrir());

      expect(erro, FalhaCamera.permissaoNegada);
      verify(controller.dispose).called(1);
    });

    test('Error (não Exception) na inicialização vira indisponivel', () async {
      when(controller.initialize).thenThrow(StateError('interno'));

      expect(await _falhaDe(gateway().abrir()), FalhaCamera.indisponivel);
      verify(controller.dispose).called(1);
    });

    test(
      'UnsupportedError ao listar câmeras (web) vira indisponivel',
      () async {
        final erro = await _falhaDe(
          gateway(listar: () async => throw UnsupportedError('web')).abrir(),
        );

        expect(erro, FalhaCamera.indisponivel);
      },
    );

    test('erro no dispose não esconde o erro da abertura', () async {
      when(controller.initialize)
          .thenThrow(CameraException('CameraAccessDenied', null));
      when(controller.dispose).thenThrow(StateError('dispose'));

      expect(await _falhaDe(gateway().abrir()), FalhaCamera.permissaoNegada);
    });
  });

  group('abrirConfiguracoes', () {
    test('chama a abertura das configurações do app', () async {
      var chamadas = 0;
      final gateway = PluginCameraGateway(
        abrirConfiguracoesDoApp: () async {
          chamadas++;
          return true;
        },
      );

      await gateway.abrirConfiguracoes();

      expect(chamadas, 1);
    });

    test('Error do plugin (sem suporte) é engolido: melhor esforço', () async {
      final gateway = PluginCameraGateway(
        abrirConfiguracoesDoApp: () async => throw UnsupportedError('web'),
      );

      await gateway.abrirConfiguracoes();
    });
  });

  group('escolherTraseira', () {
    test('prefere a câmera traseira', () {
      expect(
        PluginCameraGateway.escolherTraseira(const [_frontal, _traseira]),
        _traseira,
      );
    });

    test('sem traseira, usa a primeira disponível', () {
      expect(PluginCameraGateway.escolherTraseira(const [_frontal]), _frontal);
    });

    test('sem câmeras, devolve null', () {
      expect(PluginCameraGateway.escolherTraseira(const []), isNull);
    });
  });

  group('traduzirErro', () {
    FalhaCamera falhaDe(Object erro) =>
        PluginCameraGateway.traduzirErro(erro).falha;

    test('CameraAccessDenied vira permissão negada', () {
      expect(
        falhaDe(CameraException('CameraAccessDenied', 'texto interno')),
        FalhaCamera.permissaoNegada,
      );
    });

    test('negada sem diálogo ou restrita vira negada permanente', () {
      expect(
        falhaDe(CameraException('CameraAccessDeniedWithoutPrompt', null)),
        FalhaCamera.permissaoNegadaPermanente,
      );
      expect(
        falhaDe(CameraException('CameraAccessRestricted', null)),
        FalhaCamera.permissaoNegadaPermanente,
      );
    });

    test('outros códigos e erros viram indisponivel', () {
      expect(
        falhaDe(CameraException('cameraPermission', 'x')),
        FalhaCamera.indisponivel,
      );
      expect(
        falhaDe(CameraException('AudioAccessDenied', 'x')),
        FalhaCamera.indisponivel,
      );
      expect(falhaDe(StateError('x')), FalhaCamera.indisponivel);
    });

    test('mantém uma exceção já traduzida', () {
      const original = CameraGatewayException(FalhaCamera.permissaoNegada);

      expect(PluginCameraGateway.traduzirErro(original), same(original));
    });

    test('a exceção traduzida não carrega o texto do plugin', () {
      final traduzida = PluginCameraGateway.traduzirErro(
        CameraException('x', 'segredo-interno'),
      );

      expect(traduzida.toString(), isNot(contains('segredo-interno')));
    });
  });
}

/// A [FalhaCamera] com que [abertura] falha (e só ela: sem texto cru).
Future<FalhaCamera> _falhaDe(Future<CameraAtiva> abertura) async {
  try {
    await abertura;
  } on CameraGatewayException catch (erro) {
    return erro.falha;
  }
  fail('era esperada uma CameraGatewayException');
}
