import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repara/core/api/api_providers.dart';
import 'package:repara/core/session/authenticated_client.dart';
import 'package:repara/core/session/secure_session_store.dart';
import 'package:repara/core/session/session_manager.dart';
import 'package:repara/core/session/session_store.dart';

/// Relógio da sessão (reserva quando a resposta não traz `Date`). Os testes o
/// sobrescrevem.
final sessionClockProvider = Provider<Relogio>((ref) => DateTime.now);

/// Armazenamento chave/valor seguro (Keystore/Keychain). Os testes o
/// sobrescrevem com um fake: nenhum teste toca o plugin real.
final secureKeyValueGatewayProvider = Provider<SecureKeyValueGateway>(
  (ref) => const FlutterSecureStorageGateway(),
);

/// Store da sessão: sempre o `SecureSessionStore` (release e debug), assim o
/// refresh token nunca fica só em memória nem em armazenamento comum. O
/// `InMemorySessionStore` existe apenas para testes (via override).
final sessionStoreProvider = Provider<SessionStore>(
  (ref) => SecureSessionStore(ref.watch(secureKeyValueGatewayProvider)),
);

final sessionManagerProvider = Provider<SessionManager>((ref) {
  return SessionManager(
    api: ref.watch(apiClientProvider),
    store: ref.watch(sessionStoreProvider),
    relogio: ref.watch(sessionClockProvider),
  );
});

final authenticatedClientProvider = Provider<AuthenticatedClient>((ref) {
  return AuthenticatedClient(
    api: ref.watch(apiClientProvider),
    sessao: ref.watch(sessionManagerProvider),
  );
});
