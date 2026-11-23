import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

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
import 'package:repara/features/demands/domain/entities/status_ocorrencia.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/report/domain/origem_localizacao.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';

import '../../../../core/session/session_test_support.dart';

const _categoria = Categoria(id: 7, codigo: 'BURACO', nome: 'Buraco');
const _local = Coordenada(latitude: -23.5495, longitude: -46.6335);
const _gps = Coordenada(latitude: -23.5499, longitude: -46.6339);
const _chave = 'chave-de-teste_01';
const _codigo = '7K2MQ9XT';
final _agora = DateTime.utc(2026, 11, 22, 12);

Uint8List _jpeg([int extra = 4]) =>
    Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, ...List.filled(extra, 1)]);

Uint8List _png() =>
    Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 9, 9]);

NovaOcorrenciaDraft _draft({
  Categoria? categoria = _categoria,
  String descricao = 'Buraco fundo na calçada',
  Coordenada? localizacao = _local,
  double? precisaoGps = 12.5,
  OrigemLocalizacao origem = OrigemLocalizacao.gps,
  Coordenada? localizacaoGps,
  List<Uint8List>? fotos,
}) => NovaOcorrenciaDraft(
  categoria: categoria,
  descricao: descricao,
  localizacao: localizacao,
  precisaoGps: precisaoGps,
  origemLocalizacao: origem,
  localizacaoGps: localizacaoGps,
  fotos: fotos ?? [_jpeg()],
  criadoEm: _agora,
);

typedef _Parte = ({String nome, String? arquivo, Uint8List bytes});

/// Lê as partes de um corpo `multipart/form-data` (separador do cabeçalho).
List<_Parte> _partes(http.Request pedido) {
  final tipo = pedido.headers['content-type']!;
  final match = RegExp('boundary=([^;]+)').firstMatch(tipo)!;
  final separador = latin1.encode('--${match.group(1)}');
  final corpo = pedido.bodyBytes;
  final inicios = <int>[];
  for (var i = 0; i + separador.length <= corpo.length; i++) {
    var igual = true;
    for (var j = 0; j < separador.length; j++) {
      if (corpo[i + j] != separador[j]) {
        igual = false;
        break;
      }
    }
    if (igual) inicios.add(i);
  }
  final partes = <_Parte>[];
  for (var k = 0; k + 1 < inicios.length; k++) {
    // Pula o separador e o CRLF; o conteúdo termina antes do CRLF final.
    final trecho = corpo.sublist(
      inicios[k] + separador.length + 2,
      inicios[k + 1] - 2,
    );
    final fimCabecalho = _indice(trecho, latin1.encode('\r\n\r\n'));
    final cabecalho = utf8.decode(trecho.sublist(0, fimCabecalho));
    final nome = RegExp('name="([^"]*)"').firstMatch(cabecalho)!.group(1)!;
    final arquivo = RegExp('filename="([^"]*)"')
        .firstMatch(cabecalho)
        ?.group(1);
    partes.add((
      nome: nome,
      arquivo: arquivo,
      bytes: Uint8List.fromList(trecho.sublist(fimCabecalho + 4)),
    ));
  }
  return partes;
}

int _indice(List<int> dados, List<int> alvo) {
  for (var i = 0; i + alvo.length <= dados.length; i++) {
    var igual = true;
    for (var j = 0; j < alvo.length; j++) {
      if (dados[i + j] != alvo[j]) {
        igual = false;
        break;
      }
    }
    if (igual) return i;
  }
  throw StateError('alvo não encontrado');
}

Map<String, String> _campos(http.Request pedido) => {
  for (final p in _partes(pedido))
    if (p.arquivo == null) p.nome: utf8.decode(p.bytes),
};

List<_Parte> _arquivos(http.Request pedido) => [
  for (final p in _partes(pedido))
    if (p.arquivo != null) p,
];

