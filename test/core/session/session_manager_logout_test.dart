import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repara/core/session/session_manager.dart';

import 'session_test_support.dart';

void main() {
  group('SessionManager.sair (T16)', () {
    test('POST /session/logout com bearer, limpa o store e sobe a identidade '
        'e mantém o installationId', () async {
      final m = Montagem();
      await m.manager.token();
      final identidadeAntes = m.manager.identidade;
      final installationId = await m.store.lerInstallationId();
      expect(installationId, isNotEmpty);

      final resultado = await m.manager.sair();

      expect(resultado, ResultadoSaida.concluida);
      expect(m.backend.logouts, 1);
      final pedido = m.backend.rota('POST', '/session/logout').single;
      expect(pedido.headers['authorization'], 'Bearer access-1');
      expect(await m.store.lerRefreshToken(), isNull);
      expect(await m.store.lerInstallationId(), installationId);
      expect(m.manager.accessAtual, isNull);
      expect(m.manager.identidade, greaterThan(identidadeAntes));
    });

    test('a próxima chamada cria sessão anônima nova com o mesmo '
        'installationId, sem usar o refresh antigo', () async {
      final m = Montagem();
      await m.manager.token();
      final installationId = await m.store.lerInstallationId();
      await m.manager.sair();

      final novo = await m.manager.token();

      expect(novo, 'access-2');
      expect(m.backend.anonimas, 2);
      expect(m.backend.refreshes, 0);
      expect(await m.store.lerInstallationId(), installationId);
    });

    test('sem sessão alguma: não chama o servidor nem cria sessão', () async {
      final m = Montagem();

      final resultado = await m.manager.sair();

      expect(resultado, ResultadoSaida.concluida);
      expect(m.backend.pedidos, isEmpty);
    });

    test(
      'só com refresh guardado (app reaberto): renova e então sai',
      () async {
        final m = Montagem();
        await m.manager.token();
        final reaberto = SessionManager(
          api: m.api,
          store: m.store,
          relogio: () => m.agora,
          monotonico: () => m.agora.difference(DateTime.utc(2026, 11, 22, 12)),
          reportar: m.reportes.add,
        );

        final resultado = await reaberto.sair();

        expect(resultado, ResultadoSaida.concluida);
        expect(m.backend.refreshes, 1);
        expect(m.backend.logouts, 1);
        expect(m.backend.eventos.last, startsWith('store:limpar'));
        expect(await m.store.lerRefreshToken(), isNull);
      },
    );

    for (final (nome, resposta) in [
      ('500', erroResposta(500, 'ERRO_INTERNO')),
      ('429', erroResposta(429, 'LIMITE_EXCEDIDO')),
      ('503', erroResposta(503, 'SERVICO_INDISPONIVEL')),
    ]) {
      test('falha do servidor ($nome): limpa tudo mesmo assim', () async {
        final m = Montagem();
        await m.manager.token();
        m.backend.respostaLogout = resposta;
        final identidadeAntes = m.manager.identidade;

        final resultado = await m.manager.sair();

        expect(resultado, ResultadoSaida.servidorNaoConfirmou);
        expect(m.manager.accessAtual, isNull);
        expect(await m.store.lerRefreshToken(), isNull);
        expect(m.manager.identidade, greaterThan(identidadeAntes));
      });
    }

    test('erro de rede: limpa tudo e não vaza a causa', () async {
      final m = Montagem();
      await m.manager.token();
      m.backend.excecaoLogout = const SocketException('http://x/segredo');

      final resultado = await m.manager.sair();

      expect(resultado, ResultadoSaida.servidorNaoConfirmou);
      expect(m.manager.accessAtual, isNull);
      expect(await m.store.lerRefreshToken(), isNull);
      expect(m.reportes.join(), isNot(contains('segredo')));
    });

    test(
      '401 do servidor: a sessão já não valia, conta como concluída',
      () async {
        final m = Montagem();
        await m.manager.token();
        m.backend.respostaLogout = erroResposta(401, 'NAO_AUTENTICADO');

        expect(await m.manager.sair(), ResultadoSaida.concluida);
        expect(await m.store.lerRefreshToken(), isNull);
      },
    );

    test('falha no store: tokens em memória limpos, resultado incompleto e '
        'sem vazar o refresh', () async {
      final m = Montagem();
      await m.manager.token();
      m.store.falharLimpeza = true;
      final identidadeAntes = m.manager.identidade;

      final resultado = await m.manager.sair();

      expect(resultado, ResultadoSaida.limpezaIncompleta);
      expect(m.manager.accessAtual, isNull);
      expect(m.manager.identidade, greaterThan(identidadeAntes));
      expect(m.reportes, isNotEmpty);
      expect(m.reportes.join(), isNot(contains('refresh-1')));
    });

    test(
      'limpeza incompleta: o refresh que ficou nunca é reaproveitado',
      () async {
        final m = Montagem();
        await m.manager.token();
        m.store.falharLimpeza = true;
        await m.manager.sair();

        final falha = await capturarFalha(m.manager.token);

        expect(falha, kFalhaLeituraDaSessao);
        expect(m.backend.refreshes, 0);
        expect(m.backend.anonimas, 1);

        m.store.falharLimpeza = false;
        expect(await m.manager.token(), 'access-2');
        expect(m.backend.refreshes, 0);
        expect(await m.store.lerRefreshToken(), 'refresh-2');
      },
    );

    test('repetir sair após limpeza incompleta repete só a exclusão', () async {
      final m = Montagem();
      await m.manager.token();
      m.store.falharLimpeza = true;
      await m.manager.sair();
      m.store.falharLimpeza = false;

      final resultado = await m.manager.sair();

      expect(resultado, ResultadoSaida.concluida);
      expect(m.backend.logouts, 1);
      expect(await m.store.lerRefreshToken(), isNull);
    });

    test('servidor e store falham: prevalece a limpeza incompleta', () async {
      final m = Montagem();
      await m.manager.token();
      m.backend.respostaLogout = erroResposta(500, null);
      m.store.falharLimpeza = true;

      expect(await m.manager.sair(), ResultadoSaida.limpezaIncompleta);
    });

    test(
      '401 sem o envelope NAO_AUTENTICADO não conta como concluída (L2)',
      () async {
        final m = Montagem();
        await m.manager.token();
        m.backend.respostaLogout = erroResposta(401, null);

        expect(await m.manager.sair(), ResultadoSaida.servidorNaoConfirmou);
        expect(await m.store.lerRefreshToken(), isNull);
      },
    );

    test('repetir sair lembra que o servidor não confirmou (L1)', () async {
      final m = Montagem();
      await m.manager.token();
      m.backend.respostaLogout = erroResposta(500, null);
      m.store.falharLimpeza = true;
      expect(await m.manager.sair(), ResultadoSaida.limpezaIncompleta);
      m.store.falharLimpeza = false;

      expect(await m.manager.sair(), ResultadoSaida.servidorNaoConfirmou);
      expect(m.backend.logouts, 1);
      expect(await m.store.lerSaidaPendente(), isFalse);
    });

    test('app reaberto com refresh recusado (401 NAO_AUTENTICADO): nada a '
        'revogar, não cria sessão anônima (M1)', () async {
      final m = Montagem();
      await m.manager.token();
      final reaberto = SessionManager(
        api: m.api,
        store: m.store,
        relogio: () => m.agora,
        monotonico: () => m.agora.difference(DateTime.utc(2026, 11, 22, 12)),
        reportar: m.reportes.add,
      );
      m.backend.refreshesValidos.clear();
      final identidadeAntes = reaberto.identidade;

      final resultado = await reaberto.sair();

      expect(resultado, ResultadoSaida.concluida);
      expect(m.backend.anonimas, 1);
      expect(m.backend.refreshes, 1);
      expect(m.backend.logouts, 0);
      expect(await m.store.lerRefreshToken(), isNull);
      expect(reaberto.accessAtual, isNull);
      expect(reaberto.identidade, greaterThan(identidadeAntes));
    });

    test('a marca de saída pendente é gravada antes de revogar e apagada ao '
        'fim', () async {
      final m = Montagem();
      await m.manager.token();
      m.backend.respostaLogout = erroResposta(500, null);
      m.store.falharLimpeza = true;

      await m.manager.sair();
      expect(await m.store.lerSaidaPendente(), isTrue);

      m.store.falharLimpeza = false;
      await m.manager.sair();
      expect(await m.store.lerSaidaPendente(), isFalse);
    });

    test('reinício com a exclusão ainda falhando nunca ressuscita a sessão '
        '(M2)', () async {
      final m = Montagem();
      await m.manager.token();
      m.store.falharLimpeza = true;
      await m.manager.sair();
      final reaberto = SessionManager(
        api: m.api,
        store: m.store,
        relogio: () => m.agora,
        monotonico: () => m.agora.difference(DateTime.utc(2026, 11, 22, 12)),
        reportar: m.reportes.add,
      );

      final falha = await capturarFalha(reaberto.token);

      expect(falha, kFalhaLeituraDaSessao);
      expect(m.backend.refreshes, 0);
      expect(m.backend.anonimas, 1);

      m.store.falharLimpeza = false;
      expect(await reaberto.token(), 'access-2');
      expect(m.backend.refreshes, 0);
      expect(m.backend.anonimas, 2);
      expect(await m.store.lerSaidaPendente(), isFalse);
    });

    test('reinício: sair com a marca pendente só repete a exclusão e não '
        'afirma que o servidor confirmou (M2)', () async {
      final m = Montagem();
      await m.manager.token();
      m.store.falharLimpeza = true;
      await m.manager.sair();
      m.store.falharLimpeza = false;
      final reaberto = SessionManager(
        api: m.api,
        store: m.store,
        relogio: () => m.agora,
        monotonico: () => m.agora.difference(DateTime.utc(2026, 11, 22, 12)),
        reportar: m.reportes.add,
      );

      final resultado = await reaberto.sair();

      expect(resultado, ResultadoSaida.servidorNaoConfirmou);
      expect(m.backend.refreshes, 0);
      expect(m.backend.logouts, 1);
      expect(await m.store.lerRefreshToken(), isNull);
    });

    test('marca ilegível: a sessão não é obtida (falha repetível)', () async {
      final m = Montagem();
      await m.manager.token();
      m.store.falharLeituraDaSaidaPendente = true;
      final reaberto = SessionManager(
        api: m.api,
        store: m.store,
        relogio: () => m.agora,
        monotonico: () => m.agora.difference(DateTime.utc(2026, 11, 22, 12)),
        reportar: m.reportes.add,
      );

      expect(await capturarFalha(reaberto.token), kFalhaLeituraDaSessao);
      expect(m.backend.refreshes, 0);
    });

    test('roda sob exclusivo: espera quem detém a trava', () async {
      final m = Montagem();
      await m.manager.token();
      final liberar = Completer<void>();
      final ocupado = m.manager.exclusivo(() async {
        m.backend.eventos.add('trava:inicio');
        await liberar.future;
        m.backend.eventos.add('trava:fim');
      });
      await Future<void>.delayed(Duration.zero);

      final saida = m.manager.sair();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(m.backend.logouts, 0);
      liberar.complete();
      await ocupado;
      await saida;

      final eventos = m.backend.eventos;
      expect(
        eventos.indexOf('trava:fim'),
        lessThan(eventos.indexWhere((e) => e.startsWith('logout:'))),
      );
    });

    test('toString continua sem dado sensível', () async {
      final m = Montagem();
      await m.manager.token();
      await m.manager.sair();

      expect('${m.manager}', isNot(contains('refresh')));
      expect('${m.manager}', isNot(contains('access-')));
    });
  });

  group('SessionManager.vinculada', () {
    test('devolve o flag do store', () async {
      final m = Montagem();
      expect(await m.manager.vinculada(), isFalse);
      await m.store.gravarVinculada(vinculada: true);
      expect(await m.manager.vinculada(), isTrue);
    });

    test('store ilegível: null, sem lançar', () async {
      final m = Montagem();
      m.store.falharLeituraDaVinculada = true;

      expect(await m.manager.vinculada(), isNull);
      expect(m.reportes, isNotEmpty);
    });
  });
}
