import 'package:flutter/services.dart';
import 'package:repara/features/account/data/google_sign_in_plugin_gateway.dart';
import 'package:repara/features/account/domain/google_id_token_gateway.dart';

/// Obtém o ID token do Google pelo plugin, com o nonce do servidor.
///
/// Depois de obter (ou falhar) encerra a sessão Google do plugin, para que a
/// próxima tentativa mostre o seletor de contas e nenhuma credencial Google
/// fique no app. Nunca registra token, e-mail, conta nem nonce.
final class GoogleSignInIdTokenGateway implements GoogleIdTokenGateway {
  const GoogleSignInIdTokenGateway({
    required this.plugin,
    required this.serverClientId,
  });

  final GoogleSignInPluginGateway plugin;
  final String serverClientId;

  @override
  Future<ResultadoIdToken> obterIdToken({required String nonce}) async {
    ResultadoIdToken resultado;
    try {
      final token = await plugin.autenticar(
        serverClientId: serverClientId,
        nonce: nonce,
      );
      resultado = (token == null || token.isEmpty)
          ? const IdTokenFalhou()
          : IdTokenObtido(token);
    } on FalhaPluginGoogle catch (e) {
      resultado = switch (e.motivo) {
        MotivoFalhaPlugin.cancelado => const IdTokenCancelado(),
        MotivoFalhaPlugin.indisponivel => const IdTokenIndisponivel(),
        MotivoFalhaPlugin.falhou => const IdTokenFalhou(),
      };
    } on MissingPluginException {
      resultado = const IdTokenIndisponivel();
    } on Object {
      resultado = const IdTokenFalhou();
    }
    await _encerrarSessaoGoogle();
    return resultado;
  }

  Future<void> _encerrarSessaoGoogle() async {
    try {
      await plugin.sair();
    } on Object {
      // Falha ao sair não invalida o token já obtido; sem detalhes (a causa
      // pode carregar dados da conta).
    }
  }

  @override
  String toString() => 'GoogleSignInIdTokenGateway()';
}
