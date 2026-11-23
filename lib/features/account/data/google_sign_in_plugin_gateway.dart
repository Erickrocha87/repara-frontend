import 'package:google_sign_in/google_sign_in.dart';

/// Por que o plugin não entregou um ID token. Sem detalhes do plugin: a
/// mensagem original pode carregar dados da conta.
enum MotivoFalhaPlugin { cancelado, indisponivel, falhou }

/// Falha do plugin já traduzida (nunca carrega a exceção original).
final class FalhaPluginGoogle implements Exception {
  const FalhaPluginGoogle(this.motivo);

  final MotivoFalhaPlugin motivo;

  @override
  String toString() => 'FalhaPluginGoogle($motivo)';
}

/// Fronteira fina sobre `package:google_sign_in` (a única que o importa):
/// testes substituem esta interface e nunca tocam o plugin.
abstract interface class GoogleSignInPluginGateway {
  /// Abre a tela do Google com [nonce] e devolve o ID token (`null` se o
  /// Google não o entregou). Lança [FalhaPluginGoogle] para cancelamento e
  /// indisponibilidade; outras exceções são falha genérica.
  Future<String?> autenticar({
    required String serverClientId,
    required String nonce,
  });

  /// Encerra a sessão Google do plugin (a próxima tentativa mostra o seletor
  /// de contas).
  Future<void> sair();
}

/// Adapter real sobre `GoogleSignIn.instance` (google_sign_in 7.x).
///
/// Na 7.x o nonce só entra em `initialize`, então ele é chamado a cada
/// tentativa (o nonce do servidor é novo a cada tentativa). A documentação do
/// plugin pede um `initialize` por instância; nas implementações Android e iOS
/// ele só grava os campos (sem assinaturas), então repetir é inofensivo ali.
final class GoogleSignInPluginGatewayReal implements GoogleSignInPluginGateway {
  const GoogleSignInPluginGatewayReal();

  static const List<String> escopos = ['email', 'profile'];

  @override
  Future<String?> autenticar({
    required String serverClientId,
    required String nonce,
  }) async {
    final plugin = GoogleSignIn.instance;
    await plugin.initialize(serverClientId: serverClientId, nonce: nonce);
    if (!plugin.supportsAuthenticate()) {
      throw const FalhaPluginGoogle(MotivoFalhaPlugin.indisponivel);
    }
    try {
      final conta = await plugin.authenticate(scopeHint: escopos);
      return conta.authentication.idToken;
    } on GoogleSignInException catch (e) {
      throw FalhaPluginGoogle(switch (e.code) {
        GoogleSignInExceptionCode.canceled => MotivoFalhaPlugin.cancelado,
        GoogleSignInExceptionCode.uiUnavailable =>
          MotivoFalhaPlugin.indisponivel,
        _ => MotivoFalhaPlugin.falhou,
      });
    }
  }

  @override
  Future<void> sair() => GoogleSignIn.instance.signOut();
}
