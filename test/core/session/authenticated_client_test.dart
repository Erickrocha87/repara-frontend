import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:repara/core/api/api_client.dart';
import 'package:repara/core/api/falha_de_api.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';

import 'session_test_support.dart';

/// Revoga o access atual no servidor (o refresh continua valendo).
void _expirarAccess(Montagem m) => m.backend.accessValido = 'revogado';

void main() {
  group('bearer (AC-7)', () {
    test('toda rota comum leva Authorization: Bearer <access>', () async {
      final m = Montagem();
      await m.cliente.get('/x');
      await m.cliente.post('/x', corpo: {'a': 1});

      final comuns = m.backend.pedidos.where((p) => p.url.path == '/x');
      expect(comuns, hasLength(2));
      for (final p in comuns) {
        expect(p.headers['authorization'], 'Bearer access-1');
      }
    });

    test('POST /session/anonymous e /session/refresh nunca levam Authorization '
        'e nao disparam regras de sessao', () async {
      final m = Montagem();
      await m.cliente.get('/x'); // cria a sessao

      await m.cliente.post(
        '/session/anonymous',
        corpo: {'installationId': 'i'},
      );
      final refresh = await capturarFalha(
        () =>
            m.cliente.post('/session/refresh', corpo: {'refreshToken': 'ruim'}),
      );

      expect(refresh, isA<ReparaFailure>()); // 401 passa direto, sem laco
      for (final rota in ['/session/anonymous', '/session/refresh']) {
        for (final p in m.backend.rota('POST', rota)) {
          expect(p.headers.containsKey('authorization'), isFalse, reason: rota);
        }
      }
      // 1 anonima do inicio + 1 chamada direta; 1 refresh e nenhum extra.
      expect(m.backend.anonimas, 2);
      expect(m.backend.refreshes, 1);
    });

    test(
      'renova antes de enviar com 60 s ou menos de validade (AC-8)',
      () async {
        final m = Montagem();
        await m.cliente.get('/x');
        m.agora = m.agora.add(const Duration(minutes: 14, seconds: 30));
        await m.cliente.get('/x');

        expect(m.backend.refreshes, 1);
        expect(m.backend.gets.last.headers['authorization'], 'Bearer access-2');
        expect(m.backend.gets, hasLength(2));
      },
    );
  });

  group('401 concorrente (AC-9)', () {
    test('N chamadas com 401 geram exatamente um refresh e cada uma repete uma vez', () async {
      final m = Montagem();
      await m.cliente.get('/x');
      _expirarAccess(m);
      m.backend.pedidos.clear();
      m.backend.eventos.clear();
      m.backend.atrasoRefresh = const Duration(milliseconds: 30);
      m.store.atrasoGravacao = const Duration(milliseconds: 20);

      final respostas = await Future.wait([
        for (var i = 0; i < 6; i++) m.cliente.get('/x'),
      ]);

      expect(respostas, hasLength(6));
      expect(m.backend.refreshes, 1);
      expect(m.backend.refreshesEnviados, ['refresh-1']);
      final gets = m.backend.gets;
      expect(gets, hasLength(12)); // 6 recusadas + 6 repetidas
      expect(
        gets.where((p) => p.headers['authorization'] == 'Bearer access-1'),
        hasLength(6),
      );
      expect(
        gets.where((p) => p.headers['authorization'] == 'Bearer access-2'),
        hasLength(6),
      );
      expect(m.backend.anonimas, 0); // nenhuma sessao nova depois do clear
    });

    test(
      'o refresh novo e gravado antes de as chamadas serem repetidas',
      () async {
        final m = Montagem();
        await m.cliente.get('/x');
        _expirarAccess(m);
        m.backend.eventos.clear();
        m.store.atrasoGravacao = const Duration(milliseconds: 25);

        await Future.wait([m.cliente.get('/x'), m.cliente.get('/x')]);

        final gravou = m.backend.eventos.indexOf('store:refresh-2');
        final repetiu = m.backend.eventos.indexOf('get:Bearer access-2');
        expect(gravou, isNonNegative);
        expect(repetiu, greaterThan(gravou));
        expect(await m.store.lerRefreshToken(), 'refresh-2');
      },
    );
  });

  group('401 com access que ja nao e o atual (AC-10)', () {
    test('repete com o token atual sem novo refresh', () async {
      final m = Montagem();
      await m.cliente.get('/x');
      _expirarAccess(m);
      m.backend.pedidos.clear();
      // A 1a chamada recebe o 401 logo; a 2a recebe o seu 401 bem depois,
      // quando o refresh da primeira ja terminou.
      m.backend.atrasoGet = (p) =>
          p.headers['authorization'] == 'Bearer access-1' &&
              m.backend.gets.length > 1
          ? const Duration(milliseconds: 120)
          : Duration.zero;
      m.backend.atrasoRefresh = const Duration(milliseconds: 10);

      final primeira = m.cliente.get('/x');
      await Future<void>.delayed(const Duration(milliseconds: 1));
      final segunda = m.cliente.get('/x');
      await Future.wait([primeira, segunda]);

      expect(m.backend.refreshes, 1);
      final autorizacoes = [
        for (final p in m.backend.gets) p.headers['authorization'],
      ];
      expect(autorizacoes.where((a) => a == 'Bearer access-2'), hasLength(2));
    });

    test(
      'segundo 401 na mesma chamada vira sessaoInvalida, sem laco',
      () async {
        final m = Montagem();
        await m.cliente.get('/x');
        m.backend.pedidos.clear();
        m.backend.respostaGet = (_) => erroResposta(401, 'NAO_AUTENTICADO');

        final falha = await capturarFalha(() => m.cliente.get('/x'));

        expect(falha.toString(), contains('sessaoInvalida'));
        expect(m.backend.gets, hasLength(2)); // original + uma repeticao
        expect(m.backend.refreshes, 1);
      },
    );

    for (final entrada in {
      'corpo vazio': http.Response('', 401),
      'HTML de portal cativo': http.Response(
        '<html>entre na rede</html>',
        401,
        headers: {'content-type': 'text/html'},
      ),
      'JSON sem internalCode': jsonResposta({'statusCode': 401}, 401),
    }.entries) {
      test('401 sem envelope NAO_AUTENTICADO (${entrada.key}) nao renova '
          'nem cria sessao (M5)', () async {
        final m = Montagem();
        await m.cliente.get('/x');
        m.backend.pedidos.clear();
        m.backend.respostaGet = (_) => entrada.value;

        final falha = await capturarFalha(() => m.cliente.get('/x'));

        expect(falha, isA<ReparaFailure>());
        expect(m.backend.refreshes, 0);
        expect(m.backend.anonimas, 0);
        expect(m.backend.gets, hasLength(1));
        expect(m.manager.identidade, 1);
        expect(await m.store.lerRefreshToken(), 'refresh-1');
      });
    }
  });

  group('refresh recusado ou indisponivel (AC-11)', () {
    test(
      'refresh 401: nova sessao anonima unica e a chamada e repetida uma vez',
      () async {
        final m = Montagem();
        await m.cliente.get('/x');
        _expirarAccess(m);
        m.backend.refreshesValidos.clear();
        m.backend.pedidos.clear();
        m.backend.atrasoRefresh = const Duration(milliseconds: 20);

        final respostas = await Future.wait([
          for (var i = 0; i < 5; i++) m.cliente.get('/x'),
        ]);

        expect(respostas, hasLength(5));
        expect(m.backend.refreshes, 1);
        expect(m.backend.anonimas, 1);
        expect(
          m.backend.gets.where(
            (p) => p.headers['authorization'] == 'Bearer access-2',
          ),
          hasLength(5),
        );
        expect(await m.store.lerRefreshToken(), 'refresh-2');
        expect(m.manager.identidade, 2);
      },
    );

    for (final status in [429, 503, 500]) {
      test(
        'refresh $status mantem tokens, devolve a falha e nao cria sessao',
        () async {
          final m = Montagem();
          await m.cliente.get('/x');
          _expirarAccess(m);
          m.backend.falhaRefresh = status;
          m.backend.pedidos.clear();

          final falha = await capturarFalha(() => m.cliente.get('/x'));

          expect(falha.toString(), isNot(contains('sessaoInvalida')));
          expect(m.backend.anonimas, 0);
          expect(m.backend.gets, hasLength(1));
          expect(await m.store.lerRefreshToken(), 'refresh-1');
          expect(m.manager.identidade, 1);
        },
      );
    }

    test('refresh com timeout devolve tempoEsgotado e mantem tokens', () async {
      final m = Montagem();
      await m.cliente.get('/x');
      _expirarAccess(m);
      m.backend.excecaoRefresh = TimeoutException('simulado');
      m.backend.pedidos.clear();

      final falha = await capturarFalha(() => m.cliente.get('/x'));

      expect(falha, kFalhaTempoEsgotado);
      expect(m.backend.anonimas, 0);
      expect(await m.store.lerRefreshToken(), 'refresh-1');
    });
  });

  group('o que NAO dispara refresh (AC-12)', () {
    test('503 SERVICO_INDISPONIVEL nao renova nem cria sessao', () async {
      final m = Montagem();
      await m.cliente.get('/x');
      m.backend.pedidos.clear();
      m.backend.respostaGet = (_) => erroResposta(503, 'SERVICO_INDISPONIVEL');

      final falha = await capturarFalha(() => m.cliente.get('/x'));

      expect(falha.toString(), contains('servicoIndisponivel'));
      expect(m.backend.refreshes, 0);
      expect(m.backend.anonimas, 0);
      expect(m.backend.gets, hasLength(1));
    });

    test('401 TOKEN_GOOGLE_INVALIDO nao renova', () async {
      final m = Montagem();
      await m.cliente.get('/x');
      m.backend.pedidos.clear();
      m.backend.respostaGet = (_) => erroResposta(401, 'TOKEN_GOOGLE_INVALIDO');

      final falha = await capturarFalha(() => m.cliente.get('/x'));

      expect(falha.toString(), contains('loginGoogleFalhou'));
      expect(m.backend.refreshes, 0);
      expect(m.backend.anonimas, 0);
      expect(m.backend.gets, hasLength(1));
    });

    test('401 com codigo desconhecido nao renova', () async {
      final m = Montagem();
      await m.cliente.get('/x');
      m.backend.pedidos.clear();
      m.backend.respostaGet = (_) => erroResposta(401, 'OUTRO_CODIGO');

      await capturarFalha(() => m.cliente.get('/x'));

      expect(m.backend.refreshes, 0);
      expect(m.backend.gets, hasLength(1));
    });

    test('403 e 404 passam sem tocar na sessao', () async {
      final m = Montagem();
      await m.cliente.get('/x');
      m.backend.pedidos.clear();
      m.backend.respostaGet = (_) => erroResposta(403, 'ACESSO_NEGADO');
      await capturarFalha(() => m.cliente.get('/x'));
      m.backend.respostaGet = (_) => erroResposta(404, null);
      await capturarFalha(() => m.cliente.get('/x'));

      expect(m.backend.refreshes, 0);
      expect(m.backend.anonimas, 0);
    });
  });

  group('fabrica de requisicao (multipart)', () {
    test('recria a requisicao a cada tentativa, com o token certo', () async {
      final m = Montagem();
      await m.cliente.get('/x');
      _expirarAccess(m);
      m.backend.pedidos.clear();
      var construcoes = 0;

      final resposta = await m.cliente.enviar((abortar) {
        construcoes++;
        final r = http.AbortableMultipartRequest(
          'POST',
          m.api.uri('/x'),
          abortTrigger: abortar,
        )..fields['campo'] = 'valor';
        r.files.add(
          http.MultipartFile.fromBytes('fotos', [1, 2, 3], filename: 'a.jpg'),
        );
        return r;
      }, contexto: ContextoFalha.envio);

      expect(resposta.status, 200);
      // Uma vez para detectar a rota, uma por tentativa (2).
      expect(construcoes, 3);
      final posts = m.backend.rota('POST', '/x').toList();
      expect(posts, hasLength(2));
      expect(posts[0].headers['authorization'], 'Bearer access-1');
      expect(posts[1].headers['authorization'], 'Bearer access-2');
      for (final p in posts) {
        expect(p.body, contains('name="campo"'));
        expect(p.body, contains('name="fotos"'));
      }
      expect(m.backend.refreshes, 1);
    });
  });

  group('origem do bearer e rota publica (L6)', () {
    for (final url in [
      'https://outro.exemplo.com/x',
      'http://api.exemplo.com.br/x',
      'https://api.exemplo.com.br:8443/x',
      'https://api.exemplo.com.br.evil.com/x',
    ]) {
      test('URL de outra origem ($url) falha sem enviar o bearer', () async {
        final m = Montagem();
        await m.cliente.get('/x');
        m.backend.pedidos.clear();

        final falha = await capturarFalha(
          () => m.cliente.enviar(
            (abortar) => http.AbortableRequest(
              'GET',
              Uri.parse(url),
              abortTrigger: abortar,
            ),
            contexto: ContextoFalha.leitura,
          ),
        );

        expect(falha, kFalhaInesperada);
        expect(m.backend.pedidos, isEmpty);
        expect('$falha ${falha.message}', isNot(contains('evil')));
      });
    }

    test('mesma origem com host em maiusculas continua valendo', () async {
      final m = Montagem();
      final resposta = await m.cliente.enviar(
        (abortar) => http.AbortableRequest(
          'GET',
          Uri.parse('https://API.EXEMPLO.COM.BR/x'),
          abortTrigger: abortar,
        ),
        contexto: ContextoFalha.leitura,
      );
      expect(resposta.status, 200);
      expect(m.backend.gets.single.headers['authorization'], 'Bearer access-1');
    });

    test('metodo em minusculas na rota publica nao leva bearer', () async {
      final m = Montagem();
      await m.cliente.enviar(
        (abortar) => http.AbortableRequest(
          'post',
          m.api.uri('/session/anonymous'),
          abortTrigger: abortar,
        ),
        contexto: ContextoFalha.conta,
      );

      final pedido = m.backend.rota('POST', '/session/anonymous').single;
      expect(pedido.headers.containsKey('authorization'), isFalse);
      expect(m.manager.accessAtual, isNull); // nenhuma sessao foi criada antes
    });

    test('rotaPublica explicito nao chama a fabrica para sondar', () async {
      final m = Montagem();
      var construcoes = 0;
      http.BaseRequest fabrica(Future<void> abortar) {
        construcoes++;
        return http.AbortableRequest(
          'GET',
          m.api.uri('/x'),
          abortTrigger: abortar,
        );
      }

      await m.cliente.enviar(
        fabrica,
        contexto: ContextoFalha.leitura,
        rotaPublica: false,
      );

      expect(construcoes, 1);
      expect(m.backend.gets.single.headers['authorization'], 'Bearer access-1');
    });

    test('rotaPublica: true envia direto, sem sessao nem bearer', () async {
      final m = Montagem();
      // O servidor de teste responde 401 a quem chega sem bearer: o ponto e
      // que ele chegou sem bearer e sem disparar sessao nem renovacao.
      final falha = await capturarFalha(
        () => m.cliente.enviar(
          (abortar) => http.AbortableRequest(
            'GET',
            m.api.uri('/x'),
            abortTrigger: abortar,
          ),
          contexto: ContextoFalha.leitura,
          rotaPublica: true,
        ),
      );

      expect(falha, isA<ReparaFailure>());
      expect(
        m.backend.gets.single.headers.containsKey('authorization'),
        isFalse,
      );
      expect(m.manager.accessAtual, isNull);
      expect(m.backend.anonimas, 0);
    });
  });

  group('sanitizacao (AC-13)', () {
    test('fabrica que lanca com a URI vira falha fixa sem a URI', () async {
      final m = Montagem();
      final falha = await capturarFalha(
        () => m.cliente.enviar(
          (_) => throw ArgumentError('http://x?lat=1&lng=2'),
          contexto: ContextoFalha.leitura,
        ),
      );
      expect(falha, kFalhaInesperada);
      expect('$falha ${falha.message}', isNot(contains('http://x')));
      expect('$falha ${falha.message}', isNot(contains('lat')));
    });

    test(
      'falhas e toString nao carregam token, refresh ou installationId',
      () async {
        final m = Montagem();
        await m.cliente.get('/x');
        _expirarAccess(m);
        m.backend.falhaRefresh = 503;
        final falha = await capturarFalha(() => m.cliente.get('/x'));
        final id = (await m.store.lerInstallationId())!;
        final texto = '$falha${m.cliente}${m.manager}${m.store}';

        for (final segredo in ['access-1', 'refresh-1', id, 'api.exemplo']) {
          expect(texto, isNot(contains(segredo)));
        }
      },
    );
  });
}
