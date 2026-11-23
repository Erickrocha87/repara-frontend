import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:repara/core/api/falha_de_api.dart';
import 'package:repara/core/session/session_manager.dart';
import 'package:repara/features/account/data/http_conta_repository.dart';
import 'package:repara/features/account/domain/google_id_token_gateway.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';

import '../../../core/session/session_test_support.dart';
import '../../../helpers/fakes/fake_google_id_token_gateway.dart';

HttpContaRepository _repositorio(Montagem m) =>
    HttpContaRepository(cliente: m.cliente, sessao: m.manager);

void main() {
  group('HttpContaRepository.perfil (GET /me)', () {
    test('flag de vínculo falso: anônima, sem nenhuma requisição', () async {
      final m = Montagem();

      expect(await _repositorio(m).perfil(), isNull);
      expect(m.backend.pedidos, isEmpty);
    });

    test('sessão vinculada: GET /me com bearer e mapeia os campos', () async {
      final m = Montagem();
      await m.store.gravarVinculada(vinculada: true);

      final conta = await _repositorio(m).perfil();

      expect(conta, isNotNull);
      expect(conta!.nome, 'Maria Silva');
      expect(conta.email, 'maria@example.com');
      expect(conta.criadoEm, DateTime.utc(2026, 11, 1, 10));
      final pedido = m.backend.rota('GET', '/me').single;
      expect(pedido.headers['authorization'], 'Bearer access-1');
    });

    test('toString não expõe nome nem e-mail', () async {
      final m = Montagem();
      await m.store.gravarVinculada(vinculada: true);

      final conta = await _repositorio(m).perfil();

      expect('$conta', isNot(contains('Maria')));
      expect('$conta', isNot(contains('maria@')));
    });

    test('flag ilegível: pergunta ao servidor', () async {
      final m = Montagem();
      m.store.falharLeituraDaVinculada = true;

      expect(await _repositorio(m).perfil(), isNotNull);
      expect(m.backend.consultasMe, 1);
    });

    test('403 ACESSO_NEGADO significa sessão anônima', () async {
      final m = Montagem();
      await m.store.gravarVinculada(vinculada: true);
      m.backend.respostaMe = erroResposta(403, 'ACESSO_NEGADO');

      expect(await _repositorio(m).perfil(), isNull);
    });

    test('401 persistente: sessão inválida, sem laço de refresh', () async {
      final m = Montagem();
      await m.store.gravarVinculada(vinculada: true);
      m.backend.respostaMe = erroResposta(401, 'NAO_AUTENTICADO');

      final falha = await capturarFalha(_repositorio(m).perfil);

      expect(falha.message, 'Sua sessão expirou. Tente novamente.');
      expect(m.backend.consultasMe, 2);
      expect(m.backend.refreshes, 1);
    });

    test('429 traz a espera do Retry-After', () async {
      final m = Montagem();
      await m.store.gravarVinculada(vinculada: true);
      m.backend.respostaMe = http.Response(
        jsonEncode({'statusCode': 429, 'internalCode': 'LIMITE_EXCEDIDO'}),
        429,
        headers: {'content-type': 'application/json', 'retry-after': '7'},
      );

      final falha = await capturarFalha(_repositorio(m).perfil);

      expect(falha.ehLimiteExcedido, isTrue);
      expect(falha.retryAfter, const Duration(seconds: 7));
    });

    test('503 vira serviço indisponível', () async {
      final m = Montagem();
      await m.store.gravarVinculada(vinculada: true);
      m.backend.respostaMe = erroResposta(503, 'SERVICO_INDISPONIVEL');

      final falha = await capturarFalha(_repositorio(m).perfil);

      expect(falha.message, 'Serviço indisponível. Tente em instantes.');
    });

    test('erro de rede vira sem conexão', () async {
      final m = Montagem();
      await m.store.gravarVinculada(vinculada: true);
      m.backend.excecaoMe = const SocketException('http://x/maria@example.com');

      expect(await capturarFalha(_repositorio(m).perfil), kFalhaSemConexao);
    });

    test('a mensagem do servidor nunca chega à falha', () async {
      final m = Montagem();
      await m.store.gravarVinculada(vinculada: true);
      m.backend.respostaMe = http.Response(
        jsonEncode({
          'statusCode': 500,
          'internalCode': 'ERRO_INTERNO',
          'message': 'falha para maria@example.com',
        }),
        500,
        headers: {'content-type': 'application/json'},
      );

      final falha = await capturarFalha(_repositorio(m).perfil);

      expect('$falha${falha.message}', isNot(contains('maria')));
    });

    final invalidos = <String, Object?>{
      'corpo que não é objeto': [1],
      'sem nome': {'email': 'a@b.c', 'criadoEm': '2026-11-01T10:00:00Z'},
      'nome com tipo errado': {
        'nome': 3,
        'email': 'a@b.c',
        'criadoEm': '2026-11-01T10:00:00Z',
      },
      'sem e-mail': {'nome': 'A', 'criadoEm': '2026-11-01T10:00:00Z'},
      'e-mail vazio': {
        'nome': 'A',
        'email': '',
        'criadoEm': '2026-11-01T10:00:00Z',
      },
      'sem criadoEm': {'nome': 'A', 'email': 'a@b.c'},
      'criadoEm ilegível': {'nome': 'A', 'email': 'a@b.c', 'criadoEm': 'ontem'},
    };
    for (final MapEntry(:key, :value) in invalidos.entries) {
      test('resposta inválida ($key) não derruba o app', () async {
        final m = Montagem();
        await m.store.gravarVinculada(vinculada: true);
        m.backend.respostaMe = jsonResposta(value!);

        expect(
          await capturarFalha(_repositorio(m).perfil),
          kFalhaRespostaInvalida,
        );
      });
    }
  });

  group('HttpContaRepository depois do vínculo', () {
    test('gravação da flag falhou: o perfil pergunta ao servidor e mostra a '
        'conta (a UI não afirma anônima)', () async {
      final m = Montagem();
      await m.manager.token();
      m.store.falharGravacaoDaVinculada = true;
      final repo = _repositorio(m);

      await repo.vincularGoogle(FakeGoogleIdTokenGateway());
      final conta = await repo.perfil();

      expect(await repo.vinculadaNoAparelho(), isTrue);
      expect(conta, isNotNull);
      expect(m.backend.consultasMe, 1);
    });

    test('flag lida como falsa logo depois do vínculo: o PRIMEIRO perfil '
        'consulta /me uma vez; os seguintes voltam à flag', () async {
      final m = Montagem();
      await m.manager.token();
      m.store.vinculadaLidaFixa = false;
      final repo = _repositorio(m);

      await repo.vincularGoogle(FakeGoogleIdTokenGateway());
      expect(await repo.perfil(), isNotNull);
      expect(m.backend.consultasMe, 1);

      expect(await repo.perfil(), isNull);
      expect(m.backend.consultasMe, 1);
    });

    test('flag falsa logo depois do vínculo e /me 403: anônima', () async {
      final m = Montagem();
      await m.manager.token();
      m.store.vinculadaLidaFixa = false;
      final repo = _repositorio(m);
      await repo.vincularGoogle(FakeGoogleIdTokenGateway());
      m.backend.respostaMe = erroResposta(403, 'ACESSO_NEGADO');

      expect(await repo.perfil(), isNull);
      expect(m.backend.consultasMe, 1);
    });

    test('vínculo que falha ou é cancelado não pula a flag local', () async {
      final m = Montagem();
      await m.manager.token();
      final repo = _repositorio(m);

      await capturarFalha(
        () => repo.vincularGoogle(
          FakeGoogleIdTokenGateway()..resposta = (_) => const IdTokenFalhou(),
        ),
      );

      expect(await repo.perfil(), isNull);
      expect(m.backend.consultasMe, 0);
    });
  });

  group('HttpContaRepository.sair', () {
    test('delega ao SessionManager.sair', () async {
      final m = Montagem();
      await m.manager.token();

      final resultado = await _repositorio(m).sair();

      expect(resultado, ResultadoSaida.concluida);
      expect(m.backend.logouts, 1);
    });
  });

  test('ReparaFailure.ehAcessoNegado só vale para 403', () {
    expect(
      const ReparaFailure.acessoNegado(message: 'x').ehAcessoNegado,
      isTrue,
    );
    expect(
      const ReparaFailure.sessaoInvalida(message: 'x').ehAcessoNegado,
      isFalse,
    );
  });
}
