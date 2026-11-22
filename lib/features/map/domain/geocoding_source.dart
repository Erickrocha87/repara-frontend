import 'package:repara/features/demands/domain/entities/coordenada.dart';

/// Limites geográficos de um lugar (sul, oeste, norte, leste), em graus.
final class LimitesDoLugar {
  const LimitesDoLugar({
    required this.sul,
    required this.oeste,
    required this.norte,
    required this.leste,
  });

  final double sul;
  final double oeste;
  final double norte;
  final double leste;

  @override
  bool operator ==(Object other) =>
      other is LimitesDoLugar &&
      other.sul == sul &&
      other.oeste == oeste &&
      other.norte == norte &&
      other.leste == leste;

  @override
  int get hashCode => Object.hash(sul, oeste, norte, leste);

  /// Localização é dado pessoal: nada de coordenadas em logs.
  @override
  String toString() => 'LimitesDoLugar(<omitido>)';
}

/// Um lugar devolvido pela busca de endereço ou bairro (resultado puro, sem
/// JSON).
final class LugarEncontrado {
  const LugarEncontrado({
    required this.nome,
    required this.descricao,
    required this.coordenada,
    this.limites,
  });

  /// Nome curto (ex.: "Rua da Praia").
  final String nome;

  /// Texto secundário (ex.: bairro, cidade, estado); pode ser vazio.
  final String descricao;

  final Coordenada coordenada;

  /// Limites do lugar, quando o provedor os informa.
  final LimitesDoLugar? limites;

  @override
  bool operator ==(Object other) =>
      other is LugarEncontrado &&
      other.nome == nome &&
      other.descricao == descricao &&
      other.coordenada == coordenada &&
      other.limites == limites;

  @override
  int get hashCode => Object.hash(nome, descricao, coordenada, limites);

  @override
  String toString() => 'LugarEncontrado(<omitido>)';
}

/// Falhas tipadas da busca. Nenhuma carrega URL, chave, texto digitado ou
/// coordenada.
sealed class GeocodingFailure implements Exception {
  const GeocodingFailure();
}

/// Sem conexão, tempo esgotado ou falha de rede.
final class GeocodingSemRede extends GeocodingFailure {
  const GeocodingSemRede();

  @override
  String toString() => 'GeocodingSemRede';
}

/// Limite de uso do serviço atingido (HTTP 429).
final class GeocodingLimiteExcedido extends GeocodingFailure {
  const GeocodingLimiteExcedido();

  @override
  String toString() => 'GeocodingLimiteExcedido';
}

/// Serviço indisponível: chave recusada, erro do servidor, redirecionamento ou
/// resposta que não dá para ler.
final class GeocodingIndisponivel extends GeocodingFailure {
  const GeocodingIndisponivel();

  @override
  String toString() => 'GeocodingIndisponivel';
}

/// Fonte da busca de endereço ou bairro.
///
/// Fronteira de privacidade: o texto digitado e a [proximidade] saem do
/// aparelho para o provedor. Implementações nunca os registram em log nem os
/// guardam.
abstract interface class GeocodingSource {
  /// Busca [texto]. [proximidade] (opcional) puxa os resultados para perto
  /// dela. Lança [GeocodingFailure]; lista vazia = nada encontrado.
  Future<List<LugarEncontrado>> buscar(String texto, {Coordenada? proximidade});
}
