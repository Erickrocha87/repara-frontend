/// Armazenamento da sessão do dispositivo.
///
/// Guarda só o que precisa sobreviver entre execuções: o refresh token, o
/// `installationId` e o flag "sessão vinculada". O access token nunca passa
/// por aqui (fica só em memória no `SessionManager`).
///
/// Nenhuma implementação pode expor esses valores em `toString`: o refresh
/// token e o `installationId` equivalem a credenciais.
abstract interface class SessionStore {
  Future<String?> lerRefreshToken();

  Future<void> gravarRefreshToken(String refreshToken);

  Future<String?> lerInstallationId();

  Future<void> gravarInstallationId(String installationId);

  Future<bool> lerVinculada();

  Future<void> gravarVinculada({required bool vinculada});

  /// Marca de "saída pendente" (tombstone): gravada ANTES de o logout tentar
  /// revogar e limpar, apagada só depois de `limparSessao` ter dado certo.
  /// Enquanto estiver marcada (inclusive após reiniciar o app) o refresh
  /// guardado não pode ser reaproveitado. `limparSessao` NÃO a apaga.
  ///
  /// Limitação residual: se o próprio armazenamento não aceita escrita, nem a
  /// marca nem a exclusão persistem, e nada neste nível impede que o refresh
  /// guardado volte a valer após reiniciar.
  Future<bool> lerSaidaPendente();

  Future<void> gravarSaidaPendente({required bool pendente});

  /// Apaga o refresh token e o flag de vínculo. O `installationId` fica: ele
  /// identifica o aparelho, não a sessão. Apaga o refresh token primeiro. Se
  /// lançar, a limpeza está incompleta: o logout deve limpar os tokens em
  /// memória mesmo assim e repetir a exclusão.
  Future<void> limparSessao();
}

/// Store em memória: a sessão vale só até o fim do processo (só para
/// testes; o app usa o `SecureSessionStore`).
final class InMemorySessionStore implements SessionStore {
  String? _refreshToken;
  String? _installationId;
  bool _vinculada = false;
  bool _saidaPendente = false;

  @override
  Future<bool> lerSaidaPendente() async => _saidaPendente;

  @override
  Future<void> gravarSaidaPendente({required bool pendente}) async {
    _saidaPendente = pendente;
  }

  @override
  Future<String?> lerRefreshToken() async => _refreshToken;

  @override
  Future<void> gravarRefreshToken(String refreshToken) async {
    _refreshToken = refreshToken;
  }

  @override
  Future<String?> lerInstallationId() async => _installationId;

  @override
  Future<void> gravarInstallationId(String installationId) async {
    _installationId = installationId;
  }

  @override
  Future<bool> lerVinculada() async => _vinculada;

  @override
  Future<void> gravarVinculada({required bool vinculada}) async {
    _vinculada = vinculada;
  }

  @override
  Future<void> limparSessao() async {
    _refreshToken = null;
    _vinculada = false;
  }

  @override
  String toString() => 'InMemorySessionStore(...)';
}
