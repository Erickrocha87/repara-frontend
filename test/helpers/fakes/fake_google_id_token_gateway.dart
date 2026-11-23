import 'dart:async';

import 'package:repara/features/account/domain/google_id_token_gateway.dart';

/// Gateway do Google para testes: nenhum plugin, nenhuma rede. Devolve o ID
/// token `idtoken-<nonce>` (o backend de teste o aceita se o nonce foi emitido).
final class FakeGoogleIdTokenGateway implements GoogleIdTokenGateway {
  final List<String> noncesRecebidos = [];

  /// Decide o resultado a partir do nonce.
  ResultadoIdToken Function(String nonce) resposta = (nonce) =>
      IdTokenObtido('idtoken-$nonce');

  /// Quando definida, a chamada lança.
  Object? excecao;

  /// Quando definida, a chamada espera (a "tela do Google" aberta).
  Completer<void>? trava;

  @override
  Future<ResultadoIdToken> obterIdToken({required String nonce}) async {
    noncesRecebidos.add(nonce);
    await trava?.future;
    final erro = excecao;
    if (erro != null) throw erro;
    return resposta(nonce);
  }
}
