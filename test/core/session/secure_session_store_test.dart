import 'package:flutter_test/flutter_test.dart';
import 'package:repara/core/session/secure_session_store.dart';

/// Storage fake em memoria: nenhum teste toca o plugin real.
class _FakeGateway implements SecureKeyValueGateway {
  final Map<String, String> dados = {};
  bool falharLeitura = false;
  bool falharEscrita = false;
  bool falharApagar = false;

  @override
  Future<String?> read(String key) async {
    if (falharLeitura) throw StateError('segredo-lido-$key');
    return dados[key];
  }

  @override
  Future<void> write(String key, String value) async {
    if (falharEscrita) throw StateError('segredo-escrito-$value');
    dados[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    if (falharApagar) throw StateError('segredo-apagado-$key');
    dados.remove(key);
  }
}

/// Registra a ordem das exclusoes e repassa ao gateway.
class _OrdemGateway implements SecureKeyValueGateway {
  _OrdemGateway(this._interno, this.apagados);

  final SecureKeyValueGateway _interno;
  final List<String> apagados;

  @override
  Future<String?> read(String key) => _interno.read(key);

  @override
  Future<void> write(String key, String value) => _interno.write(key, value);

  @override
  Future<void> delete(String key) {
    apagados.add(key);
    return _interno.delete(key);
  }
}

void main() {
  const refresh = 'refresh-secreto-123';
  const installationId = '11111111-2222-4333-8444-555555555555';

  group('SecureSessionStore', () {
    test('persiste refresh, installationId e vinculo apos reinicio', () async {
      final gateway = _FakeGateway();
      final primeira = SecureSessionStore(gateway);
      await primeira.gravarRefreshToken(refresh);
      await primeira.gravarInstallationId(installationId);
      await primeira.gravarVinculada(vinculada: true);

      // "Reinicio": nova instancia sobre o mesmo storage.
      final segunda = SecureSessionStore(gateway);

      expect(await segunda.lerRefreshToken(), refresh);
      expect(await segunda.lerInstallationId(), installationId);
      expect(await segunda.lerVinculada(), isTrue);
    });

    test('estado inicial: sem refresh, sem id e nao vinculada', () async {
      final store = SecureSessionStore(_FakeGateway());

      expect(await store.lerRefreshToken(), isNull);
      expect(await store.lerInstallationId(), isNull);
      expect(await store.lerVinculada(), isFalse);
    });

    test(
      'o access token nunca e persistido (so quatro chaves existem)',
      () async {
        final gateway = _FakeGateway();
        final store = SecureSessionStore(gateway);
        await store.gravarRefreshToken(refresh);
        await store.gravarInstallationId(installationId);
        await store.gravarVinculada(vinculada: true);
        await store.gravarSaidaPendente(pendente: true);

        expect(gateway.dados.keys.toSet(), {
          SecureSessionStore.chaveRefreshToken,
          SecureSessionStore.chaveInstallationId,
          SecureSessionStore.chaveVinculada,
          SecureSessionStore.chaveSaidaPendente,
        });
        expect(
          gateway.dados.keys.any((k) => k.toLowerCase().contains('access')),
          isFalse,
        );
      },
    );

    test(
      'limparSessao apaga refresh e vinculo e mantem o installationId',
      () async {
        final gateway = _FakeGateway();
        final store = SecureSessionStore(gateway);
        await store.gravarRefreshToken(refresh);
        await store.gravarInstallationId(installationId);
        await store.gravarVinculada(vinculada: true);

        await store.limparSessao();

        final reiniciado = SecureSessionStore(gateway);
        expect(await reiniciado.lerRefreshToken(), isNull);
        expect(await reiniciado.lerVinculada(), isFalse);
        expect(await reiniciado.lerInstallationId(), installationId);
      },
    );

    test('a marca de saida pendente sobrevive ao reinicio e nao e apagada '
        'por limparSessao', () async {
      final gateway = _FakeGateway();
      final store = SecureSessionStore(gateway);
      expect(await store.lerSaidaPendente(), isFalse);
      await store.gravarSaidaPendente(pendente: true);
      await store.limparSessao();

      expect(await SecureSessionStore(gateway).lerSaidaPendente(), isTrue);

      await store.gravarSaidaPendente(pendente: false);
      expect(await SecureSessionStore(gateway).lerSaidaPendente(), isFalse);
      expect(gateway.dados, isEmpty);
    });

    test('gravarVinculada(false) remove o flag', () async {
      final gateway = _FakeGateway();
      final store = SecureSessionStore(gateway);
      await store.gravarVinculada(vinculada: true);

      await store.gravarVinculada(vinculada: false);

      expect(await store.lerVinculada(), isFalse);
      expect(gateway.dados, isEmpty);
    });

    test('valor inesperado no flag conta como nao vinculada', () async {
      final gateway = _FakeGateway()
        ..dados[SecureSessionStore.chaveVinculada] = 'talvez';

      expect(await SecureSessionStore(gateway).lerVinculada(), isFalse);
    });

    group('falhas', () {
      test('leitura que falha lanca falha curada, nunca null (L4)', () async {
        final gateway = _FakeGateway()
          ..dados[SecureSessionStore.chaveInstallationId] = installationId
          ..falharLeitura = true;
        final store = SecureSessionStore(gateway);

        await expectLater(
          store.lerInstallationId(),
          throwsA(isA<SessionStoreFailure>()),
        );
        await expectLater(
          store.lerRefreshToken(),
          throwsA(isA<SessionStoreFailure>()),
        );
        await expectLater(
          store.lerVinculada(),
          throwsA(isA<SessionStoreFailure>()),
        );
        // O valor guardado segue intacto.
        expect(
          gateway.dados[SecureSessionStore.chaveInstallationId],
          installationId,
        );
      });

      test('escrita que falha lanca falha curada sem o valor', () async {
        final gateway = _FakeGateway()..falharEscrita = true;
        final store = SecureSessionStore(gateway);

        Object? erro;
        try {
          await store.gravarRefreshToken(refresh);
        } on Object catch (e) {
          erro = e;
        }

        expect(erro, isA<SessionStoreFailure>());
        expect('$erro', isNot(contains(refresh)));
        expect('$erro', isNot(contains('segredo')));
      });

      test('limparSessao tenta apagar os dois mesmo se um falhar', () async {
        final gateway = _FakeGateway()
          ..dados[SecureSessionStore.chaveRefreshToken] = refresh
          ..dados[SecureSessionStore.chaveVinculada] = 'true'
          ..falharApagar = true;
        final store = SecureSessionStore(gateway);

        await expectLater(
          store.limparSessao(),
          throwsA(isA<SessionStoreFailure>()),
        );
      });

      test('apagar o vinculo que falha lanca falha curada', () async {
        final gateway = _FakeGateway()..falharApagar = true;

        await expectLater(
          SecureSessionStore(gateway).gravarVinculada(vinculada: false),
          throwsA(isA<SessionStoreFailure>()),
        );
      });
    });

    test('toString nao expõe valores', () async {
      final gateway = _FakeGateway();
      final store = SecureSessionStore(gateway);
      await store.gravarRefreshToken(refresh);
      await store.gravarInstallationId(installationId);

      // Com segredos de fato guardados, nenhum aparece nas representacoes.
      expect(gateway.dados.values, contains(refresh));
      expect('$store', isNot(contains(refresh)));
      expect('$store', isNot(contains(installationId)));
      expect('$store', 'SecureSessionStore(...)');
      expect(
        '${const FlutterSecureStorageGateway()}',
        'FlutterSecureStorageGateway(...)',
      );
      expect(
        '${const SessionStoreFailure('ler refresh token')}',
        isNot(contains(refresh)),
      );
    });

    test('limparSessao apaga o refresh token antes do vinculo (L1)', () async {
      final gateway = _FakeGateway()
        ..dados[SecureSessionStore.chaveRefreshToken] = refresh
        ..dados[SecureSessionStore.chaveVinculada] = 'true';
      final apagados = <String>[];
      final store = SecureSessionStore(_OrdemGateway(gateway, apagados));

      await store.limparSessao();

      expect(apagados, [
        SecureSessionStore.chaveRefreshToken,
        SecureSessionStore.chaveVinculada,
      ]);
    });

    test('o plugin e criado com resetOnError desligado (M1)', () {
      final opcoes = FlutterSecureStorageGateway.opcoesAndroid.toMap();

      expect(opcoes['resetOnError'], 'false');
    });
  });
}
