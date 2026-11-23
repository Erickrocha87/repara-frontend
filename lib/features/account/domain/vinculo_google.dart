/// Resultado de vincular a sessão a uma conta Google.
sealed class ResultadoVinculoGoogle {
  const ResultadoVinculoGoogle();
}

/// A sessão está vinculada. [nome] e [email] são dado pessoal: nunca em
/// `toString`, log ou falha. Vêm vazios se o servidor não os devolveu (a conta
/// é lida de novo por `GET /me`).
final class VinculoGoogleConcluido extends ResultadoVinculoGoogle {
  const VinculoGoogleConcluido({required this.nome, required this.email});

  final String nome;
  final String email;

  @override
  String toString() => 'VinculoGoogleConcluido(...)';
}

/// A pessoa cancelou a tela do Google: nada mudou e não há erro a mostrar.
final class VinculoGoogleCancelado extends ResultadoVinculoGoogle {
  const VinculoGoogleCancelado();

  @override
  String toString() => 'VinculoGoogleCancelado()';
}
