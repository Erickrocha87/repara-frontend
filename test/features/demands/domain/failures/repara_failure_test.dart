import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';

void main() {
  group('ReparaFailure', () {
    group('dadosIndisponiveis', () {
      const f = ReparaFailure.dadosIndisponiveis(
        message: 'Dados indisponíveis',
      );

      test('mensagem não vazia', () => expect(f.message, isNotEmpty));
      test(
        'mensagem preservada',
        () => expect(f.message, 'Dados indisponíveis'),
      );
      test('toString menciona o variant', () {
        expect(f.toString(), contains('dadosIndisponiveis'));
      });
    });

    group('envioFalhou', () {
      const f = ReparaFailure.envioFalhou(message: 'Envio falhou');
      test('mensagem não vazia', () => expect(f.message, isNotEmpty));
      test('toString menciona o variant', () {
        expect(f.toString(), contains('envioFalhou'));
      });
    });

    group('localizacaoIndisponivel', () {
      const f = ReparaFailure.localizacaoIndisponivel(
        message: 'Localização indisponível',
      );
      test('mensagem não vazia', () => expect(f.message, isNotEmpty));
      test('toString menciona o variant', () {
        expect(f.toString(), contains('localizacaoIndisponivel'));
      });
    });

    group('capturaFalhou', () {
      const f = ReparaFailure.capturaFalhou(message: 'Captura falhou');
      test('mensagem não vazia', () => expect(f.message, isNotEmpty));
      test('toString menciona o variant', () {
        expect(f.toString(), contains('capturaFalhou'));
      });
    });

    group('desconhecida', () {
      const f = ReparaFailure.desconhecida(message: 'Erro desconhecido');
      test('mensagem não vazia', () => expect(f.message, isNotEmpty));
      test('toString menciona o variant', () {
        expect(f.toString(), contains('desconhecida'));
      });
    });

    test('variants da API: toString nomeia o tipo e a espera', () {
      const falhas = <String, ReparaFailure>{
        'requisicaoInvalida': ReparaFailure.requisicaoInvalida(message: 'm'),
        'fotoInvalida': ReparaFailure.fotoInvalida(message: 'm'),
        'sessaoInvalida': ReparaFailure.sessaoInvalida(message: 'm'),
        'acessoNegado': ReparaFailure.acessoNegado(message: 'm'),
        'naoEncontrado': ReparaFailure.naoEncontrado(message: 'm'),
        'conflito': ReparaFailure.conflito(message: 'm'),
        'localizacaoDeslocada': ReparaFailure.localizacaoDeslocada(
          message: 'm',
        ),
        'limiteExcedido': ReparaFailure.limiteExcedido(
          message: 'm',
          retryAfter: Duration(seconds: 3),
        ),
        'servicoIndisponivel': ReparaFailure.servicoIndisponivel(message: 'm'),
        'loginGoogleFalhou': ReparaFailure.loginGoogleFalhou(message: 'm'),
        'loginGoogleIndisponivel': ReparaFailure.loginGoogleIndisponivel(
          message: 'm',
        ),
        'servidor': ReparaFailure.servidor(message: 'm'),
        'semConexao': ReparaFailure.semConexao(message: 'm'),
        'tempoEsgotado': ReparaFailure.tempoEsgotado(message: 'm'),
        'respostaInvalida': ReparaFailure.respostaInvalida(message: 'm'),
      };
      falhas.forEach((nome, falha) {
        expect(falha.toString(), startsWith('ReparaFailure.$nome('));
      });
      expect(falhas['limiteExcedido'].toString(), contains('3s'));
    });

    test('getters de classificação e retryAfter', () {
      const limite = ReparaFailure.limiteExcedido(
        message: 'm',
        retryAfter: Duration(seconds: 7),
      );
      expect(limite.ehLimiteExcedido, isTrue);
      expect(limite.retryAfter, const Duration(seconds: 7));
      expect(
        const ReparaFailure.servicoIndisponivel(
          message: 'm',
          retryAfter: Duration(seconds: 5),
        ).retryAfter,
        const Duration(seconds: 5),
      );
      expect(
        const ReparaFailure.servicoIndisponivel(message: 'm').retryAfter,
        isNull,
      );
      const invalida = ReparaFailure.requisicaoInvalida(message: 'm');
      expect(invalida.ehRequisicaoInvalida, isTrue);
      expect(invalida.ehLimiteExcedido, isFalse);
      expect(invalida.retryAfter, isNull);
      expect(
        const ReparaFailure.naoEncontrado(message: 'm').ehRequisicaoInvalida,
        isFalse,
      );
    });

    test('nenhum variant expõe stack trace ou exception na mensagem', () {
      const failures = <ReparaFailure>[
        ReparaFailure.dadosIndisponiveis(message: 'msg'),
        ReparaFailure.envioFalhou(message: 'msg'),
        ReparaFailure.localizacaoIndisponivel(message: 'msg'),
        ReparaFailure.capturaFalhou(message: 'msg'),
        ReparaFailure.desconhecida(message: 'msg'),
      ];
      for (final f in failures) {
        expect(f.message, isNot(contains('#0')));
        expect(f.message, isNot(contains('Exception')));
        expect(f.message, isNot(contains('Stack')));
      }
    });
  });
}
