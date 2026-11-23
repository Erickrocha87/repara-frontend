import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repara/core/session/secure_session_store.dart';
import 'package:repara/core/session/session_providers.dart';
import 'package:repara/core/session/session_store.dart';

class _GatewayMudo implements SecureKeyValueGateway {
  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) async {}

  @override
  Future<void> delete(String key) async {}
}

void main() {
  group('sessionStoreProvider', () {
    test('por padrao usa o SecureSessionStore (release e debug)', () {
      final container = ProviderContainer(
        overrides: [
          secureKeyValueGatewayProvider.overrideWithValue(_GatewayMudo()),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(sessionStoreProvider), isA<SecureSessionStore>());
    });

    test('o gateway padrao e o adaptador do plugin', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(
        container.read(secureKeyValueGatewayProvider),
        isA<FlutterSecureStorageGateway>(),
      );
    });

    test('um store proprio (so teste) substitui o padrao', () {
      final store = InMemorySessionStore();
      final container = ProviderContainer(
        overrides: [sessionStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);

      expect(container.read(sessionStoreProvider), same(store));
    });
  });
}
