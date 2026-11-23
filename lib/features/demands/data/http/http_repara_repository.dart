import 'dart:math' as math;
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:repara/core/api/falha_de_api.dart';
import 'package:repara/core/formatting/codigo_protocolo.dart';
import 'package:repara/core/session/authenticated_client.dart';
import 'package:repara/features/demands/data/api/demandas_dto.dart';
import 'package:repara/features/demands/data/api/ocorrencia_dto.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_detalhe.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/demanda_semelhante.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/demands/domain/repositories/repara_repository.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/report/domain/origem_localizacao.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';
import 'package:repara/features/report/domain/validacao_foto.dart';
import 'package:repara/features/tracking/domain/acompanhamento_demanda.dart';
import 'package:repara/features/tracking/domain/ocorrencia_resumo.dart';

/// Metros por grau de latitude (aproximação esférica).
const double _metrosPorGrau = 111320;

/// Maior lado do bbox aceito pelo servidor é 0,5 grau (config do servidor,
/// padrão). Metade para cada lado do centro, com folga: 0,24995 por lado (lado
/// de 0,4999) para o erro de ponto flutuante de `max - min` nunca passar de 0,5.
const double _maxMeiaExtensaoGraus = 0.24995;

/// Só dígitos, sem zero à esquerda, até 19 (`[1-9][0-9]{0,18}`).
final RegExp _idDemanda = RegExp(r'^[1-9][0-9]{0,18}$');

/// `Idempotency-Key` aceita pelo servidor: `[A-Za-z0-9_-]{1,64}`.
final RegExp _chaveValida = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

/// Itens por página de `GET /me/ocorrencias` (padrão do servidor; faixa 1..50).
const int _tamanhoPaginaMeusRegistros = 20;

/// Faixa válida de `precisaoGps` (metros); fora dela o campo não vai.
const double _precisaoMaxMetros = 10000;

const ReparaFailure _envioInvalido = ReparaFailure.envioFalhou(
  message: 'Não foi possível montar o envio. Revise os dados e tente de novo.',
);

const ReparaFailure _fotoRecusada = ReparaFailure.fotoInvalida(
  message: 'Uma das fotos não pôde ser usada. Use JPEG ou PNG menor.',
);

const ReparaFailure _demandaIndisponivel = ReparaFailure.naoEncontrado(
  message: 'Esta demanda não está mais disponível.',
);

/// Repositório real (HTTP): leituras (categorias, demandas por bbox, detalhe),
/// envio (`POST /ocorrencia`), consulta por código e "Meus registros".
///
/// Coordenadas e URLs nunca vão a log nem a mensagens de erro.
final class HttpReparaRepository implements ReparaRepository {
  HttpReparaRepository({required this._cliente});

  final AuthenticatedClient _cliente;

  @override
  Future<List<Categoria>> categorias() async {
    final resposta = await _cliente.get(
      '/categorias',
      contexto: ContextoFalha.leitura,
    );
    return categoriasDeJson(resposta.json);
  }

  @override
  Future<List<DemandaProxima>> demandasProximas({
    required Coordenada centro,
    double raioMetros = 2000,
  }) async {
    final resposta = await _cliente.get(
      '/demandas',
      query: _bbox(centro, raioMetros),
      contexto: ContextoFalha.leitura,
    );
    final demandas = demandasProximasDeJson(resposta.json, centro: centro);
    demandas.sort((a, b) => a.distanciaMetros.compareTo(b.distanciaMetros));
    return demandas;
  }

  @override
  Future<DemandaDetalhe> demandaDetalhe(String id) async {
    // Valida antes de montar o path: um id fora do padrão nunca chega à URL.
    if (!_idDemanda.hasMatch(id)) throw _demandaIndisponivel;
    final resposta = await _cliente.get(
      '/demandas/$id',
      contexto: ContextoFalha.leitura,
    );
    return demandaDetalheDeJson(resposta.json);
  }

  /// Não existe endpoint de semelhantes antes do envio (BC): sem requisição.
  @override
  Future<List<DemandaSemelhante>> demandasSemelhantes(
    NovaOcorrenciaDraft draft,
  ) async => const <DemandaSemelhante>[];

  @override
  Future<ResultadoEnvio> registrarOcorrencia(
    NovaOcorrenciaDraft draft, {
    required String chaveIdempotencia,
    String? demandaExistenteId,
  }) async {
    // `demandaExistenteId` nunca vai ao servidor: não existe no contrato.
    final campos = _camposDoEnvio(draft);
    final fotos = _fotosDoEnvio(draft.fotos);
    if (!_chaveValida.hasMatch(chaveIdempotencia)) throw _envioInvalido;
    final resposta = await _cliente.enviar(
      (abortar) {
        final requisicao =
            http.AbortableMultipartRequest(
                'POST',
                _cliente.uri('/ocorrencia'),
                abortTrigger: abortar,
              )
              ..followRedirects = false
              ..headers['accept'] = 'application/json'
              ..headers['idempotency-key'] = chaveIdempotencia
              ..fields.addAll(campos);
        for (var i = 0; i < fotos.length; i++) {
          // Nome neutro: nunca o caminho ou o nome do arquivo local. O servidor
          // decide o formato pelos magic bytes, não pelo nome nem pelo tipo.
          requisicao.files.add(
            http.MultipartFile.fromBytes(
              'fotos',
              fotos[i].bytes,
              filename: 'foto${i + 1}.${fotos[i].extensao}',
            ),
          );
        }
        return requisicao;
      },
      contexto: ContextoFalha.envio,
      rotaPublica: false,
    );
    if (resposta.status != 201) throw kFalhaRespostaInvalida;
    return resultadoEnvioDeJson(resposta.json, registradoEm: draft.criadoEm);
  }

