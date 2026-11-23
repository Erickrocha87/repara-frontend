/// Resultado de pedir um ID token ao Google.
///
/// O ID token é credencial: nunca entra em `toString`, log ou falha, e nunca é
/// guardado (só atravessa a chamada `POST /session/google`).
sealed class ResultadoIdToken {
  const ResultadoIdToken();
}

/// ID token obtido para o nonce informado.
final class IdTokenObtido extends ResultadoIdToken {
  const IdTokenObtido(this.idToken);

  final String idToken;

  @override
  String toString() => 'IdTokenObtido(...)';
}

/// A pessoa fechou ou cancelou a tela do Google. Não é erro.
final class IdTokenCancelado extends ResultadoIdToken {
  const IdTokenCancelado();

  @override
  String toString() => 'IdTokenCancelado()';
}

/// O Google não está disponível neste aparelho (sem serviço, sem conta...).
final class IdTokenIndisponivel extends ResultadoIdToken {
  const IdTokenIndisponivel();

  @override
  String toString() => 'IdTokenIndisponivel()';
}

/// O Google ou o plugin falhou por outro motivo. Sem detalhes: a causa pode
/// carregar o ID token ou dados da conta.
final class IdTokenFalhou extends ResultadoIdToken {
  const IdTokenFalhou();

  @override
  String toString() => 'IdTokenFalhou()';
}

/// Fonte do ID token do Google (o adapter real com `google_sign_in` é da T18).
///
/// Implementações devem passar [nonce] ao Google tal qual (ele volta como
/// claim `nonce` do ID token) e não registrá-lo em log. Podem lançar: quem
/// chama trata qualquer exceção como [IdTokenFalhou].
abstract interface class GoogleIdTokenGateway {
  Future<ResultadoIdToken> obterIdToken({required String nonce});
}
