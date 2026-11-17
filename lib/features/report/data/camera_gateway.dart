import 'package:camera/camera.dart';
import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';
import 'package:repara/features/report/data/camera_session.dart';
import 'package:repara/features/report/data/foto_temporaria.dart';

/// Falhas do plugin de câmera, já traduzidas.
enum FalhaCamera { permissaoNegada, permissaoNegadaPermanente, indisponivel }

/// Erro tipado do gateway de câmera (sem detalhes do plugin).
final class CameraGatewayException implements Exception {
  const CameraGatewayException(this.falha);

  final FalhaCamera falha;

  @override
  String toString() => 'CameraGatewayException($falha)';
}

/// Câmera aberta (controller inicializado) atrás do gateway.
abstract interface class CameraAtiva {
  /// Widget do preview.
  Widget preview();

  /// Modos de flash oferecidos. O gateway real sempre devolve os três (o
  /// plugin não informa se há flash); vazio só em fontes que saibam que não
  /// há flash.
  List<ModoFlash> get modosFlash;

  Future<void> definirFlash(ModoFlash modo);

  /// Tira a foto. O arquivo temporário resultante deve ser consumido
  /// ([FotoTemporaria.consumir]) por quem chamou.
  Future<FotoTemporaria> tirarFoto();

  /// Libera o controller (dispose).
  Future<void> liberar();
}

/// Fronteira fina com o plugin `camera`, para isolá-lo nos testes.
abstract interface class CameraGateway {
  /// Escolhe a câmera traseira, cria o controller (sempre `enableAudio:
  /// false`) e o inicializa; o plugin pede a permissão aqui. Falhas chegam
  /// como [CameraGatewayException].
  Future<CameraAtiva> abrir();

  /// Abre as configurações do app no sistema. Melhor esforço: nunca lança.
  Future<void> abrirConfiguracoes();
}

/// Lista as câmeras do aparelho (injetável para teste).
typedef ListarCameras = Future<List<CameraDescription>> Function();

/// Cria o controller (injetável para teste).
typedef CriarCameraController = CameraController Function(
  CameraDescription camera,
  ResolutionPreset resolucao, {
  required bool enableAudio,
});

/// Abre as configurações do app (injetável para teste).
typedef AbrirConfiguracoesDoApp = Future<bool> Function();

/// Única criação de `CameraController` do app (guardada pelo
/// `privacy_guard_test`).
CameraController _controllerReal(
  CameraDescription camera,
  ResolutionPreset resolucao, {
  required bool enableAudio,
}) => CameraController(camera, resolucao, enableAudio: enableAudio);

/// Implementação real, sobre `CameraController`.
final class PluginCameraGateway implements CameraGateway {
  /// Os parâmetros existem só para teste; os padrões usam o plugin real.
  const PluginCameraGateway({
    this._listarCameras = availableCameras,
    this._criarController = _controllerReal,
    this._abrirConfiguracoesDoApp = Geolocator.openAppSettings,
  });

  final ListarCameras _listarCameras;
  final CriarCameraController _criarController;
  final AbrirConfiguracoesDoApp _abrirConfiguracoesDoApp;

  /// Modos de flash sempre oferecidos. O `camera` 0.12.2 não informa se o
  /// aparelho tem flash e uma sonda com `setFlashMode` mexe no hardware e dá
  /// falso positivo (a única chamada na abertura é `FlashMode.off`, para
  /// alinhar o hardware ao estado "desligado"); então a UI recebe os três modos e o AC-10 ("só aparece
  /// se houver flash") fica como limitação a validar em aparelho físico
  /// (ADR-002).
  static const List<ModoFlash> modosDeFlash = <ModoFlash>[
    ModoFlash.desligado,
    ModoFlash.automatico,
    ModoFlash.ligado,
  ];

