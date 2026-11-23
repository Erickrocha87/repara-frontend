// Consulta por código (`POST /ocorrencia/consulta`) e "Meus registros"
// (`GET /me/ocorrencias`) no repositório HTTP, com `http.Client` falso.
import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:repara/core/api/api_client.dart';
import 'package:repara/core/api/api_config.dart';
import 'package:repara/core/api/falha_de_api.dart';
import 'package:repara/core/session/authenticated_client.dart';
import 'package:repara/core/session/session_manager.dart';
import 'package:repara/core/session/session_store.dart';
import 'package:repara/features/demands/data/http/http_repara_repository.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';
import 'package:repara/features/demands/domain/entities/status_ocorrencia.dart';
import 'package:repara/features/tracking/domain/linha_do_tempo.dart';

import '../../../../core/session/session_test_support.dart';

const _codigo = '7K2MQ9XT';
final String kFalhaRespostaInvalidaMensagem = kFalhaRespostaInvalida.message;

Map<String, Object?> _categoria() => {
  'id': 1,
  'codigo': 'BURACO',
  'nome': 'Buraco',
};

Map<String, Object?> _consulta({
  Object? codigo = _codigo,
  Object? statusOcorrencia = 'NOVA_DEMANDA',
  Object? statusDemanda = 'ABERTA',
  Object? numeroProtocolo = '2026/12345',
  Object? categoria,
  Object? criadoEm = '2026-11-20T10:00:00Z',
  Object? atualizadoEm = '2026-11-21T10:00:00-03:00',
  Object? linhaDoTempo,
  Object? minha = true,
}) => {
  'codigo': codigo,
  'statusOcorrencia': statusOcorrencia,
  'statusDemanda': statusDemanda,
  'numeroProtocolo': ?numeroProtocolo,
  'categoria': categoria ?? _categoria(),
  'criadoEm': criadoEm,
  'atualizadoEm': atualizadoEm,
  'linhaDoTempo':
      linhaDoTempo ??
      [
        {'status': 'RECEBIDA', 'em': '2026-11-20T10:00:00Z'},
        {'status': 'ABERTA', 'em': '2026-11-20T11:00:00Z'},
      ],
  'minha': minha,
};

Map<String, Object?> _resumo(String codigo, {Object? statusDemanda}) => {
  'codigo': codigo,
  'statusOcorrencia': 'RECEBIDA',
  'statusDemanda': statusDemanda,
  'categoria': _categoria(),
  'criadoEm': '2026-11-20T10:00:00Z',
  'atualizadoEm': '2026-11-21T10:00:00Z',
};

final class _Ambiente {
  _Ambiente(this.resposta) {
    final agora = DateTime.utc(2026, 11, 22, 12);
    backend = BackendDeTeste(() => agora);
    final api = ApiClient(
      client: MockClient((pedido) async {
        if (pedido.url.path.startsWith('/session/')) {
          return backend.tratar(pedido);
        }
        dados.add(pedido);
        return resposta(pedido);
      }),
      config: ApiConfig(
        baseUrl: kBaseTeste,
        timeoutLeitura: const Duration(milliseconds: 200),
      ),
    );
    final sessao = SessionManager(
      api: api,
      store: InMemorySessionStore(),
      relogio: () => agora,
    );
    repositorio = HttpReparaRepository(
      cliente: AuthenticatedClient(api: api, sessao: sessao),
    );
  }

  final FutureOr<http.Response> Function(http.Request) resposta;
  late final BackendDeTeste backend;
  late final HttpReparaRepository repositorio;
  final List<http.Request> dados = [];
}

