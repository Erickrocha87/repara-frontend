import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repara/core/api/falha_de_api.dart';
import 'package:repara/core/session/sessao_tokens.dart';
import 'package:repara/core/session/session_store.dart';
import 'package:repara/core/session/uuid_v4.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';

import 'session_test_support.dart';

final RegExp _uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

void main() {
  group('gerarUuidV4', () {
    test('tem o formato v4 e variante RFC 4122', () {
      for (var i = 0; i < 50; i++) {
        expect(gerarUuidV4(), matches(_uuid));
      }
    });

    test('valores distintos a cada chamada', () {
      expect({for (var i = 0; i < 100; i++) gerarUuidV4()}.length, 100);
    });

    test('com Random fixo e deterministico (injetavel para teste)', () {
      expect(gerarUuidV4(Random(7)), gerarUuidV4(Random(7)));
      expect(gerarUuidV4(Random(7)), matches(_uuid));
    });
  });

  group('InMemorySessionStore', () {
    test('guarda e le refresh, installationId e vinculada', () async {
      final store = InMemorySessionStore();
      expect(await store.lerRefreshToken(), isNull);
      expect(await store.lerInstallationId(), isNull);
      expect(await store.lerVinculada(), isFalse);
      await store.gravarRefreshToken('r');
      await store.gravarInstallationId('i');
      await store.gravarVinculada(vinculada: true);
      expect(await store.lerRefreshToken(), 'r');
      expect(await store.lerInstallationId(), 'i');
      expect(await store.lerVinculada(), isTrue);
    });

    test(
      'limparSessao apaga refresh e vinculo, mas mantem installationId',
      () async {
        final store = InMemorySessionStore();
        await store.gravarRefreshToken('r');
        await store.gravarInstallationId('i');
        await store.gravarVinculada(vinculada: true);
        await store.limparSessao();
        expect(await store.lerRefreshToken(), isNull);
        expect(await store.lerVinculada(), isFalse);
        expect(await store.lerInstallationId(), 'i');
      },
    );

    test('toString nao expoe valores', () async {
      final store = InMemorySessionStore();
      await store.gravarRefreshToken('segredo-refresh');
      await store.gravarInstallationId('segredo-instalacao');
      expect('$store', isNot(contains('segredo')));
    });
  });

  group('SessaoTokens.deJson', () {
    Map<String, Object?> valido() => {
      'accessToken': 'a',
      'accessTokenExpiraEm': '2026-11-22T12:15:00Z',
      'refreshToken': 'r',
      'refreshTokenExpiraEm': '2027-02-20T12:00:00Z',
    };

    test('le a resposta valida', () {
      final tokens = SessaoTokens.deJson(valido());
      expect(tokens.accessToken, 'a');
      expect(tokens.refreshToken, 'r');
      expect(tokens.accessExpiraEm, DateTime.utc(2026, 11, 22, 12, 15));
    });

    for (final chave in [
      'accessToken',
      'accessTokenExpiraEm',
      'refreshToken',
    ]) {
      test('sem $chave vira respostaInvalida', () {
        final json = valido()..remove(chave);
        expect(
          () => SessaoTokens.deJson(json),
          throwsA(kFalhaRespostaInvalida),
        );
      });
    }

    test('tipo errado, data ilegivel e corpo que nao e objeto', () {
      expect(
        () => SessaoTokens.deJson(valido()..['accessToken'] = 3),
        throwsA(kFalhaRespostaInvalida),
      );
      expect(
        () => SessaoTokens.deJson(valido()..['refreshToken'] = ''),
        throwsA(kFalhaRespostaInvalida),
      );
      expect(
        () => SessaoTokens.deJson(valido()..['accessTokenExpiraEm'] = 'ontem'),
        throwsA(kFalhaRespostaInvalida),
      );
      expect(() => SessaoTokens.deJson([1]), throwsA(kFalhaRespostaInvalida));
      expect(() => SessaoTokens.deJson(null), throwsA(kFalhaRespostaInvalida));
    });

    test('toString nao expoe tokens (AC-13)', () {
      expect('${SessaoTokens.deJson(valido())}', isNot(contains('a,')));
      expect('${SessaoTokens.deJson(valido())}', 'SessaoTokens(...)');
    });
  });

  group('SessionManager: sessao anonima (AC-6)', () {
    test(
      'store vazio: um POST /session/anonymous, sem Authorization',
      () async {
        final m = Montagem();
        final access = await m.manager.token();

        expect(access, 'access-1');
        expect(m.backend.anonimas, 1);
        final pedido = m.backend.rota('POST', '/session/anonymous').single;
        expect(pedido.headers.containsKey('authorization'), isFalse);
        final corpo = jsonDecode(pedido.body) as Map<String, Object?>;
        expect(corpo.keys, unorderedEquals(['installationId', 'plataforma']));
        expect(corpo['installationId'], matches(_uuid));
        expect(corpo['plataforma'], 'ANDROID');
      },
    );

    test('refresh vai para o store; installationId e persistido', () async {
      final m = Montagem();
      await m.manager.token();

      expect(await m.store.lerRefreshToken(), 'refresh-1');
      final corpo =
          jsonDecode(m.backend.pedidos.first.body) as Map<String, Object?>;
      expect(await m.store.lerInstallationId(), corpo['installationId']);
      expect(await m.store.lerVinculada(), isFalse);
    });

    test('installationId e gerado uma unica vez e reutilizado', () async {
      final m = Montagem();
      await m.manager.token();
      // Refresh recusado: obriga uma segunda sessao anonima.
      m.backend.refreshesValidos.clear();
      m.agora = m.agora.add(const Duration(minutes: 14));
      await m.manager.token();

      final ids = [
        for (final p in m.backend.rota('POST', '/session/anonymous'))
          (jsonDecode(p.body) as Map<String, Object?>)['installationId'],
      ];
      expect(ids, hasLength(2));
      expect(ids[0], ids[1]);
    });

    test('installationId ja guardado e reutilizado entre execucoes', () async {
      final m = Montagem();
      await m.store.gravarInstallationId(
        '11111111-1111-4111-8111-111111111111',
      );
      await m.manager.token();

      final corpo =
          jsonDecode(m.backend.pedidos.first.body) as Map<String, Object?>;
      expect(corpo['installationId'], '11111111-1111-4111-8111-111111111111');
    });

    test(
      'chamadas concorrentes fazem um unico POST anonimo (single-flight)',
      () async {
        final m = Montagem();
        final resultados = await Future.wait([
          for (var i = 0; i < 6; i++) m.manager.token(),
        ]);

        expect(m.backend.anonimas, 1);
        expect(resultados.toSet(), {'access-1'});
      },
    );

    test('plataforma fora do contrato falha sem requisicao', () async {
      final m = Montagem(plataforma: () => null);
      final falha = await capturarFalha(m.manager.token);

      expect(falha, isA<ReparaFailure>());
      expect(m.backend.pedidos, isEmpty);
    });

    test('resposta sem campo obrigatorio vira respostaInvalida', () async {
      final m = Montagem();
      m.backend.respostaAnonima = jsonResposta({'accessToken': 'a'}, 201);
      final falha = await capturarFalha(m.manager.token);

      expect(falha, kFalhaRespostaInvalida);
      expect(await m.store.lerRefreshToken(), isNull);
      expect(m.manager.accessAtual, isNull);
    });

    test('falha da criacao (429) sobe e nao guarda nada', () async {
      final m = Montagem();
      m.backend.falhaAnonima = 429;
      final falha = await capturarFalha(m.manager.token);

      expect(falha.toString(), contains('limiteExcedido'));
      expect(await m.store.lerRefreshToken(), isNull);
      expect(m.manager.accessAtual, isNull);
      expect(m.manager.identidade, 0);
    });
  });

  group('SessionManager: renovacao proativa (AC-8)', () {
    test('com mais de 60 s de validade reutiliza o access', () async {
      final m = Montagem();
      await m.manager.token();
      m.agora = m.agora.add(const Duration(minutes: 15, seconds: -61));

      expect(await m.manager.token(), 'access-1');
      expect(m.backend.refreshes, 0);
    });

    test('com 60 s ou menos renova antes de enviar', () async {
      final m = Montagem();
      await m.manager.token();
      m.agora = m.agora.add(const Duration(minutes: 15, seconds: -60));

      expect(await m.manager.token(), 'access-2');
      expect(m.backend.refreshes, 1);
      expect(m.backend.refreshesEnviados, ['refresh-1']);
    });

    test('access expirado renova uma vez para chamadas concorrentes', () async {
      final m = Montagem();
      await m.manager.token();
      m.agora = m.agora.add(const Duration(hours: 1));
      m.backend.atrasoRefresh = const Duration(milliseconds: 20);

      final resultados = await Future.wait([
        for (var i = 0; i < 5; i++) m.manager.token(),
      ]);

      expect(m.backend.refreshes, 1);
      expect(resultados.toSet(), {'access-2'});
    });

    test('refresh nao leva Authorization e usa o refresh guardado', () async {
      final m = Montagem();
      await m.manager.token();
      m.agora = m.agora.add(const Duration(minutes: 14, seconds: 30));
      await m.manager.token();

      final pedido = m.backend.rota('POST', '/session/refresh').single;
      expect(pedido.headers.containsKey('authorization'), isFalse);
      expect(jsonDecode(pedido.body), {'refreshToken': 'refresh-1'});
    });

    test('renovar nao muda a identidade; sessao nova sim', () async {
      final m = Montagem();
      await m.manager.token();
      expect(m.manager.identidade, 1);
      m.agora = m.agora.add(const Duration(minutes: 14, seconds: 30));
      await m.manager.token();
      expect(m.manager.identidade, 1);
    });
  });

  group('SessionManager: rotacao e store (AC-9, AC-13)', () {
    test('grava o refresh novo antes de liberar quem esperava', () async {
      final m = Montagem();
      await m.manager.token();
      m.store.atrasoGravacao = const Duration(milliseconds: 30);
      m.agora = m.agora.add(const Duration(hours: 1));
      m.backend.eventos.clear();

      final access = await m.manager.token();
      m.backend.eventos.add('liberou:$access');

      expect(m.backend.eventos, ['store:refresh-2', 'liberou:access-2']);
    });

    test('o refresh antigo nunca e reutilizado', () async {
      final m = Montagem();
      await m.manager.token();
      for (var i = 0; i < 3; i++) {
        m.agora = m.agora.add(const Duration(minutes: 14, seconds: 30));
        await m.manager.token();
      }

      expect(m.backend.refreshesEnviados, [
        'refresh-1',
        'refresh-2',
        'refresh-3',
      ]);
    });

    test(
      'falha ao gravar mantem tokens em memoria e reporta sem segredo',
      () async {
        final m = Montagem();
        await m.manager.token();
        m.store.falharGravacaoDoRefresh = true;
        m.agora = m.agora.add(const Duration(minutes: 14, seconds: 30));

        expect(await m.manager.token(), 'access-2');
        // A proxima renovacao usa o refresh novo (em memoria), nao o antigo.
        m.agora = m.agora.add(const Duration(minutes: 14, seconds: 30));
        expect(await m.manager.token(), 'access-3');

        expect(m.backend.refreshesEnviados, ['refresh-1', 'refresh-2']);
        expect(m.backend.anonimas, 1);
        expect(m.reportes, isNotEmpty);
        for (final r in m.reportes) {
          expect(r, isNot(contains('refresh-')));
          expect(r, isNot(contains('access-')));
        }
      },
    );

    test('falha de gravacao reporta ao FlutterError sem token', () async {
      final erros = <FlutterErrorDetails>[];
      final anterior = FlutterError.onError;
      FlutterError.onError = erros.add;
      addTearDown(() => FlutterError.onError = anterior);

      final store = StoreDeTeste(<String>[])..falharGravacaoDoRefresh = true;
      final m = Montagem(storeProprio: store, reportarPadrao: true);
      expect(await m.manager.token(), 'access-1');

      expect(erros, isNotEmpty);
      for (final e in erros) {
        expect('${e.exception}', isNot(contains('refresh-')));
        expect(e.stack, isNull);
      }
    });

    test('toString do manager nao expoe tokens nem installationId', () async {
      final m = Montagem();
      await m.manager.token();
      final texto = '${m.manager}${m.cliente}${m.store}';

      expect(texto, isNot(contains('access-')));
      expect(texto, isNot(contains('refresh-')));
      final id = await m.store.lerInstallationId();
      expect(texto, isNot(contains(id!)));
    });
  });

  group('SessionManager: refresh recusado ou indisponivel (AC-11)', () {
    test('401 no refresh apaga o guardado e cria UMA sessao nova', () async {
      final m = Montagem();
      await m.manager.token();
      m.backend.refreshesValidos.clear();
      m.agora = m.agora.add(const Duration(hours: 1));
      m.backend.atrasoRefresh = const Duration(milliseconds: 20);
      m.backend.eventos.clear();

      final resultados = await Future.wait([
        for (var i = 0; i < 5; i++) m.manager.token(),
      ]);

      expect(m.backend.refreshes, 1);
      expect(m.backend.anonimas, 2);
      expect(resultados.toSet(), {'access-2'});
      expect(m.backend.eventos.first, 'store:limpar');
      expect(await m.store.lerRefreshToken(), 'refresh-2');
      expect(m.manager.identidade, 2);
    });

    for (final status in [429, 503, 500, 502]) {
      test('refresh com $status mantem tokens e nao cria sessao', () async {
        final m = Montagem();
        await m.manager.token();
        m.agora = m.agora.add(const Duration(hours: 1));
        m.backend.falhaRefresh = status;

        final falha = await capturarFalha(m.manager.token);

        expect(falha, isA<ReparaFailure>());
        expect(m.backend.anonimas, 1);
        expect(await m.store.lerRefreshToken(), 'refresh-1');
        expect(m.manager.accessAtual, 'access-1');
        expect(m.manager.identidade, 1);
      });
    }

    test('refresh com timeout mantem tokens e nao cria sessao', () async {
      final m = Montagem();
      await m.manager.token();
      m.agora = m.agora.add(const Duration(hours: 1));
      m.backend.excecaoRefresh = TimeoutException('x');

      final falha = await capturarFalha(m.manager.token);

      expect(falha, kFalhaTempoEsgotado);
      expect(m.backend.anonimas, 1);
      expect(await m.store.lerRefreshToken(), 'refresh-1');
    });

    test(
      'depois da falha transitoria a proxima chamada tenta de novo',
      () async {
        final m = Montagem();
        await m.manager.token();
        m.agora = m.agora.add(const Duration(hours: 1));
        m.backend.falhaRefresh = 503;
        await capturarFalha(m.manager.token);
        m.backend.falhaRefresh = null;

        expect(await m.manager.token(), 'access-2');
        expect(m.backend.refreshes, 2);
      },
    );
  });

  group('SessionManager.exclusivo', () {
    test('serializa as execucoes', () async {
      final m = Montagem();
      final ordem = <String>[];
      Future<void> tarefa(String nome) => m.manager.exclusivo(() async {
        ordem.add('inicio:$nome');
        await Future<void>.delayed(const Duration(milliseconds: 10));
        ordem.add('fim:$nome');
      });

      await Future.wait([tarefa('a'), tarefa('b'), tarefa('c')]);

      expect(ordem, [
        'inicio:a',
        'fim:a',
        'inicio:b',
        'fim:b',
        'inicio:c',
        'fim:c',
      ]);
    });

    test('libera a trava quando a acao falha', () async {
      final m = Montagem();
      await expectLater(
        m.manager.exclusivo<void>(() async => throw StateError('x')),
        throwsStateError,
      );
      expect(await m.manager.exclusivo(() async => 7), 7);
    });

    test(
      'dentro da trava e possivel renovar (reentrante, sem deadlock)',
      () async {
        final m = Montagem();
        await m.manager.token();
        m.agora = m.agora.add(const Duration(hours: 1));

        final access = await m.manager
            .exclusivo(() => m.manager.token())
            .timeout(const Duration(seconds: 2));

        expect(access, 'access-2');
      },
    );

    test('refresh de fora espera a trava terminar', () async {
      final m = Montagem();
      await m.manager.token();
      m.agora = m.agora.add(const Duration(hours: 1));
      final eventos = <String>[];

      final trava = m.manager.exclusivo(() async {
        eventos.add('trava:inicio');
        await Future<void>.delayed(const Duration(milliseconds: 40));
        eventos.add('trava:fim');
      });
      await Future<void>.delayed(Duration.zero);
      final refresh = m.manager.token().then((a) {
        eventos.add('refresh:$a');
      });
      await Future.wait([trava, refresh]);

      expect(eventos, ['trava:inicio', 'trava:fim', 'refresh:access-2']);
      expect(m.backend.refreshes, 1);
    });

    test(
      'refresh de fora em espera + 401 dentro da trava nao trava (deadlock)',
      () async {
        final m = Montagem();
        await m.manager.token();
        m.agora = m.agora.add(const Duration(hours: 1));

        final trava = m.manager.exclusivo(() async {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          return m.manager.renovarAposRejeicao('access-1');
        });
        await Future<void>.delayed(Duration.zero);
        final fora = m.manager.token();

        final resultados = await Future.wait([trava, fora])
            .timeout(const Duration(seconds: 2));

        expect(resultados.toSet(), {'access-2'});
        expect(m.backend.refreshes, 1);
      },
    );
  });
}