http.Response _criada({
  Object? corpo,
  Map<String, String> headers = const {},
  int status = 201,
}) => http.Response(
  jsonEncode(corpo ?? {'status': 'RECEBIDA', 'codigoRastreio': _codigo}),
  status,
  headers: {'content-type': 'application/json', ...headers},
);

final class _Ambiente {
  _Ambiente(this.resposta) {
    backend = BackendDeTeste(() => _agora);
    final api = ApiClient(
      client: MockClient((pedido) async {
        if (pedido.url.path.startsWith('/session/')) {
          return backend.tratar(pedido);
        }
        pedidos.add(pedido);
        return resposta(pedido);
      }),
      config: ApiConfig(
        baseUrl: kBaseTeste,
        timeoutEnvio: const Duration(milliseconds: 300),
      ),
    );
    final sessao = SessionManager(
      api: api,
      store: InMemorySessionStore(),
      relogio: () => _agora,
    );
    repositorio = HttpReparaRepository(
      cliente: AuthenticatedClient(api: api, sessao: sessao),
    );
  }

  final FutureOr<http.Response> Function(http.Request) resposta;
  late final BackendDeTeste backend;
  late final HttpReparaRepository repositorio;
  final List<http.Request> pedidos = [];

  Future<ResultadoEnvio> enviar(
    NovaOcorrenciaDraft draft, {
    String chave = _chave,
    String? demandaExistenteId,
  }) => repositorio.registrarOcorrencia(
    draft,
    chaveIdempotencia: chave,
    demandaExistenteId: demandaExistenteId,
  );
}

