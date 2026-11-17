import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Modo de flash da câmera.
enum ModoFlash { desligado, automatico, ligado }

/// Estado da sessão de câmera.
sealed class CameraState {
  const CameraState();
}

/// Ainda não inicializada (ou liberada).
final class CameraNaoInicializada extends CameraState {
  const CameraNaoInicializada();
}

/// Inicializando e/ou aguardando a permissão.
final class CameraInicializando extends CameraState {
  const CameraInicializando();
}

/// Pronta para preview e captura.
final class CameraPronta extends CameraState {
  const CameraPronta({this.modosFlash = const <ModoFlash>[]});

  /// Modos de flash suportados; vazio quando o aparelho não tem flash.
  final List<ModoFlash> modosFlash;
}

/// Permissão de câmera negada (pode ser pedida de novo).
final class CameraPermissaoNegada extends CameraState {
  const CameraPermissaoNegada();
}

/// Permissão negada permanentemente: só pelas configurações do sistema.
final class CameraPermissaoNegadaPermanente extends CameraState {
  const CameraPermissaoNegadaPermanente();
}

/// Câmera indisponível (sem hardware, em uso ou com erro).
final class CameraIndisponivel extends CameraState {
  const CameraIndisponivel();
}

/// Sessão de câmera: preview, captura e flash.
///
/// A implementação real chega na T9; testes usam `FakeCameraSession`.
/// Os bytes capturados são dado pessoal: nunca logar nem persistir.
abstract interface class CameraSession {
  /// Estado atual; muda quando [inicializar] ou [liberar] são chamados.
  ValueListenable<CameraState> get estado;

  /// Pede a permissão (se preciso) e prepara o preview.
  Future<void> inicializar();

  /// Widget com o preview. Só deve ser exibido com [CameraPronta].
  Widget preview();

  /// Captura uma foto e devolve seus bytes (arquivos temporários são
  /// apagados pela implementação).
  Future<Uint8List> capturar();

  /// Modo de flash atual. Os modos disponíveis vêm de
  /// [CameraPronta.modosFlash].
  ModoFlash get flashAtual;

  /// Define o flash. Ignorado se [modo] não estiver em
  /// [CameraPronta.modosFlash] do estado atual.
  Future<void> definirFlash(ModoFlash modo);

  /// Libera a câmera (ex.: app em background ou saída da tela).
  Future<void> liberar();
}