  /// Escolhe a câmera traseira (ou a primeira disponível, se não houver).
  /// Devolve `null` se a lista estiver vazia.
  @visibleForTesting
  static CameraDescription? escolherTraseira(List<CameraDescription> cameras) {
    for (final camera in cameras) {
      if (camera.lensDirection == CameraLensDirection.back) {
        return camera;
      }
    }
    return cameras.isEmpty ? null : cameras.first;
  }

  /// Traduz [CameraException] pelo código; o texto original é descartado.
  ///
  /// `...WithoutPrompt`/`...Restricted` (iOS) só se resolvem nas
  /// configurações. No Android o CameraX só informa `CameraAccessDenied`, sem
  /// distinguir "negada permanentemente" (pendência de aparelho).
  @visibleForTesting
  static CameraGatewayException traduzirErro(Object erro) {
    if (erro is CameraGatewayException) {
      return erro;
    }
    if (erro is CameraException) {
      switch (erro.code) {
        case 'CameraAccessDenied':
          return const CameraGatewayException(FalhaCamera.permissaoNegada);
        case 'CameraAccessDeniedWithoutPrompt':
        case 'CameraAccessRestricted':
          return const CameraGatewayException(
            FalhaCamera.permissaoNegadaPermanente,
          );
      }
    }
    return const CameraGatewayException(FalhaCamera.indisponivel);
  }

  @override
  Future<CameraAtiva> abrir() async {
    CameraController? controller;
    try {
      final camera = escolherTraseira(await _listarCameras());
      if (camera == null) {
        throw const CameraGatewayException(FalhaCamera.indisponivel);
      }
      // Sem áudio: nunca pede microfone (ADR-002). Resolução alta basta para
      // uma foto de ocorrência sem pesar.
      controller = _criarController(
        camera,
        ResolutionPreset.high,
        enableAudio: false,
      );
      await controller.initialize();
      // No iOS o plugin inicia com `FlashMode.auto`: força `off` para o
      // hardware bater com `flashAtual == desligado`. Melhor esforço.
      try {
        await controller.setFlashMode(FlashMode.off);
      } on Object {
        // Sem flash/sem suporte: a câmera segue aberta; nada do plugin sobe.
      }
      return _PluginCameraAtiva(controller);
    } on Object catch (erro) {
      // `Object`: inclui `Error` (ex.: `UnsupportedError` na web).
      await _descartar(controller);
      throw traduzirErro(erro);
    }
  }

  @override
  Future<void> abrirConfiguracoes() async {
    try {
      await _abrirConfiguracoesDoApp();
    } on Object {
      // Melhor esforço (ex.: sem suporte na plataforma): a tela segue igual.
    }
  }

  Future<void> _descartar(CameraController? controller) async {
    if (controller == null) {
      return;
    }
    try {
      await controller.dispose();
    } on Object {
      // O erro original da abertura é o que importa; nada a repassar.
    }
  }
}

class _PluginCameraAtiva implements CameraAtiva {
  _PluginCameraAtiva(this._controller);

  final CameraController _controller;

  @override
  List<ModoFlash> get modosFlash => PluginCameraGateway.modosDeFlash;

  @override
  Widget preview() => CameraPreview(_controller);

  @override
  Future<void> definirFlash(ModoFlash modo) async {
    try {
      await _controller.setFlashMode(_traduzirModo(modo));
    } on Object catch (erro) {
      throw PluginCameraGateway.traduzirErro(erro);
    }
  }

  @override
  Future<FotoTemporaria> tirarFoto() async {
    try {
      final arquivo = await _controller.takePicture();
      return FotoTemporaria.arquivo(arquivo.path);
    } on Object catch (erro) {
      throw PluginCameraGateway.traduzirErro(erro);
    }
  }

  @override
  Future<void> liberar() => _controller.dispose();

  static FlashMode _traduzirModo(ModoFlash modo) {
    switch (modo) {
      case ModoFlash.desligado:
        return FlashMode.off;
      case ModoFlash.automatico:
        return FlashMode.auto;
      case ModoFlash.ligado:
        return FlashMode.always;
    }
  }
}