void main() {
  group('requisição', () {
    test(
      'POST /ocorrencia multipart com bearer, chave e campos (GPS)',
      () async {
        final a = _Ambiente((_) => _criada());

        await a.enviar(_draft());

        final pedido = a.pedidos.single;
        expect(pedido.method, 'POST');
        expect(pedido.url.path, '/ocorrencia');
        expect(pedido.url.query, isEmpty);
        expect(
          pedido.headers['content-type'],
          startsWith('multipart/form-data'),
        );
        expect(pedido.headers['authorization'], startsWith('Bearer '));
        expect(pedido.headers['idempotency-key'], _chave);
        expect(_campos(pedido), {
          'categoriaId': '7',
          'latitude': '-23.5495',
          'longitude': '-46.6335',
          'descricao': 'Buraco fundo na calçada',
          'precisaoGps': '12.5',
          'origemLocalizacao': 'GPS',
        });
      },
    );

    test(
      'descricao vai sem trim e nunca vão demandaExistenteId nem usuarioId',
      () async {
        final a = _Ambiente((_) => _criada());
        const texto = '  linha 1\nlinha 2 \u{1F6A7}  ';

        await a.enviar(_draft(descricao: texto), demandaExistenteId: '99');

        final campos = _campos(a.pedidos.single);
        expect(campos['descricao'], texto);
        expect(campos.keys, isNot(contains('demandaExistenteId')));
        expect(campos.keys, isNot(contains('usuarioId')));
        expect(a.pedidos.single.url.queryParameters, isEmpty);
      },
    );

    test('pino ajustado envia PIN_AJUSTADO e o par do GPS', () async {
      final a = _Ambiente((_) => _criada());

      await a.enviar(
        _draft(origem: OrigemLocalizacao.ajustada, localizacaoGps: _gps),
      );

      final campos = _campos(a.pedidos.single);
      expect(campos['origemLocalizacao'], 'PIN_AJUSTADO');
      expect(campos['latitudeGps'], '-23.5499');
      expect(campos['longitudeGps'], '-46.6339');
      expect(campos['latitude'], '-23.5495');
    });

    test('origem GPS não envia o par do GPS mesmo se ele existir', () async {
      final a = _Ambiente((_) => _criada());

      await a.enviar(_draft(localizacaoGps: _gps));

      final campos = _campos(a.pedidos.single);
      expect(campos['origemLocalizacao'], 'GPS');
      expect(campos.keys, isNot(contains('latitudeGps')));
      expect(campos.keys, isNot(contains('longitudeGps')));
    });

    test('pino ajustado sem o par do GPS falha sem requisição', () async {
      final a = _Ambiente((_) => _criada());

      final falha = await capturarFalha(
        () => a.enviar(_draft(origem: OrigemLocalizacao.ajustada)),
      );

      expect(falha.toString(), startsWith('ReparaFailure.envioFalhou'));
      expect(a.pedidos, isEmpty);
    });

    for (final precisao in <double?>[null, -1, 10000.5, double.nan]) {
      test('precisaoGps $precisao não é enviada', () async {
        final a = _Ambiente((_) => _criada());
        await a.enviar(_draft(precisaoGps: precisao));
        expect(_campos(a.pedidos.single).keys, isNot(contains('precisaoGps')));
      });
    }

    test('precisaoGps nos limites 0 e 10000 é enviada', () async {
      final a = _Ambiente((_) => _criada());
      await a.enviar(_draft(precisaoGps: 0));
      await a.enviar(_draft(precisaoGps: 10000));
      expect(_campos(a.pedidos[0])['precisaoGps'], '0.0');
      expect(_campos(a.pedidos[1])['precisaoGps'], '10000.0');
    });

    test('uma parte fotos por foto, com os bytes e nome neutro', () async {
      final a = _Ambiente((_) => _criada());
      final fotos = [_jpeg(), _png(), _jpeg(9)];

      await a.enviar(_draft(fotos: fotos));

      final arquivos = _arquivos(a.pedidos.single);
      expect(arquivos.map((p) => p.nome), ['fotos', 'fotos', 'fotos']);
      expect(arquivos.map((p) => p.arquivo), [
        'foto1.jpg',
        'foto2.png',
        'foto3.jpg',
      ]);
      for (var i = 0; i < fotos.length; i++) {
        expect(arquivos[i].bytes, fotos[i]);
      }
    });

    test('cinco fotos são aceitas', () async {
      final a = _Ambiente((_) => _criada());
      await a.enviar(_draft(fotos: List.generate(5, (_) => _jpeg())));
      expect(_arquivos(a.pedidos.single), hasLength(5));
    });
  });

  group('validação local (sem requisição)', () {
    Future<void> falhaSemPedido(
      NovaOcorrenciaDraft draft,
      String inicio, {
      String chave = _chave,
    }) async {
      final a = _Ambiente((_) => _criada());
      final falha = await capturarFalha(() => a.enviar(draft, chave: chave));
      expect(falha.toString(), startsWith(inicio));
      expect(a.pedidos, isEmpty);
    }

    test(
      'sem categoria',
      () =>
          falhaSemPedido(_draft(categoria: null), 'ReparaFailure.envioFalhou'),
    );
    test(
      'sem localização',
      () => falhaSemPedido(
        _draft(localizacao: null),
        'ReparaFailure.envioFalhou',
      ),
    );
    test(
      'coordenada fora da faixa',
      () => falhaSemPedido(
        _draft(localizacao: const Coordenada(latitude: 91, longitude: 0)),
        'ReparaFailure.envioFalhou',
      ),
    );
    test(
      'descrição em branco',
      () =>
          falhaSemPedido(_draft(descricao: '   '), 'ReparaFailure.envioFalhou'),
    );
    test(
      'descrição acima de 2000',
      () => falhaSemPedido(
        _draft(descricao: 'a' * 2001),
        'ReparaFailure.envioFalhou',
      ),
    );
    test(
      'nenhuma foto',
      () =>
          falhaSemPedido(_draft(fotos: const []), 'ReparaFailure.envioFalhou'),
    );
    test(
      'seis fotos',
      () => falhaSemPedido(
        _draft(fotos: List.generate(6, (_) => _jpeg())),
        'ReparaFailure.envioFalhou',
      ),
    );
    test(
      'foto que não é JPEG nem PNG',
      () => falhaSemPedido(
        _draft(
          fotos: [
            Uint8List.fromList([1, 2, 3, 4]),
          ],
        ),
        'ReparaFailure.fotoInvalida',
      ),
    );
    test(
      'foto vazia',
      () => falhaSemPedido(
        _draft(fotos: [Uint8List(0)]),
        'ReparaFailure.fotoInvalida',
      ),
    );
    test(
      'foto acima de 10 MiB',
      () => falhaSemPedido(
        _draft(fotos: [_jpeg(10 * 1024 * 1024)]),
        'ReparaFailure.fotoInvalida',
      ),
    );
    test(
      'total acima de 45 MiB',
      () => falhaSemPedido(
        _draft(fotos: List.generate(5, (_) => _jpeg(9 * 1024 * 1024 + 800000))),
        'ReparaFailure.fotoInvalida',
      ),
    );
    test(
      'chave de idempotência inválida',
      () => falhaSemPedido(
        _draft(),
        'ReparaFailure.envioFalhou',
        chave: 'chave com espaço',
      ),
    );
    test(
      'chave de idempotência vazia',
      () => falhaSemPedido(_draft(), 'ReparaFailure.envioFalhou', chave: ''),
    );
    test(
      'chave de idempotência com 65 caracteres',
      () => falhaSemPedido(
        _draft(),
        'ReparaFailure.envioFalhou',
        chave: 'a' * 65,
      ),
    );
  });

  group('resposta 201', () {
    test('mapeia status e código canônico', () async {
      final a = _Ambiente(
        (_) => _criada(
          corpo: {'status': 'NOVA_DEMANDA', 'codigoRastreio': _codigo},
        ),
      );

      final r = await a.enviar(_draft());

      expect(r.codigoRastreio, _codigo);
      expect(r.statusOcorrencia, StatusOcorrencia.novaDemanda);
      expect(r.registradoEm, _agora);
      expect(r.demandaId, isNull);
      expect(r.relatosTotais, isNull);
      expect(r.somadoAExistente, isNull);
    });

    test('replay (Idempotency-Replayed) conta como sucesso', () async {
      final a = _Ambiente(
        (_) => _criada(
          corpo: {'status': 'PROCESSANDO', 'codigoRastreio': _codigo},
          headers: {'idempotency-replayed': 'true'},
        ),
      );

      final r = await a.enviar(_draft());

      expect(r.codigoRastreio, _codigo);
      expect(r.statusOcorrencia, StatusOcorrencia.processando);
    });

    test('status desconhecido é tolerado', () async {
      final a = _Ambiente(
        (_) =>
            _criada(corpo: {'status': 'ARQUIVADA', 'codigoRastreio': _codigo}),
      );
      expect(
        (await a.enviar(_draft())).statusOcorrencia,
        StatusOcorrencia.desconhecido,
      );
    });

    final invalidos = <String, Object?>{
      'corpo que não é objeto': [1, 2],
      'sem codigoRastreio': {'status': 'RECEBIDA'},
      'sem status': {'codigoRastreio': _codigo},
      'status que não é texto': {'status': 1, 'codigoRastreio': _codigo},
      'status vazio': {'status': '', 'codigoRastreio': _codigo},
      'codigo que não é texto': {
        'status': 'RECEBIDA',
        'codigoRastreio': 12345678,
      },
      'codigo em minúsculas': {
        'status': 'RECEBIDA',
        'codigoRastreio': _codigo.toLowerCase(),
      },
      'codigo com prefixo de exibição': {
        'status': 'RECEBIDA',
        'codigoRastreio': 'RPR-7K2M-Q9XT',
      },
      'codigo com 9 caracteres': {
        'status': 'RECEBIDA',
        'codigoRastreio': '${_codigo}A',
      },
      'codigo com letra fora do alfabeto': {
        'status': 'RECEBIDA',
        'codigoRastreio': '7K2MQ9XI',
      },
      'codigo com espaços': {
        'status': 'RECEBIDA',
        'codigoRastreio': ' $_codigo',
      },
    };
    for (final entrada in invalidos.entries) {
      test('${entrada.key} vira respostaInvalida', () async {
        final a = _Ambiente((_) => _criada(corpo: entrada.value));
        final falha = await capturarFalha(() => a.enviar(_draft()));
        expect(falha.toString(), startsWith('ReparaFailure.respostaInvalida'));
        expect(falha.toString(), isNot(contains('7K2M')));
      });
    }

    test('corpo vazio vira respostaInvalida', () async {
      final a = _Ambiente((_) => http.Response('', 201));
      final falha = await capturarFalha(() => a.enviar(_draft()));
      expect(falha.toString(), startsWith('ReparaFailure.respostaInvalida'));
    });

    test('2xx diferente de 201 vira respostaInvalida', () async {
      final a = _Ambiente((_) => _criada(status: 200));
      final falha = await capturarFalha(() => a.enviar(_draft()));
      expect(falha.toString(), startsWith('ReparaFailure.respostaInvalida'));
    });

    test('JSON malformado vira respostaInvalida', () async {
      final a = _Ambiente((_) => http.Response('{nao', 201));
      final falha = await capturarFalha(() => a.enviar(_draft()));
      expect(falha.toString(), startsWith('ReparaFailure.respostaInvalida'));
    });
  });

  group('erros do envio', () {
    Future<String> erro(http.Response resposta) async {
      final a = _Ambiente((_) => resposta);
      final falha = await capturarFalha(() => a.enviar(_draft()));
      // Uma única requisição: nenhuma nova tentativa automática.
      expect(a.pedidos, hasLength(1));
      return falha.toString();
    }

    test('400 VALIDACAO_FALHOU vira requisicaoInvalida', () async {
      expect(
        await erro(erroResposta(400, 'VALIDACAO_FALHOU')),
        startsWith('ReparaFailure.requisicaoInvalida'),
      );
    });

    for (final codigo in ['IMAGEM_INVALIDA', 'TIPO_IMAGEM_NAO_SUPORTADO']) {
      test('400 $codigo vira fotoInvalida', () async {
        expect(
          await erro(erroResposta(400, codigo)),
          startsWith('ReparaFailure.fotoInvalida'),
        );
      });
    }

    test('404 de categoria vira naoEncontrado com texto de envio', () async {
      final texto = await erro(erroResposta(404, 'RECURSO_NAO_ENCONTRADO'));
      expect(texto, startsWith('ReparaFailure.naoEncontrado'));
      expect(texto, contains('Categoria indisponível'));
    });

    test('409 CONFLITO vira conflito', () async {
      final texto = await erro(erroResposta(409, 'CONFLITO'));
      expect(texto, startsWith('ReparaFailure.conflito'));
      expect(texto, contains('envio anterior'));
    });

    test('413 ARQUIVO_MUITO_GRANDE vira fotoInvalida', () async {
      expect(
        await erro(erroResposta(413, 'ARQUIVO_MUITO_GRANDE')),
        startsWith('ReparaFailure.fotoInvalida'),
      );
    });

    test('415 vira requisicaoInvalida', () async {
      expect(
        await erro(erroResposta(415, 'TIPO_MIDIA_NAO_SUPORTADO')),
        startsWith('ReparaFailure.requisicaoInvalida'),
      );
    });

    test('422 LOCALIZACAO_DESLOCADA vira localizacaoDeslocada', () async {
      expect(
        await erro(erroResposta(422, 'LOCALIZACAO_DESLOCADA')),
        startsWith('ReparaFailure.localizacaoDeslocada'),
      );
    });

    test('429 vira limiteExcedido com o Retry-After', () async {
      final texto = await erro(
        http.Response(
          '{"statusCode":429,"internalCode":"LIMITE_EXCEDIDO"}',
          429,
          headers: {'retry-after': '11', 'content-type': 'application/json'},
        ),
      );
      expect(texto, startsWith('ReparaFailure.limiteExcedido'));
      expect(texto, contains('11s'));
    });

    test('503 vira servicoIndisponivel e não renova a sessão', () async {
      final a = _Ambiente((_) => erroResposta(503, 'SERVICO_INDISPONIVEL'));
      final falha = await capturarFalha(() => a.enviar(_draft()));
      expect(falha.toString(), startsWith('ReparaFailure.servicoIndisponivel'));
      expect(a.pedidos, hasLength(1));
      expect(a.backend.refreshes, 0);
    });

    test('500 vira servidor', () async {
      expect(
        await erro(erroResposta(500, 'ERRO_INTERNO')),
        startsWith('ReparaFailure.servidor'),
      );
    });

    test('timeout vira tempoEsgotado', () async {
      final a = _Ambiente((_) => Completer<http.Response>().future);
      final falha = await capturarFalha(() => a.enviar(_draft()));
      expect(falha.toString(), startsWith('ReparaFailure.tempoEsgotado'));
      expect(a.pedidos, hasLength(1));
    });

    test('erro de conexão vira semConexao sem vazar dados', () async {
      final a = _Ambiente((p) => throw http.ClientException('falhou', p.url));
      final falha = await capturarFalha(() => a.enviar(_draft()));
      expect(falha.toString(), startsWith('ReparaFailure.semConexao'));
      expect(falha.toString(), isNot(contains('example')));
      expect(falha.toString(), isNot(contains('ocorrencia')));
    });

    test(
      'nenhuma falha carrega caminho, coordenada, chave ou descrição',
      () async {
        const sensiveis = [
          '-23.5495',
          '-46.6335',
          '-23.5499',
          'Buraco fundo',
          _chave,
          'foto1',
          'Bearer',
        ];
        final respostas = <http.Response>[
          erroResposta(400, 'VALIDACAO_FALHOU'),
          erroResposta(404, 'RECURSO_NAO_ENCONTRADO'),
          erroResposta(409, 'CONFLITO'),
          erroResposta(413, 'ARQUIVO_MUITO_GRANDE'),
          erroResposta(422, 'LOCALIZACAO_DESLOCADA'),
          erroResposta(503, 'SERVICO_INDISPONIVEL'),
          _criada(corpo: {'status': 1}),
        ];
        for (final resposta in respostas) {
          final a = _Ambiente((_) => resposta);
          final falha = await capturarFalha(
            () => a.enviar(
              _draft(origem: OrigemLocalizacao.ajustada, localizacaoGps: _gps),
            ),
          );
          for (final s in sensiveis) {
            expect(falha.toString(), isNot(contains(s)));
          }
        }
      },
    );
  });

  group('401 e chave de idempotência', () {
    test('um 401 renova a sessão e repete UMA vez com a mesma chave', () async {
      // O servidor rejeita a primeira tentativa; a sessão é renovada e a
      // repetição (token novo) é aceita.
      var primeira = true;
      final a = _Ambiente((_) {
        if (primeira) {
          primeira = false;
          return erroResposta(401, 'NAO_AUTENTICADO');
        }
        return _criada();
      });

      final r = await a.enviar(_draft());

      expect(r.codigoRastreio, _codigo);
      expect(a.backend.refreshes, 1);
      expect(a.pedidos, hasLength(2));
      expect(a.pedidos[0].headers['idempotency-key'], _chave);
      expect(a.pedidos[1].headers['idempotency-key'], _chave);
      expect(
        a.pedidos[1].headers['authorization'],
        isNot(a.pedidos[0].headers['authorization']),
      );
      // A requisição é remontada por inteiro: mesmos campos e a mesma foto.
      expect(_campos(a.pedidos[1]), _campos(a.pedidos[0]));
      expect(_arquivos(a.pedidos[1]).single.bytes, _jpeg());
    });

    test('um segundo 401 vira sessaoInvalida, sem laço', () async {
      final a = _Ambiente((_) => erroResposta(401, 'NAO_AUTENTICADO'));

      final falha = await capturarFalha(() => a.enviar(_draft()));

      expect(falha.toString(), startsWith('ReparaFailure.sessaoInvalida'));
      expect(a.pedidos, hasLength(2));
      expect(a.backend.refreshes, 1);
    });
  });
}
