import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:repara/core/session/session_store.dart';

/// Falha curada do armazenamento seguro. A mensagem é fixa: a exceção original
/// do plugin pode carregar chave, valor ou detalhes do Keystore/Keychain e
/// nunca é repassada.
final class SessionStoreFailure implements Exception {
  const SessionStoreFailure(this.operacao);

  /// Nome fixo da operação que falhou (nunca contém valores).
  final String operacao;

  @override
  String toString() =>
      'SessionStoreFailure: falha no armazenamento seguro ($operacao)';
}

/// Fronteira fina sobre o armazenamento chave/valor seguro, para que os testes
/// usem um fake e nenhum teste toque o plugin real.
abstract interface class SecureKeyValueGateway {
  Future<String?> read(String key);

  Future<void> write(String key, String value);

  Future<void> delete(String key);
}

/// Adaptador real sobre `flutter_secure_storage`.
///
/// - Android: o plugin guarda o valor cifrado (chave no Keystore) em
///   SharedPreferences; o backup fica desligado no manifest
///   (`android:allowBackup="false"`). `resetOnError: false`: se a
///   decifragem falhar (chave perdida, Keystore indisponível) o plugin NÃO
///   apaga os dados; a falha sobe como [SessionStoreFailure] e o
///   `SessionManager` não cria sessão nova nem sobrescreve o refresh guardado.
/// - iOS: Keychain, sem sincronização com iCloud, acessível após o primeiro
///   desbloqueio e só neste aparelho (`first_unlock_this_device`).
final class FlutterSecureStorageGateway implements SecureKeyValueGateway {
  const FlutterSecureStorageGateway([
    this._storage = const FlutterSecureStorage(
      aOptions: opcoesAndroid,
      iOptions: IOSOptions(
        accessibility: KeychainAccessibility.first_unlock_this_device,
        synchronizable: false,
      ),
      mOptions: MacOsOptions(
        accessibility: KeychainAccessibility.first_unlock_this_device,
        synchronizable: false,
      ),
    ),
  ]);

  /// Opções do Android: sem apagar os dados quando a decifragem falha (o
  /// padrão do plugin é `resetOnError: true`, que apaga e devolve `null`).
  @visibleForTesting
  static const AndroidOptions opcoesAndroid = AndroidOptions(
    resetOnError: false,
  );

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);

  @override
  String toString() => 'FlutterSecureStorageGateway(...)';
}

/// [SessionStore] persistente sobre o armazenamento seguro do sistema.
///
/// Guarda só o refresh token, o `installationId` e o flag "sessão vinculada".
/// O access token nunca chega aqui. Uma leitura que falha lança
/// [SessionStoreFailure] (nunca devolve `null`), para o `SessionManager` não
/// confundir "falhou" com "vazio" e sobrescrever o `installationId`.
final class SecureSessionStore implements SessionStore {
  const SecureSessionStore(this._gateway);

  final SecureKeyValueGateway _gateway;

  static const String chaveRefreshToken = 'repara.session.refresh_token';
  static const String chaveInstallationId = 'repara.session.installation_id';
  static const String chaveVinculada = 'repara.session.vinculada';
  static const String chaveSaidaPendente = 'repara.session.saida_pendente';

  @override
  Future<String?> lerRefreshToken() =>
      _ler(chaveRefreshToken, 'ler refresh token');

  @override
  Future<void> gravarRefreshToken(String refreshToken) =>
      _gravar(chaveRefreshToken, refreshToken, 'gravar refresh token');

  @override
  Future<String?> lerInstallationId() =>
      _ler(chaveInstallationId, 'ler installationId');

  @override
  Future<void> gravarInstallationId(String installationId) =>
      _gravar(chaveInstallationId, installationId, 'gravar installationId');

  @override
  Future<bool> lerVinculada() async {
    final valor = await _ler(chaveVinculada, 'ler vínculo');
    return valor == 'true';
  }

  @override
  Future<void> gravarVinculada({required bool vinculada}) {
    if (vinculada) return _gravar(chaveVinculada, 'true', 'gravar vínculo');
    return _apagar(chaveVinculada, 'gravar vínculo');
  }

  @override
  Future<bool> lerSaidaPendente() async {
    final valor = await _ler(chaveSaidaPendente, 'ler saída pendente');
    return valor == 'true';
  }

  @override
  Future<void> gravarSaidaPendente({required bool pendente}) {
    if (pendente) {
      return _gravar(chaveSaidaPendente, 'true', 'gravar saída pendente');
    }
    return _apagar(chaveSaidaPendente, 'apagar saída pendente');
  }

  /// Apaga primeiro o refresh token (a credencial) e depois o flag de vínculo;
  /// tenta os dois mesmo se o primeiro falhar e reporta a falha ao final.
  ///
  /// Quem faz logout deve tratar um [SessionStoreFailure] como limpeza
  /// INCOMPLETA: limpar os tokens em memória de qualquer jeito e repetir a
  /// exclusão (o refresh ainda pode estar guardado).
  @override
  Future<void> limparSessao() async {
    var falhou = false;
    for (final chave in const [chaveRefreshToken, chaveVinculada]) {
      try {
        await _gateway.delete(chave);
      } on Object {
        falhou = true;
      }
    }
    if (falhou) throw const SessionStoreFailure('limpar sessão');
  }

  Future<String?> _ler(String chave, String operacao) async {
    try {
      return await _gateway.read(chave);
    } on Object {
      throw SessionStoreFailure(operacao);
    }
  }

  Future<void> _gravar(String chave, String valor, String operacao) async {
    try {
      await _gateway.write(chave, valor);
    } on Object {
      throw SessionStoreFailure(operacao);
    }
  }

  Future<void> _apagar(String chave, String operacao) async {
    try {
      await _gateway.delete(chave);
    } on Object {
      throw SessionStoreFailure(operacao);
    }
  }

  @override
  String toString() => 'SecureSessionStore(...)';
}
