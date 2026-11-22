import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'package:repara/core/config/app_config.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/map/domain/geocoding_source.dart';

/// Máximo de resultados pedidos e mostrados (a API aceita 1 a 10; padrão 5).
const int kGeocodingLimite = 5;

/// Máximo de caracteres do texto enviado (acima disso é cortado; a API
/// responde 400 para consultas longas demais, limite exato UNKNOWN).
const int kGeocodingTextoMaximo = 200;

/// Tamanho máximo do corpo lido (256 KB); acima disso a busca falha.
const int kGeocodingCorpoMaximo = 256 * 1024;

/// Tempo máximo de cada busca (pedido e leitura do corpo juntos).
const Duration kGeocodingTimeout = Duration(seconds: 8);

/// Casas decimais da proximidade enviada (3 = cerca de 100 m): o provedor só
/// precisa do bairro, não do ponto exato.
const int kGeocodingCasasDaProximidade = 3;

/// Busca de endereço e bairro pela geocodificação do MapTiler
/// (`GET https://api.maptiler.com/geocoding/{texto}.json`, verificado em
/// docs.maptiler.com/cloud/api/geocoding/).
///
/// É o ÚNICO ponto que conhece a URL e a chave da busca. A chave fica num
/// campo privado: não aparece em [toString], logs nem exceções.
///
/// Privacidade: cada busca envia ao MapTiler o texto digitado, a proximidade
/// (centro do mapa que a pessoa já vê, arredondado), o IP e a chave. Nada é
/// registrado em log nem guardado (sem histórico, sem cache).
///
/// Segurança: só HTTPS, redirecionamentos nunca são seguidos (a URL leva a
/// chave), timeout em cada pedido; qualquer falha vira um [GeocodingFailure]
/// sem URL, chave, texto ou coordenada.
final class MapTilerGeocodingSource implements GeocodingSource {
  MapTilerGeocodingSource(
    String chave, {
    http.Client? httpClient,
    this.timeout = kGeocodingTimeout,
  }) : _chave = chave,
       _cliente = httpClient ?? http.Client(),
       _fechaOCliente = httpClient == null;

  final String _chave;
  final http.Client _cliente;
  final bool _fechaOCliente;
  final Duration timeout;

  /// Fecha o cliente HTTP, se foi criado aqui.
  void close() {
    if (_fechaOCliente) _cliente.close();
  }

  @override
  String toString() => 'MapTilerGeocodingSource()';

  /// URL do pedido (a única montagem de URL da busca). Visível para testes.
  Uri montarUri(String texto, {Coordenada? proximidade}) {
    var consulta = texto.trim();
    // Corta por caracteres (runes), nunca no meio de um par substituto.
    if (consulta.runes.length > kGeocodingTextoMaximo) {
      consulta = String.fromCharCodes(
        consulta.runes.take(kGeocodingTextoMaximo),
      );
    }
    return Uri(
      scheme: 'https',
      host: 'api.maptiler.com',
      pathSegments: ['geocoding', '$consulta.json'],
      queryParameters: {
        'key': _chave,
        'language': 'pt',
        'country': 'br',
        'limit': '$kGeocodingLimite',
        'autocomplete': 'true',
        if (proximidade != null)
          'proximity':
              '${proximidade.longitude.toStringAsFixed(kGeocodingCasasDaProximidade)},'
              '${proximidade.latitude.toStringAsFixed(kGeocodingCasasDaProximidade)}',
      },
    );
  }

  @override
  Future<List<LugarEncontrado>> buscar(
    String texto, {
    Coordenada? proximidade,
  }) async {
    if (texto.trim().isEmpty) return const [];
    final ({int status, List<int> corpo}) resposta;
    try {
      final pedido = http.Request(
        'GET',
        montarUri(texto, proximidade: proximidade),
      )..followRedirects = false;
      // Um único prazo para o pedido e a leitura do corpo.
      resposta = await _enviarELer(pedido).timeout(timeout);
    } on GeocodingFailure {
      rethrow;
    } on Object {
      // Timeout, ClientException, SocketException...: a mensagem original pode
      // trazer a URL (com a chave) e o texto, então nada dela é repassado.
      throw const GeocodingSemRede();
    }
    return _interpretar(resposta.status, resposta.corpo);
  }

