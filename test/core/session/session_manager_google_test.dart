// Vínculo Google no SessionManager (T17, AC-30), só com fakes: nenhum plugin.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:repara/core/session/session_manager.dart';
import 'package:repara/features/account/domain/google_id_token_gateway.dart';
import 'package:repara/features/account/domain/vinculo_google.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';

import '../../helpers/fakes/fake_google_id_token_gateway.dart';
import 'session_test_support.dart';

/// Nome do construtor da falha ("conflito", "loginGoogleFalhou"...).
String _tipo(ReparaFailure falha) =>
    falha.toString().split('(').first.replaceFirst('ReparaFailure.', '');

Future<ReparaFailure> _falhaDe(Montagem m, FakeGoogleIdTokenGateway g) =>
    capturarFalha(() => m.manager.vincularGoogle(g));

void main() {
  group('SessionManager.vincularGoogle', () {
    test('200: nonce e vínculo com bearer, troca os DOIS tokens, grava o '
        'refresh, marca vinculada e sobe a identidade', () async {
      final m = Montagem();
      await m.manager.token();
      final identidadeAntes = m.manager.identidade;
      final g = FakeGoogleIdTokenGateway();

      final resultado = await m.manager.vincularGoogle(g);

      expect(resultado, isA<VinculoGoogleConcluido>());
      final ok = resultado as VinculoGoogleConcluido;
      expect(ok.nome, 'Maria Silva');
      expect(ok.email, 'maria@example.com');
      // Nonce: bearer, sem corpo, Content-Length 0.
      final nonce = m.backend.rota('POST', '/session/google/nonce').single;
      expect(nonce.headers['authorization'], 'Bearer access-1');
      expect(nonce.contentLength, 0);
      expect(nonce.body, isEmpty);
      // Vínculo: ID token do nonce e o refresh ATUAL.
      final vinculo = m.backend.vinculos.single;
      expect(vinculo.headers['authorization'], 'Bearer access-1');
      expect(m.backend.corpoDe(vinculo), {
        'idToken': 'idtoken-nonce-1',
        'refreshToken': 'refresh-1',
      });
      expect(g.noncesRecebidos, ['nonce-1']);
      // Tokens novos em memória e no store; os antigos morreram.
      expect(m.manager.accessAtual, 'access-2');
      expect(await m.store.lerRefreshToken(), 'refresh-2');
      expect(await m.store.lerVinculada(), isTrue);
      expect(m.backend.refreshesValidos, {'refresh-2'});
      expect(m.manager.identidade, greaterThan(identidadeAntes));
      // Sem criar sessão nova nem renovar.
      expect(m.backend.anonimas, 1);
      expect(m.backend.refreshes, 0);
      // Refresh gravado no store (nenhuma outra gravação no meio).
      expect(m.backend.eventos, contains('store:refresh-2'));
      // A próxima chamada já usa o access novo, sem rede de sessão.
      expect(await m.manager.token(), 'access-2');
      expect(m.backend.anonimas, 1);
    });

    test('sem sessão ainda: cria a anônima (uma vez) e vincula', () async {
      final m = Montagem();

      final resultado = await m.manager.vincularGoogle(
        FakeGoogleIdTokenGateway(),
      );

      expect(resultado, isA<VinculoGoogleConcluido>());
      expect(m.backend.anonimas, 1);
      expect(m.manager.accessAtual, 'access-2');
    });

    test('cada tentativa usa um nonce novo', () async {
      final m = Montagem();
      await m.manager.token();
      final g = FakeGoogleIdTokenGateway()
        ..resposta = (_) => const IdTokenObtido('idtoken-invalido');

      final primeira = await _falhaDe(m, g);
      g.resposta = (nonce) => IdTokenObtido('idtoken-$nonce');
      final segunda = await m.manager.vincularGoogle(g);

      expect(_tipo(primeira), 'loginGoogleFalhou');
      expect(segunda, isA<VinculoGoogleConcluido>());
      expect(g.noncesRecebidos, ['nonce-1', 'nonce-2']);
      expect(m.backend.nonces, 2);
    });

    test(
      '401 TOKEN_GOOGLE_INVALIDO: sessão intacta, sem refresh nem sessão nova',
      () async {
        final m = Montagem();
        await m.manager.token();
        final identidade = m.manager.identidade;
        final g = FakeGoogleIdTokenGateway()
          ..resposta = (_) => const IdTokenObtido('idtoken-invalido');

        final falha = await _falhaDe(m, g);

        expect(_tipo(falha), 'loginGoogleFalhou');
        expect(falha.message, contains('Tente novamente'));
        expect(m.backend.refreshes, 0);
        expect(m.backend.anonimas, 1);
        expect(m.manager.accessAtual, 'access-1');
        expect(await m.store.lerRefreshToken(), 'refresh-1');
        expect(await m.store.lerVinculada(), isFalse);
        expect(m.manager.identidade, identidade);
      },
    );

    group('erros do servidor no vínculo (sem repetir, sessão intacta)', () {
      final casos = <(String, http.Response, String)>[
        ('409 CONFLITO', erroResposta(409, 'CONFLITO'), 'conflito'),
        (
          '400 VALIDACAO_FALHOU',
          erroResposta(400, 'VALIDACAO_FALHOU'),
          'requisicaoInvalida',
        ),
        (
          '413 CORPO_MUITO_GRANDE',
          erroResposta(413, 'CORPO_MUITO_GRANDE'),
          'requisicaoInvalida',
        ),
        (
          '415 TIPO_MIDIA_NAO_SUPORTADO',
          erroResposta(415, 'TIPO_MIDIA_NAO_SUPORTADO'),
          'requisicaoInvalida',
        ),
        (
          '503 LOGIN_GOOGLE_INDISPONIVEL',
          erroResposta(503, 'LOGIN_GOOGLE_INDISPONIVEL'),
          'loginGoogleIndisponivel',
        ),
        (
          '503 SERVICO_INDISPONIVEL',
          erroResposta(503, 'SERVICO_INDISPONIVEL'),
          'servicoIndisponivel',
        ),
        ('500 ERRO_INTERNO', erroResposta(500, 'ERRO_INTERNO'), 'servidor'),
      ];
      for (final (nome, resposta, tipo) in casos) {
        test(nome, () async {
          final m = Montagem();
          await m.manager.token();
          final identidade = m.manager.identidade;
          m.backend.respostaGoogle = resposta;

          final falha = await _falhaDe(m, FakeGoogleIdTokenGateway());

          expect(_tipo(falha), tipo);
          expect(m.backend.vinculos, hasLength(1));
          expect(m.backend.refreshes, 0);
          expect(m.backend.anonimas, 1);
          expect(m.manager.accessAtual, 'access-1');
          expect(await m.store.lerRefreshToken(), 'refresh-1');
          expect(await m.store.lerVinculada(), isFalse);
          expect(m.manager.identidade, identidade);
        });
      }
    });

    test('429: honra o Retry-After e não repete', () async {
      final m = Montagem();
      await m.manager.token();
      m.backend.respostaGoogle = http.Response(
        '{"statusCode":429,"internalCode":"LIMITE_EXCEDIDO"}',
        429,
        headers: {'retry-after': '7', 'content-type': 'application/json'},
      );

      final falha = await _falhaDe(m, FakeGoogleIdTokenGateway());

      expect(_tipo(falha), 'limiteExcedido');
      expect(falha.retryAfter, const Duration(seconds: 7));
      expect(m.backend.vinculos, hasLength(1));
      expect(m.backend.refreshes, 0);
    });

    test('falha no nonce: o Google nem é aberto', () async {
      final m = Montagem();
      await m.manager.token();
      m.backend.respostaNonce = erroResposta(503, 'LOGIN_GOOGLE_INDISPONIVEL');
      final g = FakeGoogleIdTokenGateway();

      final falha = await _falhaDe(m, g);

      expect(_tipo(falha), 'loginGoogleIndisponivel');
      expect(g.noncesRecebidos, isEmpty);
      expect(m.backend.vinculos, isEmpty);
    });

    test('nonce ilegível: resposta inválida, sem abrir o Google', () async {
      final m = Montagem();
      await m.manager.token();
      m.backend.respostaNonce = jsonResposta({'nonce': 42});
      final g = FakeGoogleIdTokenGateway();

      final falha = await _falhaDe(m, g);

      expect(_tipo(falha), 'respostaInvalida');
      expect(g.noncesRecebidos, isEmpty);
    });

    group('401 NAO_AUTENTICADO', () {
      test('no vínculo: UMA renovação com o refresh guardado e UMA nova '
          'tentativa com o refresh novo (sem sessão anônima)', () async {
        final m = Montagem();
        await m.manager.token();
        var chamadas = 0;
        m.backend.interceptarGoogle = (_) =>
            ++chamadas == 1 ? erroResposta(401, 'NAO_AUTENTICADO') : null;

        final resultado = await m.manager.vincularGoogle(
          FakeGoogleIdTokenGateway(),
        );

        expect(resultado, isA<VinculoGoogleConcluido>());
        expect(m.backend.refreshesEnviados, ['refresh-1']);
        expect(m.backend.anonimas, 1);
        final segunda = m.backend.vinculos.last;
        expect(segunda.headers['authorization'], 'Bearer access-2');
        expect(m.backend.corpoDe(segunda)['refreshToken'], 'refresh-2');
        expect(m.manager.accessAtual, 'access-3');
        expect(await m.store.lerRefreshToken(), 'refresh-3');
      });

      test('no nonce: renova uma vez e repete', () async {
        final m = Montagem();
        await m.manager.token();
        var chamadas = 0;
        m.backend.interceptarNonce = (_) =>
            ++chamadas == 1 ? erroResposta(401, 'NAO_AUTENTICADO') : null;

        final resultado = await m.manager.vincularGoogle(
          FakeGoogleIdTokenGateway(),
        );

        expect(resultado, isA<VinculoGoogleConcluido>());
        expect(m.backend.refreshes, 1);
        expect(m.backend.anonimas, 1);
        expect(m.backend.nonces, 2);
      });

      test('sessão do aparelho morta (refresh recusado): marca a sessão local '
          'como morta, mensagem própria e NÃO cria sessão anônima', () async {
        final m = Montagem();
        await m.manager.token();
        final identidade = m.manager.identidade;
        m.backend.respostaGoogle = erroResposta(401, 'NAO_AUTENTICADO');
        m.backend
          ..falhaRefresh = 401
          ..codigoFalhaRefresh = 'NAO_AUTENTICADO';

        final falha = await _falhaDe(m, FakeGoogleIdTokenGateway());

        expect(_tipo(falha), 'sessaoInvalida');
        expect(falha.message, kFalhaVinculoTalvezConcluido.message);
        expect(falha.message, contains('Entre novamente'));
        expect(m.backend.anonimas, 1);
        expect(m.backend.refreshes, 1);
        // Sessão local morta: tokens e refresh guardado descartados.
        expect(m.manager.accessAtual, isNull);
        expect(await m.store.lerRefreshToken(), isNull);
        expect(m.manager.identidade, greaterThan(identidade));
        // Não é logout: nenhuma marca de saída pendente fica.
        expect(await m.store.lerSaidaPendente(), isFalse);
      });

      test('segundo 401 depois da renovação: para, sem laço', () async {
        final m = Montagem();
        await m.manager.token();
        m.backend.interceptarGoogle = (_) =>
            erroResposta(401, 'NAO_AUTENTICADO');

        final falha = await _falhaDe(m, FakeGoogleIdTokenGateway());

        expect(_tipo(falha), 'sessaoInvalida');
        expect(m.backend.refreshes, 1);
        expect(m.backend.vinculos, hasLength(2));
        expect(m.backend.anonimas, 1);
      });
    });

    group('tela do Google', () {
      test('cancelar: nenhum vínculo, nenhum erro, nenhuma mudança', () async {
        final m = Montagem();
        await m.manager.token();
        final identidade = m.manager.identidade;
        final g = FakeGoogleIdTokenGateway()
          ..resposta = (_) => const IdTokenCancelado();

        final resultado = await m.manager.vincularGoogle(g);

        expect(resultado, isA<VinculoGoogleCancelado>());
        expect(m.backend.vinculos, isEmpty);
        expect(m.manager.accessAtual, 'access-1');
        expect(await m.store.lerRefreshToken(), 'refresh-1');
        expect(m.manager.identidade, identidade);
      });

      test(
        'indisponível: loginGoogleIndisponivel, sem chamar o vínculo',
        () async {
          final m = Montagem();
          await m.manager.token();
          final g = FakeGoogleIdTokenGateway()
            ..resposta = (_) => const IdTokenIndisponivel();

          final falha = await _falhaDe(m, g);

          expect(_tipo(falha), 'loginGoogleIndisponivel');
          expect(m.backend.vinculos, isEmpty);
        },
      );

      test('falhou ou ID token vazio: loginGoogleFalhou', () async {
        final m = Montagem();
        await m.manager.token();
        final g = FakeGoogleIdTokenGateway()
          ..resposta = (_) => const IdTokenFalhou();
        expect(_tipo(await _falhaDe(m, g)), 'loginGoogleFalhou');

        g.resposta = (_) => const IdTokenObtido('');
        expect(_tipo(await _falhaDe(m, g)), 'loginGoogleFalhou');
        expect(m.backend.vinculos, isEmpty);
      });

      test('o adaptador lança: falha sanitizada, sem vazar a causa', () async {
        final m = Montagem();
        await m.manager.token();
        final g = FakeGoogleIdTokenGateway()
          ..excecao = Exception('idtoken-SEGREDO nonce-1');

        final falha = await _falhaDe(m, g);

        expect(_tipo(falha), 'loginGoogleFalhou');
        expect(falha.toString(), isNot(contains('SEGREDO')));
        expect(m.reportes.join(), isNot(contains('SEGREDO')));
      });

      test('não segura a trava: um refresh roda enquanto o Google está '
          'aberto e o vínculo usa o refresh ATUAL', () async {
        final m = Montagem();
        await m.manager.token();
        final g = FakeGoogleIdTokenGateway()..trava = Completer<void>();
        final vinculo = m.manager.vincularGoogle(g);
        await pumpEventQueue();
        expect(g.noncesRecebidos, ['nonce-1']);

        // O access expira e outro chamador renova (refresh-1 -> refresh-2).
        m.agora = m.agora.add(const Duration(minutes: 14, seconds: 30));
        expect(await m.manager.token(), 'access-2');
        expect(m.backend.refreshes, 1);

        g.trava!.complete();
        final resultado = await vinculo;

        expect(resultado, isA<VinculoGoogleConcluido>());
        final enviado = m.backend.vinculos.single;
        expect(enviado.headers['authorization'], 'Bearer access-2');
        expect(m.backend.corpoDe(enviado)['refreshToken'], 'refresh-2');
        expect(m.manager.accessAtual, 'access-3');
        expect(await m.store.lerRefreshToken(), 'refresh-3');
      });

      test('logout enquanto o Google está aberto: aborta sem enviar o ID '
          'token', () async {
        final m = Montagem();
        await m.manager.token();
        final g = FakeGoogleIdTokenGateway()..trava = Completer<void>();
        final vinculo = capturarFalha(() => m.manager.vincularGoogle(g));
        await pumpEventQueue();

        await m.manager.sair();
        g.trava!.complete();
        final falha = await vinculo;

        expect(_tipo(falha), 'sessaoInvalida');
        expect(m.backend.vinculos, isEmpty);
        expect(await m.store.lerVinculada(), isFalse);
        // A identidade é conferida ANTES de pedir o token: nenhuma sessão
        // anônima nova nasce por causa do logout durante a tela do Google.
        expect(m.backend.anonimas, 1);
        expect(m.manager.accessAtual, isNull);
      });

      test('ID token acima de 4096 caracteres: falha do app, sem enviar o '
          'vínculo', () async {
        final m = Montagem();
        await m.manager.token();
        final g = FakeGoogleIdTokenGateway()
          ..resposta = (_) => IdTokenObtido('a' * (kIdTokenMaxCaracteres + 1));

        final falha = await _falhaDe(m, g);

        expect(_tipo(falha), 'loginGoogleFalhou');
        expect(m.backend.vinculos, isEmpty);
      });

      test('ID token de exatamente 4096 caracteres é enviado', () async {
        final m = Montagem();
        await m.manager.token();
        final g = FakeGoogleIdTokenGateway()
          ..resposta = (_) => IdTokenObtido('a' * kIdTokenMaxCaracteres);

        final falha = await _falhaDe(m, g);

        // Chega ao servidor (que o recusa por não ser o ID token do nonce).
        expect(_tipo(falha), 'loginGoogleFalhou');
        expect(m.backend.vinculos, hasLength(1));
      });

      test('refresh acima de 128 caracteres: falha do app, sem enviar o '
          'vínculo', () async {
        final longo = 'r' * (kRefreshMaxNoVinculo + 1);
        final m = Montagem();
        m.backend.respostaAnonima = jsonResposta({
          'accessToken': 'access-1',
          'accessTokenExpiraEm': m.agora
              .add(const Duration(minutes: 15))
              .toIso8601String(),
          'refreshToken': longo,
        }, 201);
        await m.manager.token();
        m.backend.accessValido = 'access-1';

        final falha = await _falhaDe(m, FakeGoogleIdTokenGateway());

        expect(_tipo(falha), 'sessaoInvalida');
        expect(m.backend.nonces, 1);
        expect(m.backend.vinculos, isEmpty);
      });

      test('o Google nunca responde: depois do timeout vira loginGoogleFalhou '
          'e o voo termina (nova tentativa permitida)', () async {
        final m = Montagem(timeoutIdToken: const Duration(milliseconds: 50));
        await m.manager.token();
        final g = FakeGoogleIdTokenGateway()..trava = Completer<void>();

        final falha = await _falhaDe(m, g);

        expect(_tipo(falha), 'loginGoogleFalhou');
        expect(m.backend.vinculos, isEmpty);
        // Estado em andamento limpo: outra tentativa roda de verdade.
        final g2 = FakeGoogleIdTokenGateway();
        final resultado = await m.manager.vincularGoogle(g2);
        expect(resultado, isA<VinculoGoogleConcluido>());
        expect(g2.noncesRecebidos, hasLength(1));
      });
    });

    group('200 perdido ou inutilizável', () {
      test(
        'timeout depois do envio: sessão intacta; a nova tentativa acha o '
        'refresh recusado, descarta a sessão e a seguinte funciona',
        () async {
          final m = Montagem();
          await m.manager.token();
          m.backend.perderRespostaGoogle = true;

          final primeira = await _falhaDe(m, FakeGoogleIdTokenGateway());
          expect(_tipo(primeira), 'tempoEsgotado');
          expect(m.manager.accessAtual, 'access-1');

          // O servidor já vinculou: access-1 e refresh-1 morreram lá.
          m.backend.perderRespostaGoogle = false;
          final segunda = await _falhaDe(m, FakeGoogleIdTokenGateway());
          expect(segunda.message, kFalhaVinculoTalvezConcluido.message);
          expect(m.backend.refreshes, 1);
          expect(m.manager.accessAtual, isNull);
          expect(await m.store.lerRefreshToken(), isNull);

          // Recuperação: sessão anônima nova e vínculo concluído, sem laço.
          final terceira = await m.manager.vincularGoogle(
            FakeGoogleIdTokenGateway(),
          );
          expect(terceira, isA<VinculoGoogleConcluido>());
          expect(m.backend.anonimas, 2);
          expect(m.backend.refreshes, 1);
          expect(await m.store.lerVinculada(), isTrue);
        },
      );

      test('corpo 200 malformado: sessão local descartada, mensagem própria '
          'e a próxima tentativa funciona', () async {
        final m = Montagem();
        await m.manager.token();
        m.backend.respostaGoogle = jsonResposta({'accessToken': 'so-isto'});

        final falha = await _falhaDe(m, FakeGoogleIdTokenGateway());

        expect(falha.message, kFalhaVinculoTalvezConcluido.message);
        expect(m.manager.accessAtual, isNull);
        expect(await m.store.lerRefreshToken(), isNull);

        m.backend.respostaGoogle = null;
        final resultado = await m.manager.vincularGoogle(
          FakeGoogleIdTokenGateway(),
        );
        expect(resultado, isA<VinculoGoogleConcluido>());
        expect(m.backend.anonimas, 2);
      });

      test('validade do access recusada no 200: grava o refresh primeiro e '
          'usa uma vida curta, sem lançar', () async {
        final m = Montagem();
        await m.manager.token();
        // O servidor devolve um `expira` anterior ao próprio horário (Date).
        m.backend.duracaoAccess = const Duration(seconds: -5);

        final resultado = await m.manager.vincularGoogle(
          FakeGoogleIdTokenGateway(),
        );

        expect(resultado, isA<VinculoGoogleConcluido>());
        expect(await m.store.lerRefreshToken(), 'refresh-2');
        expect(await m.store.lerVinculada(), isTrue);
        expect(m.manager.accessAtual, 'access-2');
        // O access dura pouco: depois da vida curta o refresh NOVO é usado.
        m.backend.duracaoAccess = const Duration(minutes: 15);
        m.agora = m.agora.add(kVidaAccessVinculoInvalido);
        expect(await m.manager.token(), 'access-3');
        expect(m.backend.refreshesEnviados, ['refresh-2']);
      });

      test('refresh recusado de novo não gera laço de sessões', () async {
        final m = Montagem();
        await m.manager.token();
        m.backend
          ..respostaGoogle = erroResposta(401, 'NAO_AUTENTICADO')
          ..falhaRefresh = 401
          ..codigoFalhaRefresh = 'NAO_AUTENTICADO';

        await _falhaDe(m, FakeGoogleIdTokenGateway());
        await _falhaDe(m, FakeGoogleIdTokenGateway());

        // Cada tentativa: no máximo uma renovação e uma sessão nova.
        expect(m.backend.refreshes, lessThanOrEqualTo(2));
        expect(m.backend.anonimas, lessThanOrEqualTo(2));
      });
    });

    group('flag "vinculada"', () {
      test(
        'gravação da flag falha: vinculada() continua true na sessão',
        () async {
          final m = Montagem();
          await m.manager.token();
          m.store.falharGravacaoDaVinculada = true;

          final resultado = await m.manager.vincularGoogle(
            FakeGoogleIdTokenGateway(),
          );

          expect(resultado, isA<VinculoGoogleConcluido>());
          expect(await m.store.lerVinculada(), isFalse);
          expect(await m.manager.vinculada(), isTrue);
        },
      );

      test('logout limpa o override em memória', () async {
        final m = Montagem();
        await m.manager.token();
        m.store.falharGravacaoDaVinculada = true;
        await m.manager.vincularGoogle(FakeGoogleIdTokenGateway());

        await m.manager.sair();

        expect(await m.manager.vinculada(), isFalse);
      });
    });

    test(
      'chamadas concorrentes: um único voo (um nonce, um vínculo)',
      () async {
        final m = Montagem();
        await m.manager.token();
        final g = FakeGoogleIdTokenGateway()..trava = Completer<void>();

        final a = m.manager.vincularGoogle(g);
        final b = m.manager.vincularGoogle(g);
        await pumpEventQueue();
        g.trava!.complete();
        final resultados = await Future.wait([a, b]);

        expect(resultados, everyElement(isA<VinculoGoogleConcluido>()));
        expect(g.noncesRecebidos, hasLength(1));
        expect(m.backend.nonces, 1);
        expect(m.backend.vinculos, hasLength(1));
        // Terminado o voo, uma nova tentativa é permitida (nonce novo).
        final c = await m.manager.vincularGoogle(FakeGoogleIdTokenGateway());
        expect(c, isA<VinculoGoogleConcluido>());
        expect(m.backend.nonces, 2);
      },
    );

    test('depois do vínculo, uma requisição em voo com o access antigo que '
        'recebe 401 é repetida com o access novo (sem refresh nem sessão '
        'anônima)', () async {
      final m = Montagem();
      await m.manager.token();
      bool antigo(http.Request p) =>
          p.headers['authorization'] == 'Bearer access-1';
      m.backend.respostaGet = (p) =>
          antigo(p) ? erroResposta(401, 'NAO_AUTENTICADO') : null;
      m.backend.atrasoGet = (p) =>
          antigo(p) ? const Duration(milliseconds: 150) : Duration.zero;

      final emVoo = m.cliente.get('/x');
      await pumpEventQueue();
      final resultado = await m.manager.vincularGoogle(
        FakeGoogleIdTokenGateway(),
      );
      final resposta = await emVoo;

      expect(resultado, isA<VinculoGoogleConcluido>());
      expect(resposta.status, 200);
      expect(m.backend.gets.last.headers['authorization'], 'Bearer access-2');
      expect(m.backend.refreshes, 0);
      expect(m.backend.anonimas, 1);
    });

    test('depois do vínculo, um 401 do access NOVO renova com o refresh novo, '
        'nunca com sessão anônima', () async {
      final m = Montagem();
      await m.manager.token();
      await m.manager.vincularGoogle(FakeGoogleIdTokenGateway());
      var primeira = true;
      m.backend.respostaGet = (_) {
        if (!primeira) return null;
        primeira = false;
        return erroResposta(401, 'NAO_AUTENTICADO');
      };

      final resposta = await m.cliente.get('/x');

      expect(resposta.status, 200);
      expect(m.backend.refreshesEnviados, ['refresh-2']);
      expect(m.backend.anonimas, 1);
    });

    test('store sem gravar o refresh: o novo fica em memória e a renovação '
        'seguinte NÃO usa o antigo', () async {
      final m = Montagem();
      await m.manager.token();
      m.store.falharGravacaoDoRefresh = true;

      final resultado = await m.manager.vincularGoogle(
        FakeGoogleIdTokenGateway(),
      );
      m.agora = m.agora.add(const Duration(minutes: 14, seconds: 30));
      await m.manager.token();

      expect(resultado, isA<VinculoGoogleConcluido>());
      expect(m.backend.refreshesEnviados, ['refresh-2']);
      expect(m.reportes.join(), isNot(contains('refresh-2')));
    });

    test('nada sensível em toString, falhas ou reportes', () async {
      final m = Montagem();
      await m.manager.token();
      final g = FakeGoogleIdTokenGateway();
      final resultado = await m.manager.vincularGoogle(g);

      final textos = [
        resultado.toString(),
        m.manager.toString(),
        const IdTokenObtido('idtoken-nonce-1').toString(),
        const IdTokenCancelado().toString(),
        const IdTokenIndisponivel().toString(),
        const IdTokenFalhou().toString(),
        const VinculoGoogleCancelado().toString(),
        m.reportes.join(),
      ].join(' ');
      for (final segredo in [
        'idtoken',
        'nonce-1',
        'refresh-',
        'access-',
        'Maria',
        'maria@',
      ]) {
        expect(textos, isNot(contains(segredo)));
      }
    });
  });
}
