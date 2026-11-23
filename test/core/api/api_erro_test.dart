import 'package:flutter_test/flutter_test.dart';
import 'package:repara/core/api/api_erro.dart';

void main() {
  group('ApiErro.analisar', () {
    test('lê o internalCode de um envelope válido', () {
      final erro = ApiErro.analisar(
        status: 400,
        corpo:
            '{"statusCode":400,"message":"x","response":[{"campo":"a",'
            '"mensagem":"m"}],"internalCode":"VALIDACAO_FALHOU",'
            '"description":"d"}',
      );
      expect(erro.status, 400);
      expect(erro.internalCode, 'VALIDACAO_FALHOU');
    });

    test('tolera envelope só com internalCode (campos vazios omitidos)', () {
      final erro = ApiErro.analisar(
        status: 404,
        corpo: '{"internalCode":"RECURSO_NAO_ENCONTRADO"}',
      );
      expect(erro.internalCode, 'RECURSO_NAO_ENCONTRADO');
    });

    final malformados = <String, String?>{
      'nulo': null,
      'vazio': '',
      'não JSON': '<html>502 Bad Gateway</html>',
      'JSON truncado': '{"internalCode":"ERRO_INT',
      'array': '[{"internalCode":"ERRO_INTERNO"}]',
      'string': '"ERRO_INTERNO"',
      'número': '42',
      'sem internalCode': '{"statusCode":500}',
      'internalCode nulo': '{"internalCode":null}',
      'internalCode número': '{"internalCode":7}',
      'internalCode objeto': '{"internalCode":{"a":1}}',
      'internalCode vazio': '{"internalCode":""}',
      'internalCode minúsculo': '{"internalCode":"erro_interno"}',
      'internalCode com espaço': '{"internalCode":"ERRO INTERNO"}',
      'internalCode gigante': '{"internalCode":"A${'B' * 200}"}',
    };
    malformados.forEach((nome, corpo) {
      test('envelope malformado ($nome) resulta em código nulo', () {
        final erro = ApiErro.analisar(status: 500, corpo: corpo);
        expect(erro.internalCode, isNull);
        expect(erro.status, 500);
      });
    });

    test('mantém o status HTTP mesmo se o corpo traz outro statusCode', () {
      final erro = ApiErro.analisar(
        status: 503,
        corpo: '{"statusCode":200,"internalCode":"SERVICO_INDISPONIVEL"}',
      );
      expect(erro.status, 503);
    });
  });

  group('ApiErro Retry-After', () {
    test('segundos inteiros viram Duration', () {
      expect(
        ApiErro.analisar(status: 429, retryAfter: '7').retryAfter,
        const Duration(seconds: 7),
      );
      expect(
        ApiErro.analisar(status: 429, retryAfter: ' 5 ').retryAfter,
        const Duration(seconds: 5),
      );
    });

    for (final invalido in <String?>[
      null,
      '',
      'abc',
      '0',
      '-3',
      '1.5',
      'Wed, 21 Oct 2026 07:28:00 GMT',
    ]) {
      test('valor inválido ($invalido) é ignorado', () {
        expect(
          ApiErro.analisar(status: 429, retryAfter: invalido).retryAfter,
          isNull,
        );
      });
    }

    test('valor absurdo é limitado ao teto', () {
      expect(
        ApiErro.analisar(status: 429, retryAfter: '999999').retryAfter,
        ApiErro.esperaMaxima,
      );
    });
  });

  test('toString não inclui o corpo da resposta', () {
    final erro = ApiErro.analisar(
      status: 400,
      corpo:
          '{"internalCode":"VALIDACAO_FALHOU","message":"lat -23.5 lon -46.6",'
          '"response":[{"campo":"latitude","mensagem":"-23.5"}]}',
      retryAfter: '3',
    );
    final texto = erro.toString();
    expect(texto, contains('VALIDACAO_FALHOU'));
    expect(texto, isNot(contains('-23.5')));
    expect(texto, isNot(contains('latitude')));
    expect(texto, isNot(contains('message')));
  });
}
