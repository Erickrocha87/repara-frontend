/// Conta vinculada à sessão (`GET /me`).
///
/// Dado pessoal: nunca entra em `toString`, log ou erro.
final class ContaUsuario {
  const ContaUsuario({
    required this.nome,
    required this.email,
    required this.criadoEm,
  });

  final String nome;
  final String email;
  final DateTime criadoEm;

  @override
  String toString() => 'ContaUsuario(...)';
}
