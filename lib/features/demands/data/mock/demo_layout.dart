import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/map/domain/map_projection.dart';
import 'package:repara/features/map/domain/map_region.dart';

/// Região de demonstração: origem do mapa quando não há localização do
/// usuário (Porto Alegre · Centro Histórico, raio [kRaioDemandasMetros]).
const regiaoDemonstracao = MapRegion(
  nome: 'Porto Alegre · Centro Histórico',
  centro: kFixturesCentro,
  raioMetros: kRaioDemandasMetros,
);

/// Endereço neutro das demandas de demonstração: nenhum endereço real das
/// fixtures de Porto Alegre sai deste layout.
const String kEnderecoDemonstracao = 'Local de demonstração';

/// Fator que multiplica o deslocamento (em metros) de cada fixture até
/// [kFixturesCentro] antes de aplicá-lo ao centro pedido.
///
/// Menor fator com folga que garante AC-17: em zoom >= 16, nenhum par de
/// caixas de pino 48 x 52 (`MapMarker.boxSize`, ponta na base central) se
/// sobrepõe. O pior caso é a latitude 0 em zoom 16 (2,389 m/px). Para as 12
/// fixtures, o fator mínimo medido é ~1,19; 1,25 deixa margem. Em latitudes
/// maiores ou zoom maior os metros por pixel diminuem e o afastamento em
/// pixels só cresce.
const double kFatorEspalhamentoDemonstracao = 1.25;

/// Demandas de demonstração geradas ao redor de [centro].
///
/// Pega cada demanda de [kFixturesDemandas], desloca-a em metros relativa a
/// [kFixturesCentro] (vezes [kFatorEspalhamentoDemonstracao]) a partir de
/// [centro], troca o endereço por [kEnderecoDemonstracao] e recalcula a
/// distância até [centro]. Mantém `id`, categoria, título, status e relatos.
/// Devolve só as que estão a até [raioMetros] de [centro], da mais próxima à
/// mais distante.
///
/// Função pura e determinística: o mesmo [centro] gera o mesmo resultado, e
/// os `id`s são estáveis entre chamadas.
List<DemandaProxima> demandasDemonstracaoAoRedor(
  Coordenada centro,
  double raioMetros,
) {
  final geradas = <DemandaProxima>[];
  for (final d in kFixturesDemandas) {
    final deslocamento = offsetMeters(
      origin: kFixturesCentro,
      target: d.posicaoMapa,
    );
    final posicao = coordinateAtOffset(
      origin: centro,
      eastMeters: deslocamento.east * kFatorEspalhamentoDemonstracao,
      northMeters: deslocamento.north * kFatorEspalhamentoDemonstracao,
    );
    final distancia = distanceMeters(centro, posicao);
    if (distancia > raioMetros) continue;
    geradas.add(
      DemandaProxima(
        id: d.id,
        categoria: d.categoria,
        tituloExibicao: d.tituloExibicao,
        enderecoFormatado: kEnderecoDemonstracao,
        relatos: d.relatos,
        distanciaMetros: distancia,
        status: d.status,
        posicaoMapa: posicao,
      ),
    );
  }
  geradas.sort((a, b) => a.distanciaMetros.compareTo(b.distanciaMetros));
  return List.unmodifiable(geradas);
}
