import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:repara/core/api/api_client.dart';
import 'package:repara/core/api/falha_de_api.dart';
import 'package:repara/core/session/sessao_tokens.dart';
import 'package:repara/core/session/session_manager.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';

import 'session_test_support.dart';

Map<String, Object?> _tokens({
  Object? access = 'a',
  Object? refresh = 'r',
  Object? expira = '2026-11-22T12:15:00Z',
}) => {
  'accessToken': access,
  'refreshToken': refresh,
  'accessTokenExpiraEm': expira,
};

void main() {
  group('SessaoTokens: tamanho, charset e fuso (L2, M3)', () {
    test('aceita JWT (base64url com pontos) e refresh base64url', () {
      final jwt = '${'a' * 20}.${'B_-9' * 5}.${'c' * 30}';
      final tokens = SessaoTokens.deJson(
        _tokens(access: jwt, refresh: 'Ab-_9' * 8),
      );
      expect(tokens.accessToken, jwt);
    });

    test('access de ate 4096 caracteres passa e de 4097 falha', () {
      expect(
        SessaoTokens.deJson(_tokens(access: 'a' * kAccessTokenMaxCaracteres)),
        isA<SessaoTokens>(),
      );
      expect(
        () => SessaoTokens.deJson(
          _tokens(access: 'a' * (kAccessTokenMaxCaracteres + 1)),
        ),
        throwsA(kFalhaRespostaInvalida),
      );
    });

    test('refresh de ate 256 caracteres passa e de 257 falha', () {
      expect(
        SessaoTokens.deJson(_tokens(refresh: 'r' * kRefreshTokenMaxCaracteres)),
        isA<SessaoTokens>(),
      );
      expect(
        () => SessaoTokens.deJson(
          _tokens(refresh: 'r' * (kRefreshTokenMaxCaracteres + 1)),
        ),
        throwsA(kFalhaRespostaInvalida),
      );
    });

    for (final ruim in [
      'com espaco',
      'quebra\nlinha',
      'acentuação',
      'a=b',
      'a/b+c',
      'Bearer x',
    ]) {
      test('refresh com caractere fora de base64url falha: "$ruim"', () {
        expect(
          () => SessaoTokens.deJson(_tokens(refresh: ruim)),
          throwsA(kFalhaRespostaInvalida),
        );
      });
    }

    for (final ruim in ['com espaco', 'a\r\nb', 'ação', 'a;b', 'a,b']) {
      test('access com caractere fora de base64url/JWT falha: "$ruim"', () {
        expect(
          () => SessaoTokens.deJson(_tokens(access: ruim)),
          throwsA(kFalhaRespostaInvalida),
        );
      });
    }

    for (final ruim in [
      '2026-11-22T12:15:00',
      '2026-11-22T12:15:00.123',
      '2026-11-22',
      '2026-11-22 12:15:00',
      '20261122T121500',
    ]) {
      test('data sem fuso e rejeitada: "$ruim"', () {
        expect(
          () => SessaoTokens.deJson(_tokens(expira: ruim)),
          throwsA(kFalhaRespostaInvalida),
        );
      });
    }

    test('datas com Z e com deslocamento viram o mesmo instante UTC', () {
      final z = SessaoTokens.deJson(_tokens(expira: '2026-11-22T12:15:00Z'));
      final offset = SessaoTokens.deJson(
        _tokens(expira: '2026-11-22T09:15:00-03:00'),
      );
      final fracionada = SessaoTokens.deJson(
        _tokens(expira: '2026-11-22T12:15:00.000Z'),
      );
      expect(offset.accessExpiraEm, z.accessExpiraEm);
      expect(fracionada.accessExpiraEm, z.accessExpiraEm);
      expect(z.accessExpiraEm.isUtc, isTrue);
      expect(offset.accessExpiraEm.isUtc, isTrue);
    });
  });

  group('renovacao imune ao relogio do aparelho (M3)', () {
    test('aparelho ADIANTADO 1 h: nao renova sem necessidade', () async {
      final m = Montagem()..desvioAparelho = const Duration(hours: 1);
      await m.manager.token();
      m.agora = m.agora.add(const Duration(minutes: 5));

      expect(await m.manager.token(), 'access-1');
      expect(m.backend.refreshes, 0);
    });

    test('aparelho ADIANTADO 1 h: ainda renova na hora certa', () async {
      final m = Montagem()..desvioAparelho = const Duration(hours: 1);
      await m.manager.token();
      m.agora = m.agora.add(const Duration(minutes: 14, seconds: 10));

      expect(await m.manager.token(), 'access-2');
      expect(m.backend.refreshes, 1);
    });

    test('aparelho ATRASADO 1 h: renova quando o access esta para expirar '
        '(nao usa o access vencido)', () async {
      final m = Montagem()..desvioAparelho = const Duration(hours: -1);
      await m.manager.token();
      m.agora = m.agora.add(const Duration(minutes: 14, seconds: 10));

      expect(await m.manager.token(), 'access-2');
      expect(m.backend.refreshes, 1);
    });

    test('aparelho ATRASADO: nao renova antes do tempo', () async {
      final m = Montagem()..desvioAparelho = const Duration(hours: -1);
      await m.manager.token();
      m.agora = m.agora.add(const Duration(minutes: 10));

      expect(await m.manager.token(), 'access-1');
      expect(m.backend.refreshes, 0);
    });

    test('ajuste do relogio durante o uso nao muda a validade', () async {
      final m = Montagem();
      await m.manager.token();
      m.desvioAparelho = const Duration(days: 30); // usuario mexe no relogio
      m.agora = m.agora.add(const Duration(minutes: 1));

      expect(await m.manager.token(), 'access-1');
      expect(m.backend.refreshes, 0);
    });

    test('expira no passado segundo o Date do servidor e invalido', () async {
      final m = Montagem();
      m.backend.duracaoAccess = const Duration(seconds: -5);

      final falha = await capturarFalha(m.manager.token);

      expect(falha, kFalhaRespostaInvalida);
      expect(m.manager.accessAtual, isNull);
      expect(await m.store.lerRefreshToken(), isNull);
      expect(m.manager.identidade, 0);
    });

    test('expira igual ao Date do servidor tambem e invalido', () async {
      final m = Montagem();
      m.backend.duracaoAccess = Duration.zero;

      expect(await capturarFalha(m.manager.token), kFalhaRespostaInvalida);
    });

    test('sem Date e com aparelho ADIANTADO: renova no maximo a cada 30 s '
        'e a estimativa nunca passa de 15 min', () async {
      final m = Montagem()
        ..desvioAparelho = const Duration(hours: 1)
        ..backend.enviarDate = false;

      await m.manager.token(); // sessao; vida estimada = 0
      await m.manager.token();
      await m.manager.token();
      expect(m.backend.refreshes, 0); // menos de 30 s desde a recepcao

      m.agora = m.agora.add(const Duration(seconds: 31));
      expect(await m.manager.token(), 'access-2');
      expect(await m.manager.token(), 'access-2');
      expect(m.backend.refreshes, 1);

      m.agora = m.agora.add(const Duration(seconds: 31));
      expect(await m.manager.token(), 'access-3');
      expect(m.backend.refreshes, 2);
    });

    test('sem Date e com aparelho ATRASADO: vida limitada a 15 min', () async {
      final m = Montagem()
        ..desvioAparelho = const Duration(hours: -1)
        ..backend.enviarDate = false;
      await m.manager.token();

      m.agora = m.agora.add(const Duration(minutes: 10));
      expect(await m.manager.token(), 'access-1');
      m.agora = m.agora.add(const Duration(minutes: 4, seconds: 10));
      expect(await m.manager.token(), 'access-2');
      expect(m.backend.refreshes, 1);
    });

    test(
      'validade curta (20 s) nunca renova mais de 1 vez a cada 30 s',
      () async {
        final m = Montagem()
          ..backend.duracaoAccess = const Duration(seconds: 20);
        await m.manager.token();

        for (var i = 0; i < 5; i++) {
          m.agora = m.agora.add(const Duration(seconds: 5));
          await m.manager.token();
        }
        expect(m.backend.refreshes, 0); // 25 s desde a recepcao

        m.agora = m.agora.add(const Duration(seconds: 6));
        expect(await m.manager.token(), 'access-2');
        for (var i = 0; i < 5; i++) {
          m.agora = m.agora.add(const Duration(seconds: 5));
          await m.manager.token();
        }
        expect(m.backend.refreshes, 1);
      },
    );

    test(
      'a renovacao reativa a um 401 nao e limitada pelo intervalo',
      () async {
        final m = Montagem();
        await m.manager.token();

        final novo = await m.manager.renovarAposRejeicao('access-1');

        expect(novo, 'access-2');
        expect(m.backend.refreshes, 1);
      },
    );
  });

  group('refresh com 401 sem envelope e transitorio (M5)', () {
    for (final resposta in [
      http.Response('', 401),
      http.Response(
        '<html>portal</html>',
        401,
        headers: {'content-type': 'text/html'},
      ),
      jsonResposta({'statusCode': 401}, 401),
      erroResposta(401, 'TOKEN_GOOGLE_INVALIDO'),
    ]) {
      test('mantem tokens e nao cria sessao: ${resposta.body}', () async {
        final m = Montagem();
        await m.manager.token();
        m.agora = m.agora.add(const Duration(hours: 1));
        m.backend.respostaRefresh = resposta;
        m.backend.pedidos.clear();
        m.backend.eventos.clear();

        final falha = await capturarFalha(m.manager.token);

        expect(falha, isA<ReparaFailure>());
        expect(m.backend.refreshes, 1);
        expect(m.backend.anonimas, 0);
        expect(m.backend.eventos, isNot(contains('store:limpar')));
        expect(await m.store.lerRefreshToken(), 'refresh-1');
        expect(m.manager.identidade, 1);
        expect(m.manager.accessAtual, 'access-1');
      });
    }

    test(
      'depois do portal cativo a proxima tentativa reaproveita o refresh',
      () async {
        final m = Montagem();
        await m.manager.token();
        m.agora = m.agora.add(const Duration(hours: 1));
        m.backend.respostaRefresh = http.Response('', 401);
        await capturarFalha(m.manager.token);
        m.backend.respostaRefresh = null;

        expect(await m.manager.token(), 'access-2');
        expect(m.backend.refreshesEnviados, ['refresh-1', 'refresh-1']);
      },
    );
  });

  group('exclusivo: single-flight dentro da trava e timeouts (M6)', () {
    test(
      'duas chamadas concorrentes dentro da acao enviam um unico refresh',
      () async {
        final m = Montagem();
        await m.manager.token();
        m.agora = m.agora.add(const Duration(hours: 1));
        m.backend.atrasoRefresh = const Duration(milliseconds: 20);

        final resultados = await m.manager.exclusivo(
          () => Future.wait([for (var i = 0; i < 4; i++) m.manager.token()]),
        );

        expect(resultados.toSet(), {'access-2'});
        expect(m.backend.refreshes, 1);
        expect(m.backend.refreshesEnviados, ['refresh-1']);
      },
    );

    test('dentro da acao: token() e renovarAposRejeicao concorrentes '
        'compartilham o voo', () async {
      final m = Montagem();
      await m.manager.token();
      m.agora = m.agora.add(const Duration(hours: 1));
      m.backend.atrasoRefresh = const Duration(milliseconds: 20);

      await m.manager.exclusivo(
        () => Future.wait([
          m.manager.renovarAposRejeicao('access-1'),
          m.manager.renovarAposRejeicao('access-1'),
        ]),
      );

      expect(m.backend.refreshes, 1);
    });

    test('espera pela trava estourada falha sem executar a acao', () async {
      final m = Montagem(timeoutTrava: const Duration(milliseconds: 100));
      final solta = Completer<void>();
      final dono = m.manager.exclusivo(() => solta.future);
      var executou = false;

      final falha = await capturarFalha(
        () => m.manager.exclusivo(() async => executou = true),
      );

      expect(falha, kFalhaTempoEsgotado);
      expect(executou, isFalse);
      solta.complete();
      await dono;
    });

    test(
      'depois do timeout de espera a ordem da fila continua valendo',
      () async {
        final m = Montagem(timeoutTrava: const Duration(milliseconds: 100));
        final solta = Completer<void>();
        final eventos = <String>[];
        final dono = m.manager.exclusivo(() async {
          await solta.future;
          eventos.add('dono:fim');
        });
        await capturarFalha(() => m.manager.exclusivo(() async => 1));
        final terceiro = m.manager.exclusivo(() async {
          eventos.add('terceiro');
        });
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(eventos, isEmpty); // o terceiro nao passou na frente do dono
        solta.complete();
        await Future.wait([dono, terceiro]);

        expect(eventos, ['dono:fim', 'terceiro']);
        expect(await m.manager.exclusivo(() async => 7), 7);
      },
    );

    test('voo que passa do limite falha com tempoEsgotado', () async {
      final m = Montagem(timeoutVoo: const Duration(milliseconds: 40));
      await m.manager.token();
      m.agora = m.agora.add(const Duration(hours: 1));
      m.backend.atrasoRefresh = const Duration(milliseconds: 200);

      final falha = await capturarFalha(m.manager.token);

      expect(falha, kFalhaTempoEsgotado);
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });

    test('depois de um voo estourado a trava e o voo sao liberados', () async {
      final m = Montagem(timeoutVoo: const Duration(milliseconds: 40));
      await m.manager.token();
      m.agora = m.agora.add(const Duration(hours: 1));
      m.backend.atrasoRefresh = const Duration(milliseconds: 150);
      await capturarFalha(m.manager.token);
      await Future<void>.delayed(const Duration(milliseconds: 250));

      expect(await m.manager.exclusivo(() async => 1), 1);
    });

    test(
      'store que trava na leitura estoura e e reportado sem segredo',
      () async {
        final m = Montagem(timeoutStore: const Duration(milliseconds: 30));
        await m.manager.token();
        m.agora = m.agora.add(const Duration(hours: 1));
        m.store.travarLeituraDoRefresh = true;

        final falha = await capturarFalha(m.manager.token);

        expect(falha, kFalhaLeituraDaSessao);
        expect(m.backend.anonimas, 1); // so a sessao inicial
        expect(await m.store.interno.lerRefreshToken(), 'refresh-1');
        expect(m.reportes, contains('Falha ao ler a sessão guardada.'));
      },
    );
  });

  group('leitura do refresh que falha nao cria nem sobrescreve (M2)', () {
    test(
      'sem POST de sessao e com o store intocado; depois recupera',
      () async {
        final m = Montagem();
        await m.store.gravarRefreshToken('refresh-vinculado');
        await m.store.gravarVinculada(vinculada: true);
        m.store.installationIdsGravados.clear();
        m.store.eventos.clear();
        m.store.falharLeituraDoRefresh = true;

        final falha = await capturarFalha(m.manager.token);

        expect(falha, kFalhaLeituraDaSessao);
        expect('${falha.message} $falha', isNot(contains('refresh-vinculado')));
        expect(m.backend.anonimas, 0);
        expect(m.backend.refreshes, 0);
        expect(m.store.eventos, isEmpty); // nada gravado nem limpo
        expect(m.store.installationIdsGravados, isEmpty);
        expect(await m.store.interno.lerRefreshToken(), 'refresh-vinculado');
        expect(await m.store.interno.lerVinculada(), isTrue);
        expect(m.manager.accessAtual, isNull);
        expect(m.reportes, contains('Falha ao ler a sessão guardada.'));

        // O store volta: a proxima chamada renova com o refresh guardado.
        m.store.falharLeituraDoRefresh = false;
        m.backend.refreshesValidos.add('refresh-vinculado');
        final access = await m.manager.token();

        expect(access, startsWith('access-'));
        expect(m.backend.anonimas, 0);
        expect(m.backend.refreshesEnviados, ['refresh-vinculado']);
      },
    );

    test('a falha tambem vale dentro de exclusivo', () async {
      final m = Montagem();
      m.store.falharLeituraDoRefresh = true;

      final falha = await capturarFalha(
        () => m.manager.exclusivo(() => m.manager.token()),
      );

      expect(falha, kFalhaLeituraDaSessao);
      expect(m.backend.pedidos, isEmpty);
    });
  });

  group('nada fora de ReparaFailure escapa (L3)', () {
    test(
      'Random.secure() que falha vira falha curada, sem requisicao',
      () async {
        final m = Montagem(
          gerarId: () => throw UnsupportedError('Random.secure() 10.0.0.1'),
        );

        final falha = await capturarFalha(m.manager.token);

        expect(falha, kFalhaInesperada);
        expect('$falha ${falha.message}', isNot(contains('10.0.0.1')));
        expect(m.backend.pedidos, isEmpty);
        expect(m.manager.accessAtual, isNull);
      },
    );

    test('plataforma que lanca vira falha curada', () async {
      final m = Montagem(plataforma: () => throw StateError('segredo'));

      final falha = await capturarFalha(m.manager.token);

      expect(falha, kFalhaInesperada);
      expect('$falha ${falha.message}', isNot(contains('segredo')));
    });

    test('Error de programacao e reportado com texto fixo', () async {
      final m = Montagem(plataforma: () => throw StateError('segredo'));
      await capturarFalha(m.manager.token);

      expect(m.reportes, ['Erro inesperado na camada de sessão.']);
    });

    test('falha curada tambem dentro da trava', () async {
      final m = Montagem(plataforma: () => throw ArgumentError('segredo'));

      final falha = await capturarFalha(
        () => m.manager.exclusivo(() => m.manager.token()),
      );

      expect(falha, kFalhaInesperada);
    });

    test(
      'callback de erro HTTP que lanca nao vaza (jsonDecode/analise)',
      () async {
        final m = Montagem();
        m.backend.respostaGet = (_) => erroResposta(500, null);

        final falha = await capturarFalha(
          () => m.api.requisitar(
            'GET',
            '/x',
            aoErroHttp: (_) => throw const FormatException('http://x?lat=1'),
          ),
        );

        expect(falha, kFalhaInesperada);
        expect('$falha ${falha.message}', isNot(contains('lat=1')));
      },
    );
  });

  group('installationId so e gravado com leitura confirmada (L4)', () {
    test('leitura que falha nao sobrescreve o id guardado', () async {
      final m = Montagem();
      await m.store.gravarInstallationId(
        '11111111-1111-4111-8111-111111111111',
      );
      m.store.installationIdsGravados.clear();
      m.store.falharLeituraDoInstallationId = true;

      await m.manager.token();

      expect(m.store.installationIdsGravados, isEmpty);
      expect(
        await m.store.interno.lerInstallationId(),
        '11111111-1111-4111-8111-111111111111',
      );
      expect(
        m.reportes,
        contains('Falha ao ler o identificador da instalação.'),
      );
      final corpo =
          jsonDecode(m.backend.pedidos.first.body) as Map<String, Object?>;
      expect(
        corpo['installationId'],
        isNot('11111111-1111-4111-8111-111111111111'),
      );
    });

    test('com leitura que falha, o id em memoria e reutilizado', () async {
      final m = Montagem();
      m.store.falharLeituraDoInstallationId = true;
      await m.manager.token();
      m.backend.refreshesValidos.clear();
      m.agora = m.agora.add(const Duration(hours: 1));
      await m.manager.token(); // refresh recusado: segunda sessao anonima

      final ids = [
        for (final p in m.backend.rota('POST', '/session/anonymous'))
          (jsonDecode(p.body) as Map<String, Object?>)['installationId'],
      ];
      expect(ids, hasLength(2));
      expect(ids[0], ids[1]);
      expect(m.store.installationIdsGravados, isEmpty);
    });

    test('leitura confirmada como vazia gera e grava o id', () async {
      final m = Montagem();
      await m.manager.token();

      expect(m.store.installationIdsGravados, hasLength(1));
    });
  });

  group('sem segunda rotacao quando o mesmo voo ja renovou (L5)', () {
    test('servidor que devolve o mesmo access: um unico refresh', () async {
      final m = Montagem();
      await m.manager.token();
      m.backend.accessFixo = 'access-1';

      final novo = await m.manager.renovarAposRejeicao('access-1');

      expect(novo, 'access-1');
      expect(m.backend.refreshes, 1);
    });

    test('voo que nao distinguia o token ainda forca uma renovacao', () async {
      final m = Montagem();
      await m.manager.token();

      m.agora = m.agora.add(const Duration(minutes: 14, seconds: 30));
      final solta = Completer<void>();
      final dono = m.manager.exclusivo(() => solta.future);
      // Voo proativo esperando a trava; a rejeicao entra nele.
      final proativo = m.manager.token();
      final rejeicao = m.manager.renovarAposRejeicao('access-1');
      // Quando o voo roda, o access volta a ser valido e o voo devolve o
      // mesmo access, sem ter renovado: a rejeicao precisa forcar a renovacao.
      m.agora = m.agora.subtract(const Duration(minutes: 14, seconds: 30));
      solta.complete();
      await dono;
      await proativo;

      expect(await rejeicao, 'access-2');
      expect(m.backend.refreshes, 1);
    });
  });
}
