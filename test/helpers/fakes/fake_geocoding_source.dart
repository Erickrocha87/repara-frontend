import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/map/domain/geocoding_source.dart';

/// Chamada registrada pelo [FakeGeocodingSource].
typedef ChamadaDeBusca = ({String texto, Coordenada? proximidade});

/// [GeocodingSource] sem rede nem chave: [aoBuscar] decide a resposta de cada
/// chamada (devolve lugares, lança [GeocodingFailure] ou espera um `Completer`).
class FakeGeocodingSource implements GeocodingSource {
  FakeGeocodingSource({
    Future<List<LugarEncontrado>> Function(String)? aoBuscar,
  }) : aoBuscar = aoBuscar ?? ((_) async => kLugaresDeTeste);

  Future<List<LugarEncontrado>> Function(String texto) aoBuscar;

  final List<ChamadaDeBusca> chamadas = [];

  @override
  Future<List<LugarEncontrado>> buscar(
    String texto, {
    Coordenada? proximidade,
  }) {
    chamadas.add((texto: texto, proximidade: proximidade));
    return aoBuscar(texto);
  }
}

/// Dois lugares de Porto Alegre; o primeiro tem limites, o segundo não.
const List<LugarEncontrado> kLugaresDeTeste = [
  LugarEncontrado(
    nome: 'Rua da Praia',
    descricao: 'Centro Histórico, Porto Alegre, Rio Grande do Sul',
    coordenada: Coordenada(latitude: -30.0301, longitude: -51.2301),
    limites: LimitesDoLugar(
      sul: -30.0320,
      oeste: -51.2330,
      norte: -30.0290,
      leste: -51.2270,
    ),
  ),
  LugarEncontrado(
    nome: 'Bairro Moinhos de Vento',
    descricao: 'Porto Alegre, Rio Grande do Sul',
    coordenada: Coordenada(latitude: -30.0250, longitude: -51.2000),
  ),
];