  /// Envia o pedido e lê o corpo com teto de [kGeocodingCorpoMaximo] bytes
  /// (acima disso, [GeocodingIndisponivel]). O corpo de uma resposta que não
  /// é 200 não é lido.
  Future<({int status, List<int> corpo})> _enviarELer(
    http.Request pedido,
  ) async {
    final enviada = await _cliente.send(pedido);
    if (enviada.statusCode != 200) {
      await enviada.stream.listen(null).cancel();
      return (status: enviada.statusCode, corpo: const <int>[]);
    }
    final tamanho = enviada.contentLength;
    if (tamanho != null && tamanho > kGeocodingCorpoMaximo) {
      await enviada.stream.listen(null).cancel();
      throw const GeocodingIndisponivel();
    }
    final corpo = BytesBuilder(copy: false);
    await for (final pedaco in enviada.stream) {
      corpo.add(pedaco);
      if (corpo.length > kGeocodingCorpoMaximo) {
        // Sair do `await for` cancela a assinatura do stream.
        throw const GeocodingIndisponivel();
      }
    }
    return (status: enviada.statusCode, corpo: corpo.takeBytes());
  }

  List<LugarEncontrado> _interpretar(int status, List<int> bytes) {
    if (status == 429) throw const GeocodingLimiteExcedido();
    if (status != 200) throw const GeocodingIndisponivel();
    try {
      final corpo = jsonDecode(utf8.decode(bytes));
      if (corpo is! Map<String, Object?>) {
        throw const GeocodingIndisponivel();
      }
      final features = corpo['features'];
      if (features is! List<Object?>) throw const GeocodingIndisponivel();
      return [for (final f in features) ?_lugarDe(f)]
          .take(kGeocodingLimite)
          .toList(growable: false);
    } on GeocodingFailure {
      rethrow;
    } on Object {
      throw const GeocodingIndisponivel();
    }
  }

  /// Converte uma feature GeoJSON; `null` se faltarem `text`/`place_name` ou
  /// um `center` `[lon, lat]` válido (a feature é ignorada, o resto vale).
  static LugarEncontrado? _lugarDe(Object? feature) {
    if (feature is! Map<String, Object?>) return null;
    final center = _par(feature['center']);
    if (center == null) return null;
    final text = feature['text'];
    final placeName = feature['place_name'];
    final nome = text is String && text.trim().isNotEmpty
        ? text.trim()
        : (placeName is String ? placeName.trim() : '');
    if (nome.isEmpty) return null;
    var descricao = placeName is String ? placeName.trim() : '';
    if (descricao.startsWith(nome)) {
      descricao = descricao
          .substring(nome.length)
          .replaceFirst(RegExp(r'^[\s,]+'), '');
    }
    return LugarEncontrado(
      nome: nome,
      descricao: descricao,
      coordenada: Coordenada(latitude: center.$2, longitude: center.$1),
      limites: _limitesDe(feature['bbox']),
    );
  }

  /// `[lon, lat]` dentro dos intervalos válidos, ou `null`.
  static (double, double)? _par(Object? valor) {
    if (valor is! List<Object?> || valor.length < 2) return null;
    final lon = valor[0];
    final lat = valor[1];
    if (lon is! num || lat is! num) return null;
    final x = lon.toDouble();
    final y = lat.toDouble();
    if (!x.isFinite || !y.isFinite) return null;
    if (x < -180 || x > 180 || y < -90 || y > 90) return null;
    return (x, y);
  }

  /// `bbox` como `[oeste, sul, leste, norte]` (ordem GeoJSON; a página da API
  /// não a descreve, então é uma suposição registrada em DEPENDENCIES.md).
  static LimitesDoLugar? _limitesDe(Object? valor) {
    if (valor is! List<Object?> || valor.length < 4) return null;
    final sudoeste = _par([valor[0], valor[1]]);
    final nordeste = _par([valor[2], valor[3]]);
    if (sudoeste == null || nordeste == null) return null;
    if (sudoeste.$2 > nordeste.$2 || sudoeste.$1 > nordeste.$1) return null;
    return LimitesDoLugar(
      sul: sudoeste.$2,
      oeste: sudoeste.$1,
      norte: nordeste.$2,
      leste: nordeste.$1,
    );
  }
}

/// Fonte da busca: MapTiler se há chave (`GEOCODING_KEY`, ou `MAP_TILE_KEY` na
/// falta dela), senão `null` e a tela esconde o campo de busca. Testes
/// sobrescrevem com um fake (sem rede, sem chave real).
final Provider<GeocodingSource?> geocodingSourceProvider =
    Provider<GeocodingSource?>((ref) {
      final chave = AppConfig.fromEnvironment().chaveDeBusca;
      if (chave == null || chave.isEmpty) return null;
      final fonte = MapTilerGeocodingSource(chave);
      ref.onDispose(fonte.close);
      return fonte;
    });