void main() {
  group('acompanhamento (POST /ocorrencia/consulta)', () {
    test('envia JSON canônico com Content-Length e bearer', () async {
      final a = _Ambiente((_) => jsonResposta(_consulta()));

      await a.repositorio.acompanhamento(_codigo);

      final pedido = a.dados.single;
      expect(pedido.method, 'POST');
      expect(pedido.url.path, '/ocorrencia/consulta');
      expect(pedido.url.query, isEmpty);
      expect(pedido.headers['authorization'], startsWith('Bearer '));
      expect(pedido.headers['accept'], 'application/json');
      expect(pedido.headers['content-type'], contains('application/json'));
      expect(jsonDecode(pedido.body), {'codigo': _codigo});
      expect(pedido.bodyBytes.length, lessThanOrEqualTo(1024));
      expect(pedido.contentLength, pedido.bodyBytes.length);
      expect(pedido.contentLength, greaterThan(0));
    });

    test('a forma de exibição vai como código canônico', () async {
      final a = _Ambiente((_) => jsonResposta(_consulta()));

      await a.repositorio.acompanhamento('rpr-7k2m-q9xt');

      expect(jsonDecode(a.dados.single.body), {'codigo': _codigo});
    });

    test('código malformado vira naoEncontrado sem requisição', () async {
      final a = _Ambiente((_) => jsonResposta(_consulta()));

      for (final ruim in ['', 'abc', '7K2MQ9XTT', 'ILOU0000', '7K2M Q9X!']) {
        final falha = await capturarFalha(
          () => a.repositorio.acompanhamento(ruim),
        );
        expect(falha.ehNaoEncontrado, isTrue, reason: 'entrada: $ruim');
        expect(falha.message, isNot(contains(ruim.isEmpty ? '\u0000' : ruim)));
      }
      expect(a.dados, isEmpty);
    });

    test('200 completo é mapeado, datas em UTC, demandaId nulo', () async {
      final a = _Ambiente((_) => jsonResposta(_consulta()));

      final r = await a.repositorio.acompanhamento(_codigo);

      expect(r.codigo, _codigo);
      expect(r.statusOcorrencia, StatusOcorrencia.novaDemanda);
      expect(r.statusDemanda, StatusDemanda.aberta);
      expect(r.numeroProtocolo, '2026/12345');
      expect(r.categoria.id, 1);
      expect(r.categoria.codigo, 'BURACO');
      expect(r.categoria.nome, 'Buraco');
      expect(r.criadoEm, DateTime.utc(2026, 11, 20, 10));
      expect(r.atualizadoEm, DateTime.utc(2026, 11, 21, 13));
      expect(r.atualizadoEm.isUtc, isTrue);
      expect(r.minha, isTrue);
      expect(r.demandaId, isNull);
      expect(r.linhaDoTempo, hasLength(2));
      expect(r.linhaDoTempo.first.tipo, TipoEventoLinhaDoTempo.recebida);
      expect(r.linhaDoTempo.last.tipo, TipoEventoLinhaDoTempo.aberta);
      expect(r.linhaDoTempo.last.em, DateTime.utc(2026, 11, 20, 11));
    });

    test('campos opcionais e valores desconhecidos são tolerados', () async {
      final a = _Ambiente(
        (_) => jsonResposta(
          _consulta(
            statusOcorrencia: 'EM_ALGO_NOVO',
            statusDemanda: null,
            numeroProtocolo: null,
            minha: false,
            linhaDoTempo: [
              {'status': 'RECEBIDA', 'em': '2026-11-20T10:00:00Z'},
              {'status': 'STATUS_NOVO', 'em': null},
              {'status': null},
            ],
          ),
        ),
      );

      final r = await a.repositorio.acompanhamento(_codigo);

      expect(r.statusOcorrencia, StatusOcorrencia.desconhecido);
      expect(r.statusDemanda, isNull);
      expect(r.numeroProtocolo, isNull);
      expect(r.minha, isFalse);
      expect(r.linhaDoTempo.map((e) => e.tipo), [
        TipoEventoLinhaDoTempo.recebida,
        TipoEventoLinhaDoTempo.desconhecido,
        TipoEventoLinhaDoTempo.desconhecido,
      ]);
      expect(r.linhaDoTempo[1].em, isNull);
    });

    test('statusDemanda desconhecido vira nulo', () async {
      final a = _Ambiente(
        (_) => jsonResposta(_consulta(statusDemanda: 'ARQUIVADA')),
      );
      final r = await a.repositorio.acompanhamento(_codigo);
      expect(r.statusDemanda, isNull);
    });

    test('RESOLVIDA e REJEITADA são mapeados', () async {
      for (final (texto, esperado) in [
        ('RESOLVIDA', StatusDemanda.resolvida),
        ('REJEITADA', StatusDemanda.rejeitada),
      ]) {
        final a = _Ambiente(
          (_) => jsonResposta(_consulta(statusDemanda: texto)),
        );
        expect(
          (await a.repositorio.acompanhamento(_codigo)).statusDemanda,
          esperado,
        );
      }
    });

    group('formato inválido vira respostaInvalida', () {
      final casos = <String, Object?>{
        'corpo que não é objeto': <Object>[],
        'sem codigo': _consulta()..remove('codigo'),
        'codigo não canônico': _consulta(codigo: 'rpr-7k2m-q9xt'),
        'codigo de outro tipo': _consulta(codigo: 12),
        'sem statusOcorrencia': _consulta()..remove('statusOcorrencia'),
        'statusOcorrencia vazio': _consulta(statusOcorrencia: ''),
        'statusDemanda numérico': _consulta(statusDemanda: 3),
        'numeroProtocolo numérico': _consulta(numeroProtocolo: 5),
        'categoria ausente': _consulta()..remove('categoria'),
        'categoria sem nome': _consulta(categoria: {'id': 1, 'codigo': 'X'}),
        'criadoEm inválido': _consulta(criadoEm: 'ontem'),
        'atualizadoEm ausente': _consulta()..remove('atualizadoEm'),
        'linhaDoTempo ausente': _consulta()..remove('linhaDoTempo'),
        'linhaDoTempo não é lista': _consulta(linhaDoTempo: {'a': 1}),
        'evento não é objeto': _consulta(linhaDoTempo: ['RECEBIDA']),
        'evento com status numérico': _consulta(
          linhaDoTempo: [
            {'status': 1, 'em': null},
          ],
        ),
        'evento com data inválida': _consulta(
          linhaDoTempo: [
            {'status': 'RECEBIDA', 'em': 'x'},
          ],
        ),
        'minha ausente': _consulta()..remove('minha'),
        'minha não booleano': _consulta(minha: 'true'),
      };
      casos.forEach((nome, corpo) {
        test(nome, () async {
          final a = _Ambiente((_) => jsonResposta(corpo!));
          final falha = await capturarFalha(
            () => a.repositorio.acompanhamento(_codigo),
          );
          expect(falha.message, kFalhaRespostaInvalidaMensagem);
        });
      });

      test('JSON malformado', () async {
        final a = _Ambiente((_) => http.Response('{', 200));
        final falha = await capturarFalha(
          () => a.repositorio.acompanhamento(_codigo),
        );
        expect(falha.message, kFalhaRespostaInvalidaMensagem);
      });
    });

    group('erros', () {
      test('404 é naoEncontrado com texto de protocolo', () async {
        final a = _Ambiente((_) => erroResposta(404, 'RECURSO_NAO_ENCONTRADO'));
        final falha = await capturarFalha(
          () => a.repositorio.acompanhamento(_codigo),
        );
        expect(falha.ehNaoEncontrado, isTrue);
        expect(falha.message, contains('protocolo'));
        expect(falha.message, isNot(contains(_codigo)));
        expect(a.dados, hasLength(1));
      });

      test(
        '429 é limiteExcedido com Retry-After e sem nova tentativa',
        () async {
          final a = _Ambiente(
            (_) => http.Response(
              '{"statusCode":429,"internalCode":"LIMITE_EXCEDIDO"}',
              429,
              headers: {
                'retry-after': '42',
                'content-type': 'application/json',
              },
            ),
          );
          final falha = await capturarFalha(
            () => a.repositorio.acompanhamento(_codigo),
          );
          expect(falha.ehLimiteExcedido, isTrue);
          expect(falha.retryAfter, const Duration(seconds: 42));
          expect(a.dados, hasLength(1));
        },
      );

      for (final (status, codigo) in [
        (400, 'VALIDACAO_FALHOU'),
        (400, 'CORPO_ILEGIVEL'),
        (413, 'CORPO_MUITO_GRANDE'),
        (415, 'TIPO_MIDIA_NAO_SUPORTADO'),
      ]) {
        test('$status $codigo é requisicaoInvalida', () async {
          final a = _Ambiente((_) => erroResposta(status, codigo));
          final falha = await capturarFalha(
            () => a.repositorio.acompanhamento(_codigo),
          );
          expect(falha.ehRequisicaoInvalida, isTrue);
        });
      }

      test('500 é falha de servidor', () async {
        final a = _Ambiente((_) => erroResposta(500, 'ERRO_INTERNO'));
        final falha = await capturarFalha(
          () => a.repositorio.acompanhamento(_codigo),
        );
        expect(falha.toString(), startsWith('ReparaFailure.servidor'));
      });
    });
  });

  group('minhasOcorrencias (GET /me/ocorrencias)', () {
    test('primeira página: limite 20, sem cursor, com bearer', () async {
      final a = _Ambiente(
        (_) => jsonResposta({'itens': <Object>[], 'proximoCursor': null}),
      );

      final pagina = await a.repositorio.minhasOcorrencias();

      final pedido = a.dados.single;
      expect(pedido.method, 'GET');
      expect(pedido.url.path, '/me/ocorrencias');
      expect(pedido.url.queryParameters, {'limite': '20'});
      expect(pedido.headers['authorization'], startsWith('Bearer '));
      expect(pagina.itens, isEmpty);
      expect(pagina.proximoCursor, isNull);
    });

    test('cursor opaco vai sem alteração e codificado na URL', () async {
      const cursor = 'a+b/c=d&e f?%2B==';
      final a = _Ambiente(
        (_) => jsonResposta({'itens': <Object>[], 'proximoCursor': null}),
      );

      await a.repositorio.minhasOcorrencias(cursor: cursor);

      final pedido = a.dados.single;
      expect(pedido.url.queryParameters['cursor'], cursor);
      expect(pedido.url.queryParameters['limite'], '20');
      expect(pedido.url.query, isNot(contains('&e f')));
      expect(pedido.url.query, isNot(contains('+b')));
    });

    test('item completo e opcionais são mapeados', () async {
      final a = _Ambiente(
        (_) => jsonResposta({
          'itens': [
            {
              ..._resumo(_codigo, statusDemanda: 'RESOLVIDA'),
              'numeroProtocolo': '2026/1',
            },
            _resumo('00000001'),
            _resumo('00000002', statusDemanda: 'NOVO_STATUS'),
          ],
          'proximoCursor': 'abc',
        }),
      );

      final pagina = await a.repositorio.minhasOcorrencias();

      expect(pagina.proximoCursor, 'abc');
      expect(pagina.itens, hasLength(3));
      final primeiro = pagina.itens[0];
      expect(primeiro.codigo, _codigo);
      expect(primeiro.statusOcorrencia, StatusOcorrencia.recebida);
      expect(primeiro.statusDemanda, StatusDemanda.resolvida);
      expect(primeiro.numeroProtocolo, '2026/1');
      expect(primeiro.categoria.nome, 'Buraco');
      expect(primeiro.criadoEm, DateTime.utc(2026, 11, 20, 10));
      expect(primeiro.atualizadoEm.isUtc, isTrue);
      expect(pagina.itens[1].statusDemanda, isNull);
      expect(pagina.itens[1].numeroProtocolo, isNull);
      expect(pagina.itens[2].statusDemanda, isNull);
    });

    test('duas páginas: o cursor da primeira volta na segunda', () async {
      final a = _Ambiente((pedido) {
        final cursor = pedido.url.queryParameters['cursor'];
        if (cursor == null) {
          return jsonResposta({
            'itens': [_resumo('AAAAAAAA')],
            'proximoCursor': 'p/2+==',
          });
        }
        return jsonResposta({
          'itens': [_resumo('BBBBBBBB')],
          'proximoCursor': null,
        });
      });

      final p1 = await a.repositorio.minhasOcorrencias();
      final p2 = await a.repositorio.minhasOcorrencias(
        cursor: p1.proximoCursor,
      );

      expect(p1.itens.single.codigo, 'AAAAAAAA');
      expect(p2.itens.single.codigo, 'BBBBBBBB');
      expect(p2.proximoCursor, isNull);
      expect(a.dados, hasLength(2));
      expect(a.dados.last.url.queryParameters['cursor'], 'p/2+==');
    });

    group('formato inválido vira respostaInvalida', () {
      final casos = <String, Object?>{
        'corpo que não é objeto': <Object>[],
        'sem itens': {'proximoCursor': null},
        'itens não é lista': {'itens': 'x'},
        'item não é objeto': {
          'itens': ['x'],
        },
        'item com codigo não canônico': {
          'itens': [_resumo('abc')],
        },
        'item sem categoria': {
          'itens': [_resumo(_codigo)..remove('categoria')],
        },
        'item com data inválida': {
          'itens': [_resumo(_codigo)..['criadoEm'] = 'x'],
        },
        'item sem statusOcorrencia': {
          'itens': [_resumo(_codigo)..remove('statusOcorrencia')],
        },
        'proximoCursor numérico': {'itens': <Object>[], 'proximoCursor': 3},
        'proximoCursor vazio': {'itens': <Object>[], 'proximoCursor': ''},
      };
      casos.forEach((nome, corpo) {
        test(nome, () async {
          final a = _Ambiente((_) => jsonResposta(corpo!));
          final falha = await capturarFalha(a.repositorio.minhasOcorrencias);
          expect(falha.message, kFalhaRespostaInvalidaMensagem);
        });
      });
    });

    group('erros', () {
      test('400 de cursor é requisicaoInvalida', () async {
        final a = _Ambiente((_) => erroResposta(400, 'VALIDACAO_FALHOU'));
        final falha = await capturarFalha(
          () => a.repositorio.minhasOcorrencias(cursor: 'forjado'),
        );
        expect(falha.ehRequisicaoInvalida, isTrue);
        expect(falha.message, isNot(contains('forjado')));
      });

      test('429 é limiteExcedido com Retry-After', () async {
        final a = _Ambiente(
          (_) => http.Response(
            '{"statusCode":429,"internalCode":"LIMITE_EXCEDIDO"}',
            429,
            headers: {'retry-after': '9', 'content-type': 'application/json'},
          ),
        );
        final falha = await capturarFalha(a.repositorio.minhasOcorrencias);
        expect(falha.ehLimiteExcedido, isTrue);
        expect(falha.retryAfter, const Duration(seconds: 9));
        expect(a.dados, hasLength(1));
      });

      test('503 é servicoIndisponivel', () async {
        final a = _Ambiente((_) => erroResposta(503, 'SERVICO_INDISPONIVEL'));
        final falha = await capturarFalha(a.repositorio.minhasOcorrencias);
        expect(falha.toString(), contains('servicoIndisponivel'));
      });
    });
  });
}
