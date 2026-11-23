import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:repara/core/api/api_client.dart';
import 'package:repara/core/api/api_config.dart';
import 'package:repara/core/session/authenticated_client.dart';
import 'package:repara/core/session/session_manager.dart';
import 'package:repara/core/session/session_store.dart';
import 'package:repara/features/demands/data/http/http_repara_repository.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';

import '../../../../core/session/session_test_support.dart';

NovaOcorrenciaDraft _rascunho() =>
    NovaOcorrenciaDraft(descricao: 'x', criadoEm: DateTime.utc(2026, 11, 22));

const _centro = Coordenada(latitude: -23.55, longitude: -46.63);

Map<String, Object?> _categoria([int id = 1]) => {
  'id': id,
  'codigo': 'BURACO',
  'nome': 'Buraco',
};

Map<String, Object?> _item({
  Object id = 42,
  String status = 'ABERTA',
  double lat = -23.5495,
  double lng = -46.6335,
}) => {
  'id': id,
  'categoria': _categoria(),
  'status': status,
  'relatos': 3,
  'latitude': lat,
  'longitude': lng,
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
  group('categorias', () {
    test('faz GET /categorias com bearer e mapeia sem raio', () async {
      final a = _Ambiente((_) => jsonResposta([_categoria(), _categoria(2)]));

      final lista = await a.repositorio.categorias();

      expect(lista, hasLength(2));
      expect(
        lista.first,
        const Categoria(id: 1, codigo: 'BURACO', nome: 'Buraco'),
      );
      expect(lista.first.raioMatchingMetros, isNull);
      final pedido = a.dados.single;
      expect(pedido.method, 'GET');
      expect(pedido.url.path, '/categorias');
      expect(pedido.headers['authorization'], startsWith('Bearer '));
    });

    test('lista vazia', () async {
      final a = _Ambiente((_) => jsonResposta(<Object>[]));
      expect(await a.repositorio.categorias(), isEmpty);
    });

    test('item sem campo obrigatorio vira respostaInvalida', () async {
      final a = _Ambiente(
        (_) => jsonResposta([
          {'id': 1, 'codigo': 'X'},
        ]),
      );
      final falha = await capturarFalha(a.repositorio.categorias);
      expect(falha.message, kFalhaRespostaInvalidaMensagem);
    });

    test('corpo que nao e lista vira respostaInvalida', () async {
      final a = _Ambiente((_) => jsonResposta({'x': 1}));
      final falha = await capturarFalha(a.repositorio.categorias);
      expect(falha.message, kFalhaRespostaInvalidaMensagem);
    });

    test('JSON malformado vira respostaInvalida', () async {
      final a = _Ambiente((_) => http.Response('{nao e json', 200));
      final falha = await capturarFalha(a.repositorio.categorias);
      expect(falha.message, kFalhaRespostaInvalidaMensagem);
    });
  });

  group('demandasProximas', () {
    test('envia o bbox de 2 km, sem status nem limite', () async {
      final a = _Ambiente(
        (_) => jsonResposta({'itens': <Object>[], 'truncado': false}),
      );

      final lista = await a.repositorio.demandasProximas(centro: _centro);

      expect(lista, isEmpty);
      final url = a.dados.single.url;
      expect(url.path, '/demandas');
      final q = url.queryParameters;
      expect(q.keys.toSet(), {
        'minLat',
        'minLng',
        'maxLat',
        'maxLng',
      }, reason: 'status e limite ficam no padrao do servidor');
      final minLat = double.parse(q['minLat']!);
      final maxLat = double.parse(q['maxLat']!);
      final minLng = double.parse(q['minLng']!);
      final maxLng = double.parse(q['maxLng']!);
      expect((minLat + maxLat) / 2, closeTo(_centro.latitude, 1e-9));
      expect((minLng + maxLng) / 2, closeTo(_centro.longitude, 1e-9));
      // 2 km ~ 0,018 grau de latitude para cada lado.
      expect(maxLat - minLat, closeTo(2 * 2000 / 111320, 1e-9));
      expect(maxLat - minLat, lessThanOrEqualTo(0.5));
      expect(maxLng - minLng, lessThanOrEqualTo(0.5));
      expect(maxLng - minLng, greaterThan(maxLat - minLat));
    });

    test('raio enorme e limitado a 0,5 grau por lado', () async {
      final a = _Ambiente(
        (_) => jsonResposta({'itens': <Object>[], 'truncado': false}),
      );
      await a.repositorio.demandasProximas(
        centro: _centro,
        raioMetros: double.infinity,
      );
      final q = a.dados.single.url.queryParameters;
      expect(
        double.parse(q['maxLat']!) - double.parse(q['minLat']!),
        lessThanOrEqualTo(0.5),
      );
      expect(
        double.parse(q['maxLng']!) - double.parse(q['minLng']!),
        lessThanOrEqualTo(0.5),
      );
    });

    test(
      'raio grande nunca ultrapassa 0,5 grau (folga de ponto flutuante)',
      () async {
        for (final lat in <double>[-23.5505, 0.1, 47.333333, -60.7]) {
          final a = _Ambiente(
            (_) => jsonResposta({'itens': <Object>[], 'truncado': false}),
          );
          await a.repositorio.demandasProximas(
            centro: Coordenada(latitude: lat, longitude: -46.6333),
            raioMetros: 1e9,
          );
          final q = a.dados.single.url.queryParameters;
          final ladoLat =
              double.parse(q['maxLat']!) - double.parse(q['minLat']!);
          final ladoLng =
              double.parse(q['maxLng']!) - double.parse(q['minLng']!);
          expect(ladoLat, lessThan(0.5), reason: 'lat $lat');
          expect(ladoLng, lessThan(0.5), reason: 'lat $lat');
          expect(ladoLat, closeTo(0.4999, 1e-9));
        }
      },
    );

    test('perto do polo e da data limite nao sai das faixas validas', () async {
      final a = _Ambiente(
        (_) => jsonResposta({'itens': <Object>[], 'truncado': false}),
      );
      await a.repositorio.demandasProximas(
        centro: const Coordenada(latitude: 89.99, longitude: 179.99),
      );
      final q = a.dados.single.url.queryParameters;
      expect(double.parse(q['maxLat']!), lessThanOrEqualTo(90));
      expect(double.parse(q['maxLng']!), lessThanOrEqualTo(180));
      expect(double.parse(q['minLat']!), lessThan(double.parse(q['maxLat']!)));
      expect(double.parse(q['minLng']!), lessThan(double.parse(q['maxLng']!)));
    });

    test(
      'mapeia itens, ordena por distancia e ignora status desconhecido',
      () async {
        final a = _Ambiente(
          (_) => jsonResposta({
            'itens': [
              _item(id: 1, lat: -23.54, lng: -46.63),
              _item(id: 2, status: 'ARQUIVADA'),
              _item(id: 3, lat: -23.5499, lng: -46.63),
            ],
            'truncado': false,
          }),
        );

        final lista = await a.repositorio.demandasProximas(centro: _centro);

        expect(lista.map((d) => d.id), ['3', '1']);
        final d = lista.first;
        expect(d.status, StatusDemanda.aberta);
        expect(d.relatos, 3);
        expect(d.categoria.nome, 'Buraco');
        expect(d.categoria.raioMatchingMetros, isNull);
        expect(d.historico, isEmpty);
        expect(d.numeroProtocolo, isNull);
        expect(d.enderecoFormatado, isNull);
        expect(d.criadoEm, DateTime.utc(2026, 11, 20, 10));
        expect(d.distanciaMetros, closeTo(11, 2));
      },
    );

    test('truncado true devolve os itens recebidos', () async {
      final a = _Ambiente(
        (_) => jsonResposta({
          'itens': [_item()],
          'truncado': true,
        }),
      );
      expect(
        await a.repositorio.demandasProximas(centro: _centro),
        hasLength(1),
      );
    });

    test('item com tipo errado vira respostaInvalida', () async {
      final a = _Ambiente(
        (_) => jsonResposta({
          'itens': [_item(id: '42')],
          'truncado': false,
        }),
      );
      final falha = await capturarFalha(
        () => a.repositorio.demandasProximas(centro: _centro),
      );
      expect(falha.message, kFalhaRespostaInvalidaMensagem);
    });

    test('corpo sem itens vira respostaInvalida', () async {
      final a = _Ambiente((_) => jsonResposta({'truncado': false}));
      final falha = await capturarFalha(
        () => a.repositorio.demandasProximas(centro: _centro),
      );
      expect(falha.message, kFalhaRespostaInvalidaMensagem);
    });
  });

  group('demandaDetalhe', () {
    Map<String, Object?> detalhe({String status = 'EM_ANDAMENTO'}) => {
      ..._item(id: 42, status: status),
      'numeroProtocolo': '2026/12345',
      'encerradoEm': '2026-11-22T08:00:00Z',
      'historico': [
        {'status': 'ABERTA', 'em': '2026-11-20T10:00:00Z'},
        {'status': 'FUTURO', 'em': '2026-11-20T11:00:00Z'},
        {'status': 'EM_ANDAMENTO', 'em': '2026-11-21T10:00:00Z'},
      ],
    };

    test('faz GET /demandas/42 e mapeia o detalhe', () async {
      final a = _Ambiente((_) => jsonResposta(detalhe()));

      final d = await a.repositorio.demandaDetalhe('42');

      expect(a.dados.single.url.path, '/demandas/42');
      expect(d.id, '42');
      expect(d.status, StatusDemanda.emAndamento);
      expect(d.numeroProtocolo, '2026/12345');
      expect(d.encerradoEm, DateTime.utc(2026, 11, 22, 8));
      expect(d.historico.map((m) => m.statusNovo), [
        StatusDemanda.aberta,
        StatusDemanda.emAndamento,
      ]);
      expect(d.historico.first.statusAnterior, isNull);
      expect(d.historico.last.statusAnterior, StatusDemanda.aberta);
    });

    test('numeroProtocolo e encerradoEm ausentes sao nulos', () async {
      final corpo = detalhe()
        ..remove('numeroProtocolo')
        ..remove('encerradoEm');
      final a = _Ambiente((_) => jsonResposta(corpo));
      final d = await a.repositorio.demandaDetalhe('42');
      expect(d.numeroProtocolo, isNull);
      expect(d.encerradoEm, isNull);
    });

    test('status atual desconhecido vira null sem falha', () async {
      final a = _Ambiente((_) => jsonResposta(detalhe(status: 'NOVO')));
      expect((await a.repositorio.demandaDetalhe('42')).status, isNull);
    });

    test('historico ausente vira respostaInvalida', () async {
      final corpo = detalhe()..remove('historico');
      final a = _Ambiente((_) => jsonResposta(corpo));
      final falha = await capturarFalha(
        () => a.repositorio.demandaDetalhe('42'),
      );
      expect(falha.message, kFalhaRespostaInvalidaMensagem);
    });

    test('404 vira naoEncontrado', () async {
      final a = _Ambiente((_) => erroResposta(404, 'RECURSO_NAO_ENCONTRADO'));
      final falha = await capturarFalha(
        () => a.repositorio.demandaDetalhe('42'),
      );
      expect(falha.ehNaoEncontrado, isTrue);
    });

    for (final id in [
      '0',
      '01',
      'abc',
      '1/../x',
      '',
      '1?a=b',
      '12345678901234567890',
    ]) {
      test('id invalido "$id" falha sem requisicao', () async {
        final a = _Ambiente((_) => jsonResposta(detalhe()));
        final falha = await capturarFalha(
          () => a.repositorio.demandaDetalhe(id),
        );
        expect(falha.ehNaoEncontrado, isTrue);
        expect(a.dados, isEmpty);
      });
    }
  });

  group('mapeamento de erros e rede', () {
    final chamadas = <String, Future<Object?> Function(HttpReparaRepository)>{
      'categorias': (r) => r.categorias(),
      'demandasProximas': (r) => r.demandasProximas(centro: _centro),
      'demandaDetalhe': (r) => r.demandaDetalhe('42'),
    };

    for (final entrada in chamadas.entries) {
      final nome = entrada.key;
      final chamar = entrada.value;

      test('$nome: 400 vira requisicaoInvalida', () async {
        final a = _Ambiente((_) => erroResposta(400, 'VALIDACAO_FALHOU'));
        final falha = await capturarFalha(() => chamar(a.repositorio));
        expect(
          falha.toString(),
          startsWith('ReparaFailure.requisicaoInvalida'),
        );
      });

      test('$nome: 429 vira limiteExcedido com Retry-After', () async {
        final a = _Ambiente(
          (_) => http.Response(
            '{"statusCode":429,"internalCode":"LIMITE_EXCEDIDO"}',
            429,
            headers: {'retry-after': '7', 'content-type': 'application/json'},
          ),
        );
        final falha = await capturarFalha(() => chamar(a.repositorio));
        expect(falha.toString(), contains('limiteExcedido'));
        expect(falha.toString(), contains('7s'));
      });

      test('$nome: 500 vira servidor', () async {
        final a = _Ambiente((_) => erroResposta(500, 'ERRO_INTERNO'));
        final falha = await capturarFalha(() => chamar(a.repositorio));
        expect(falha.toString(), startsWith('ReparaFailure.servidor'));
      });

      test('$nome: 503 vira servicoIndisponivel sem renovar sessao', () async {
        final a = _Ambiente((_) => erroResposta(503, 'SERVICO_INDISPONIVEL'));
        final falha = await capturarFalha(() => chamar(a.repositorio));
        expect(
          falha.toString(),
          startsWith('ReparaFailure.servicoIndisponivel'),
        );
        expect(a.backend.refreshes, 0);
      });

      test('$nome: erro de conexao vira semConexao sem vazar dados', () async {
        final a = _Ambiente((p) => throw http.ClientException('falhou', p.url));
        final falha = await capturarFalha(() => chamar(a.repositorio));
        expect(falha.toString(), startsWith('ReparaFailure.semConexao'));
        expect(falha.toString(), isNot(contains('minLat')));
        expect(falha.toString(), isNot(contains('example')));
      });

      test('$nome: SocketException vira semConexao', () async {
        final a = _Ambiente((_) => throw const SocketException('x'));
        final falha = await capturarFalha(() => chamar(a.repositorio));
        expect(falha.toString(), startsWith('ReparaFailure.semConexao'));
      });

      test('$nome: timeout vira tempoEsgotado', () async {
        final a = _Ambiente((_) => Completer<http.Response>().future);
        final falha = await capturarFalha(() => chamar(a.repositorio));
        expect(falha.toString(), startsWith('ReparaFailure.tempoEsgotado'));
      });
    }
  });

  group('lado de escrita ainda nao implementado', () {
    test('demandasSemelhantes devolve [] sem requisicao', () async {
      final a = _Ambiente((_) => jsonResposta(<Object>[]));
      expect(await a.repositorio.demandasSemelhantes(_rascunho()), isEmpty);
      expect(a.dados, isEmpty);
    });

    test(
      'registrarOcorrencia com rascunho incompleto falha sem requisicao',
      () async {
        final a = _Ambiente((_) => jsonResposta(<Object>[]));
        final falha = await capturarFalha(
          () => a.repositorio.registrarOcorrencia(
            _rascunho(),
            chaveIdempotencia: 'chave-teste',
          ),
        );
        expect(falha.toString(), startsWith('ReparaFailure.envioFalhou'));
        expect(a.dados, isEmpty);
      },
    );
  });
}

/// Mensagem fixa de `kFalhaRespostaInvalida` (texto do app).
const String kFalhaRespostaInvalidaMensagem =
    'Recebemos uma resposta inesperada. Tente novamente.';
