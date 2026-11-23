import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/account/data/google_sign_in_id_token_gateway.dart';
import 'package:repara/features/account/data/google_sign_in_plugin_gateway.dart';
import 'package:repara/features/account/domain/google_id_token_gateway.dart';

class _FakePlugin implements GoogleSignInPluginGateway {
  final List<String> chamadas = [];
  String? serverClientIdRecebido;
  String? nonceRecebido;
  String? token = 'ID-TOKEN-SECRETO';
  Object? erro;
  Object? erroAoSair;

  @override
  Future<String?> autenticar({
    required String serverClientId,
    required String nonce,
  }) async {
    chamadas.add('autenticar');
    serverClientIdRecebido = serverClientId;
    nonceRecebido = nonce;
    final e = erro;
    if (e != null) throw e;
    return token;
  }

  @override
  Future<void> sair() async {
    chamadas.add('sair');
    final e = erroAoSair;
    if (e != null) throw e;
  }
}

void main() {
  late _FakePlugin plugin;
  late GoogleSignInIdTokenGateway gateway;

  setUp(() {
    plugin = _FakePlugin();
    gateway = GoogleSignInIdTokenGateway(
      plugin: plugin,
      serverClientId: 'web-client-id',
    );
  });

  test(
    'sucesso: devolve o token, passa client id e nonce e sai depois',
    () async {
      final r = await gateway.obterIdToken(nonce: 'nonce-1');

      expect(r, isA<IdTokenObtido>());
      expect((r as IdTokenObtido).idToken, 'ID-TOKEN-SECRETO');
      expect(plugin.serverClientIdRecebido, 'web-client-id');
      expect(plugin.nonceRecebido, 'nonce-1');
      expect(plugin.chamadas, ['autenticar', 'sair']);
    },
  );

  test('cancelamento vira IdTokenCancelado e ainda sai', () async {
    plugin.erro = const FalhaPluginGoogle(MotivoFalhaPlugin.cancelado);

    expect(await gateway.obterIdToken(nonce: 'n'), isA<IdTokenCancelado>());
    expect(plugin.chamadas, ['autenticar', 'sair']);
  });

  test('indisponivel do plugin vira IdTokenIndisponivel', () async {
    plugin.erro = const FalhaPluginGoogle(MotivoFalhaPlugin.indisponivel);

    expect(await gateway.obterIdToken(nonce: 'n'), isA<IdTokenIndisponivel>());
  });

  test(
    'plugin ausente (MissingPluginException) vira IdTokenIndisponivel',
    () async {
      plugin.erro = MissingPluginException('sem plugin');

      expect(
        await gateway.obterIdToken(nonce: 'n'),
        isA<IdTokenIndisponivel>(),
      );
    },
  );

  test('falha do plugin vira IdTokenFalhou', () async {
    plugin.erro = const FalhaPluginGoogle(MotivoFalhaPlugin.falhou);

    expect(await gateway.obterIdToken(nonce: 'n'), isA<IdTokenFalhou>());
  });

  test('token nulo ou vazio vira IdTokenFalhou', () async {
    plugin.token = null;
    expect(await gateway.obterIdToken(nonce: 'n'), isA<IdTokenFalhou>());

    plugin.token = '';
    expect(await gateway.obterIdToken(nonce: 'n'), isA<IdTokenFalhou>());
  });

  test('excecao inesperada vira IdTokenFalhou sem vazar a causa', () async {
    plugin.erro = StateError('conta ana@example.com token abc');

    final r = await gateway.obterIdToken(nonce: 'n');

    expect(r, isA<IdTokenFalhou>());
    expect(r.toString(), isNot(contains('ana@example.com')));
    expect(plugin.chamadas, ['autenticar', 'sair']);
  });

  test('falha ao sair nao invalida o token obtido', () async {
    plugin.erroAoSair = StateError('x');

    expect(await gateway.obterIdToken(nonce: 'n'), isA<IdTokenObtido>());
  });

  test('toString nao expõe token nem client id', () async {
    final r = await gateway.obterIdToken(nonce: 'n');

    expect(r.toString(), isNot(contains('ID-TOKEN-SECRETO')));
    expect(gateway.toString(), isNot(contains('web-client-id')));
    expect(
      const FalhaPluginGoogle(MotivoFalhaPlugin.falhou).toString(),
      isNot(contains('@')),
    );
  });
}
