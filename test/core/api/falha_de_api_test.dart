import 'package:flutter_test/flutter_test.dart';
import 'package:repara/core/api/api_erro.dart';
import 'package:repara/core/api/falha_de_api.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';

/// Tipo observável da falha, para a tabela.
String _tipo(ReparaFailure f) {
  final texto = f.toString();
  return texto.substring('ReparaFailure.'.length, texto.indexOf('('));
}

ReparaFailure _mapear(
  int status,
  String? codigo, {
  ContextoFalha contexto = ContextoFalha.leitura,
  String? retryAfter,
}) {
  return falhaDeApi(
    ApiErro.analisar(
      status: status,
      corpo: codigo == null ? null : '{"internalCode":"$codigo"}',
      retryAfter: retryAfter,
    ),
    contexto: contexto,
  );
}

void main() {
  // Catálogo completo do backend (docs/API_CONTRACT.md do backend):
  // código, status padrão, tipo esperado.
  const catalogo = <(String, int, String)>[
    ('VALIDACAO_FALHOU', 400, 'requisicaoInvalida'),
    ('CORPO_ILEGIVEL', 400, 'requisicaoInvalida'),
    ('PARAMETRO_AUSENTE', 400, 'requisicaoInvalida'),
    ('PARAMETRO_INVALIDO', 400, 'requisicaoInvalida'),
    ('PARTE_AUSENTE', 400, 'requisicaoInvalida'),
    ('MULTIPART_INVALIDO', 400, 'requisicaoInvalida'),
    ('REQUISICAO_INVALIDA', 400, 'requisicaoInvalida'),
    ('TIPO_IMAGEM_NAO_SUPORTADO', 400, 'fotoInvalida'),
    ('IMAGEM_INVALIDA', 400, 'fotoInvalida'),
    ('NAO_AUTENTICADO', 401, 'sessaoInvalida'),
    ('TOKEN_GOOGLE_INVALIDO', 401, 'loginGoogleFalhou'),
    ('ACESSO_NEGADO', 403, 'acessoNegado'),
    ('RECURSO_NAO_ENCONTRADO', 404, 'naoEncontrado'),
    ('METODO_NAO_PERMITIDO', 405, 'requisicaoInvalida'),
    ('CONFLITO', 409, 'conflito'),
    ('TIPO_MIDIA_NAO_ACEITO', 406, 'requisicaoInvalida'),
    ('ARQUIVO_MUITO_GRANDE', 413, 'fotoInvalida'),
    ('CORPO_MUITO_GRANDE', 413, 'requisicaoInvalida'),
    ('TIPO_MIDIA_NAO_SUPORTADO', 415, 'requisicaoInvalida'),
    ('LOCALIZACAO_DESLOCADA', 422, 'localizacaoDeslocada'),
    ('LIMITE_EXCEDIDO', 429, 'limiteExcedido'),
    ('ERRO_INTERNO', 500, 'servidor'),
    ('SERVICO_INDISPONIVEL', 503, 'servicoIndisponivel'),
    ('LOGIN_GOOGLE_INDISPONIVEL', 503, 'loginGoogleIndisponivel'),
  ];

  group('falhaDeApi: catálogo internalCode', () {
    for (final (codigo, status, esperado) in catalogo) {
      for (final contexto in ContextoFalha.values) {
        test('$codigo ($status, ${contexto.name}) -> $esperado', () {
          final falha = _mapear(status, codigo, contexto: contexto);
          expect(_tipo(falha), esperado);
          expect(falha.message, isNotEmpty);
        });
      }
    }

    test('o código vence o status (CONFLITO com status 400)', () {
      expect(_tipo(_mapear(400, 'CONFLITO')), 'conflito');
    });

    test('a tabela cobre os 24 códigos do catálogo, sem repetição', () {
      expect(catalogo.map((e) => e.$1).toSet(), hasLength(24));
    });
  });

  group('falhaDeApi: mensagens por contexto', () {
    test('RECURSO_NAO_ENCONTRADO na consulta usa o texto uniforme', () {
      final falha = _mapear(
        404,
        'RECURSO_NAO_ENCONTRADO',
        contexto: ContextoFalha.consulta,
      );
      expect(falha.message, contains('Não encontramos um protocolo'));
    });

    test('RECURSO_NAO_ENCONTRADO no envio diz categoria indisponível', () {
      final falha = _mapear(
        404,
        'RECURSO_NAO_ENCONTRADO',
        contexto: ContextoFalha.envio,
      );
      expect(falha.message, contains('Categoria indisponível'));
    });

    test('RECURSO_NAO_ENCONTRADO na leitura tem texto genérico', () {
      final falha = _mapear(404, 'RECURSO_NAO_ENCONTRADO');
      expect(falha.message, isNot(contains('protocolo')));
      expect(falha.message, isNot(contains('Categoria')));
    });

    test('CONFLITO muda de texto entre envio e conta', () {
      final envio = _mapear(409, 'CONFLITO', contexto: ContextoFalha.envio);
      final conta = _mapear(409, 'CONFLITO', contexto: ContextoFalha.conta);
      expect(envio.message, isNot(conta.message));
      expect(conta.message, contains('vinculada'));
    });
  });

  group('falhaDeApi: Retry-After', () {
    test('429 leva retryAfter e o mostra na mensagem', () {
      final falha = _mapear(429, 'LIMITE_EXCEDIDO', retryAfter: '42');
      expect(falha.toString(), contains('retryAfter: 42s'));
      expect(falha.message, contains('42 s'));
    });

    test('429 sem header usa a espera padrão', () {
      final falha = _mapear(429, 'LIMITE_EXCEDIDO');
      final s = kEsperaPadraoLimite.inSeconds;
      expect(falha.toString(), contains('retryAfter: ${s}s'));
      expect(falha.message, contains('$s s'));
    });

    test('429 sem envelope também leva retryAfter', () {
      final falha = _mapear(429, null, retryAfter: '9');
      expect(_tipo(falha), 'limiteExcedido');
      expect(falha.toString(), contains('retryAfter: 9s'));
    });

    test('503 com Retry-After (vaga de upload) preserva a espera', () {
      final falha = _mapear(503, 'SERVICO_INDISPONIVEL', retryAfter: '5');
      expect(falha.toString(), contains('retryAfter: 5s'));
    });

    test('503 sem Retry-After deixa retryAfter nulo', () {
      final falha = _mapear(503, 'SERVICO_INDISPONIVEL');
      expect(falha.toString(), contains('retryAfter: null'));
    });
  });

  group('falhaDeApi: sem código conhecido, pelo status', () {
    const porStatus = <int, String>{
      400: 'requisicaoInvalida',
      401: 'sessaoInvalida',
      403: 'acessoNegado',
      404: 'naoEncontrado',
      409: 'conflito',
      413: 'fotoInvalida',
      429: 'limiteExcedido',
      500: 'servidor',
      502: 'servidor',
      503: 'servidor',
      599: 'servidor',
      302: 'desconhecida',
      405: 'desconhecida',
      406: 'desconhecida',
      408: 'desconhecida',
      415: 'desconhecida',
      422: 'desconhecida',
    };
    porStatus.forEach((status, esperado) {
      test('envelope ausente, $status -> $esperado', () {
        expect(_tipo(_mapear(status, null)), esperado);
      });
      test('código desconhecido, $status -> $esperado', () {
        expect(_tipo(_mapear(status, 'CODIGO_DO_FUTURO')), esperado);
      });
    });

    test('envelope malformado cai no status', () {
      final falha = falhaDeApi(
        ApiErro.analisar(status: 409, corpo: '<html>oops</html>'),
        contexto: ContextoFalha.leitura,
      );
      expect(_tipo(falha), 'conflito');
    });
  });

  group('falhas locais e privacidade', () {
    test('rede, timeout e parse têm tipos próprios', () {
      expect(_tipo(kFalhaSemConexao), 'semConexao');
      expect(_tipo(kFalhaTempoEsgotado), 'tempoEsgotado');
      expect(_tipo(kFalhaRespostaInvalida), 'respostaInvalida');
    });

    test('a mensagem nunca vem do texto do servidor', () {
      const segredo = 'TEXTO-DO-SERVIDOR lat=-23.5 chave=abc';
      final falha = falhaDeApi(
        ApiErro.analisar(
          status: 400,
          corpo:
              '{"internalCode":"VALIDACAO_FALHOU","message":"$segredo",'
              '"description":"$segredo","response":[{"campo":"x",'
              '"mensagem":"$segredo"}]}',
        ),
        contexto: ContextoFalha.envio,
      );
      expect(falha.message, isNot(contains('TEXTO-DO-SERVIDOR')));
      expect(falha.toString(), isNot(contains('TEXTO-DO-SERVIDOR')));
      expect(falha.toString(), isNot(contains('-23.5')));
    });

    test('todas as falhas mapeadas têm mensagem pt-BR sem detalhe técnico', () {
      for (final (codigo, status, _) in catalogo) {
        for (final contexto in ContextoFalha.values) {
          final m = _mapear(status, codigo, contexto: contexto).message;
          expect(m, isNot(contains('Exception')));
          expect(m, isNot(contains(codigo)));
          expect(m, isNot(contains('http')));
        }
      }
    });
  });
}