  /// Campos de texto do formulário, já validados. Falha antes de qualquer
  /// requisição quando o rascunho não pode virar um envio aceitável.
  static Map<String, String> _camposDoEnvio(NovaOcorrenciaDraft draft) {
    final categoria = draft.categoria;
    final local = draft.localizacao;
    if (categoria == null ||
        local == null ||
        draft.descricao.trim().isEmpty ||
        draft.descricao.length > limiteDescricaoCaracteres ||
        !_coordenadaValida(local)) {
      throw _envioInvalido;
    }
    final campos = <String, String>{
      'categoriaId': categoria.id.toString(),
      'latitude': local.latitude.toString(),
      'longitude': local.longitude.toString(),
      // Sem trim: o servidor guarda o texto como veio.
      'descricao': draft.descricao,
    };
    final precisao = draft.precisaoGps;
    if (precisao != null &&
        precisao.isFinite &&
        precisao >= 0 &&
        precisao <= _precisaoMaxMetros) {
      campos['precisaoGps'] = precisao.toString();
    }
    final gps = draft.localizacaoGps;
    if (draft.origemLocalizacao == OrigemLocalizacao.ajustada) {
      // PIN_AJUSTADO exige o par do GPS (400 no servidor).
      if (gps == null || !_coordenadaValida(gps)) throw _envioInvalido;
      campos['origemLocalizacao'] = 'PIN_AJUSTADO';
      campos['latitudeGps'] = gps.latitude.toString();
      campos['longitudeGps'] = gps.longitude.toString();
    } else {
      campos['origemLocalizacao'] = 'GPS';
    }
    return campos;
  }

  /// Revalida as fotos no momento do envio (JPEG ou PNG pelos magic bytes,
  /// tamanhos e quantidade); a requisição só é montada se todas passam.
  static List<({Uint8List bytes, String extensao})> _fotosDoEnvio(
    List<Uint8List> fotos,
  ) {
    if (fotos.isEmpty || fotos.length > maxFotosPorOcorrencia) {
      throw _envioInvalido;
    }
    var total = 0;
    final validadas = <({Uint8List bytes, String extensao})>[];
    for (final bytes in fotos) {
      final formato = detectarFormatoFoto(bytes);
      if (formato == null || bytes.length > maxBytesPorFoto) {
        throw _fotoRecusada;
      }
      total += bytes.length;
      validadas.add((
        bytes: bytes,
        extensao: formato == FormatoFoto.png ? 'png' : 'jpg',
      ));
    }
    if (total > maxBytesTotalFotos) throw _fotoRecusada;
    return validadas;
  }

  static bool _coordenadaValida(Coordenada c) =>
      c.latitude.isFinite &&
      c.longitude.isFinite &&
      c.latitude >= -90 &&
      c.latitude <= 90 &&
      c.longitude >= -180 &&
      c.longitude <= 180;

  @override
  Future<AcompanhamentoDemanda> acompanhamento(String codigo) async {
    // Forma canônica ou nada: um código malformado é "não encontrado" sem
    // requisição (resposta uniforme, ADR-004) e sem ecoar a entrada.
    final canonico = normalizarCodigo(codigo);
    if (canonico == null) throw kProtocoloNaoEncontrado;
    // O corpo vai como bytes (`jsonEncode` + utf8), então o `Content-Length` é
    // declarado; o servidor exige o cabeçalho e limita o corpo a 1024 bytes.
    final resposta = await _cliente.post(
      '/ocorrencia/consulta',
      corpo: {'codigo': canonico},
      contexto: ContextoFalha.consulta,
    );
    return acompanhamentoDeJson(resposta.json);
  }

  /// `GET /me/ocorrencias`. O cursor é opaco e vai sem alteração (a codificação
  /// da URL é do `Uri`); nunca é registrado em log.
  @override
  Future<PaginaOcorrencias> minhasOcorrencias({String? cursor}) async {
    final resposta = await _cliente.get(
      '/me/ocorrencias',
      query: {'limite': _tamanhoPaginaMeusRegistros, 'cursor': ?cursor},
      contexto: ContextoFalha.leitura,
    );
    return paginaOcorrenciasDeJson(resposta.json);
  }

  /// Bbox de ±[raioMetros] em torno de [centro], com cada lado limitado a 0,5
  /// grau e às faixas válidas de latitude e longitude. O status fica no padrão
  /// do servidor (ABERTA e EM_ANDAMENTO).
  static Map<String, Object> _bbox(Coordenada centro, double raioMetros) {
    final raio = raioMetros.isFinite && raioMetros > 0 ? raioMetros : 2000.0;
    final deltaLat = math.min(raio / _metrosPorGrau, _maxMeiaExtensaoGraus);
    final cosLat = math.max(
      math.cos(centro.latitude * math.pi / 180).abs(),
      0.01,
    );
    final deltaLng = math.min(
      raio / (_metrosPorGrau * cosLat),
      _maxMeiaExtensaoGraus,
    );
    return {
      'minLat': math.max(centro.latitude - deltaLat, -90.0),
      'minLng': math.max(centro.longitude - deltaLng, -180.0),
      'maxLat': math.min(centro.latitude + deltaLat, 90.0),
      'maxLng': math.min(centro.longitude + deltaLng, 180.0),
    };
  }

  @override
  String toString() => 'HttpReparaRepository(...)';
}
