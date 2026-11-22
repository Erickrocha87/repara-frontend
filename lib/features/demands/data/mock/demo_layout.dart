import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/mudanca_status.dart';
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
/// Fator com folga que garante AC-17: em zoom >= 16, nenhum par de caixas de
/// pino 56 x 48 (`DemandMarker.boxSize`, ponta na base central) se sobrepõe,
/// isto é, todo par tem |dx| >= 56 px ou |dy| >= 48 px. O pior caso é a
/// latitude 0 em zoom 16 (2,389 m/px), onde 56 px valem ~134 m e 48 px ~115 m.
/// Para as 12 fixtures, o fator mínimo medido é ~1,39 (par d-005 x d-008); 1,5
/// deixa margem. Em latitudes maiores ou zoom maior os metros por pixel
/// diminuem e o afastamento em pixels só cresce. O pino mais distante fica a
/// ~990 m do centro, dentro do raio de 2000 m.
const double kFatorEspalhamentoDemonstracao = 1.5;

/// Demandas de demonstração geradas ao redor de [centro].
///
/// Pega cada demanda de [kFixturesDemandas], desloca-a em metros relativa a
/// [kFixturesCentro] (vezes [kFatorEspalhamentoDemonstracao]) a partir de
/// [centro], troca o endereço por [kEnderecoDemonstracao] e recalcula a
/// distância até [centro]. Mantém `id`, categoria, título, status e relatos.
/// Devolve só as que estão a até [raioMetros] de [centro], da mais próxima à
/// mais distante.
///
/// As datas (`criadoEm` e o histórico) são reancoradas em [agora]: cada data
/// mantém a mesma distância até "agora" que tem em [kFixturesReferencia].
/// Sem [agora], usa [kFixturesReferencia] e as datas das fixtures saem como
/// estão.
///
/// Função pura e determinística: o mesmo [centro] e o mesmo [agora] geram o
/// mesmo resultado, e os `id`s são estáveis entre chamadas.
List<DemandaProxima> demandasDemonstracaoAoRedor(
  Coordenada centro,
  double raioMetros, {
  DateTime? agora,
}) {
  final ancora = agora ?? kFixturesReferencia;
  DateTime reancorar(DateTime data) =>
      ancora.subtract(kFixturesReferencia.difference(data));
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
        criadoEm: reancorar(d.criadoEm),
        numeroProtocolo: d.numeroProtocolo,
        historico: List.unmodifiable([
          for (final m in d.historico)
            MudancaStatus(
              statusAnterior: m.statusAnterior,
              statusNovo: m.statusNovo,
              alteradoEm: reancorar(m.alteradoEm),
            ),
        ]),
      ),
    );
  }
  geradas.sort((a, b) => a.distanciaMetros.compareTo(b.distanciaMetros));
  return List.unmodifiable(geradas);
}
