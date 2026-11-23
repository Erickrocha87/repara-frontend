import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:repara/features/report/data/camera_session.dart';

import '../fotos_para_testes.dart';

/// [CameraSession] fake: o teste escolhe o estado final da inicialização.
class FakeCameraSession implements CameraSession {
  FakeCameraSession({
    this.estadoAposInicializar = const CameraPronta(),
    Uint8List? bytesCapturados,
  }) : bytesCapturados = bytesCapturados ?? jpegParaTestes(1);

  /// Estado assumido quando [inicializar] termina.
  CameraState estadoAposInicializar;

  /// Bytes devolvidos por [capturar].
  Uint8List bytesCapturados;

  /// Se não nulo, [capturar] lança este erro.
  Object? erroNaCaptura;

  int inicializacoes = 0;
  int capturas = 0;
  int liberacoes = 0;
  int aberturasDeConfiguracoes = 0;

  final ValueNotifier<CameraState> _estado = ValueNotifier<CameraState>(
    const CameraNaoInicializada(),
  );
  ModoFlash _flash = ModoFlash.desligado;

  @override
  ValueListenable<CameraState> get estado => _estado;

  @override
  Future<void> inicializar() async {
    inicializacoes++;
    _estado.value = const CameraInicializando();
    _estado.value = estadoAposInicializar;
  }

  @override
  Widget preview() => const SizedBox.expand(key: Key('fake-camera-preview'));

  @override
  Future<Uint8List> capturar() async {
    final erro = erroNaCaptura;
    if (erro != null) {
      throw erro;
    }
    capturas++;
    return bytesCapturados;
  }

  @override
  ModoFlash get flashAtual => _flash;

  @override
  Future<void> definirFlash(ModoFlash modo) async {
    final atual = _estado.value;
    if (atual is CameraPronta && atual.modosFlash.contains(modo)) {
      _flash = modo;
    }
  }

  @override
  Future<void> abrirConfiguracoes() async => aberturasDeConfiguracoes++;

  @override
  Future<void> liberar() async {
    liberacoes++;
    _estado.value = const CameraNaoInicializada();
  }

  /// Descarta o [ValueNotifier] do estado; use `addTearDown(fake.fechar)`.
  void fechar() => _estado.dispose();
}
