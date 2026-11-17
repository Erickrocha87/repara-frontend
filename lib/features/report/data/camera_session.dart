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

  /// Modos de flash oferecidos. A implementação real sempre expõe
  /// `[desligado, automatico, ligado]`: o `camera` 0.12.2 não informa se o
  /// aparelho tem flash (AC-10, "só aparece se houver flash", é uma limitação
  /// a validar em aparelho físico; ver ADR-002). Vazio quando a fonte (ex.:
  /// um fake) indica que não há flash: a UI deve esconder o controle.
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

  /// Widget com o preview. Só deve ser exibido sob [CameraPronta]: ao sair
  /// desse estado a implementação adia a liberação do controller até depois
  /// do próximo frame, para o preview sair da árvore antes do `dispose`.
  Widget preview();

  /// Captura uma foto e devolve seus bytes (arquivos temporários são
  /// apagados pela implementação).
  Future<Uint8List> capturar();

  /// Modo de flash atual. Os modos disponíveis vêm de
  /// [CameraPronta.modosFlash].
  ///
  /// Não é observável: a UI precisa se reconstruir (ex.: `setState`) depois
  /// do `await` de [definirFlash] para refletir o novo valor.
  ModoFlash get flashAtual;

  /// Define o flash. Ignorado se [modo] não estiver em
  /// [CameraPronta.modosFlash] do estado atual. Se a câmera for liberada
  /// durante a chamada, [flashAtual] não muda.
  Future<void> definirFlash(ModoFlash modo);

  /// Abre as configurações do app no sistema (permissão de câmera negada
  /// permanentemente). Melhor esforço: se o sistema não abrir, nada muda.
  Future<void> abrirConfiguracoes();

  /// Libera a câmera (ex.: app em background ou saída da tela).
  Future<void> liberar();
}
