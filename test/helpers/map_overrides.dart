import 'package:flutter_riverpod/misc.dart' show Override;

import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/map/application/map_origin_controller.dart';
import 'package:repara/features/map/application/map_origin_state.dart';
import 'package:repara/features/map/data/map_tile_source.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/data/location_service.dart';

import 'fakes/fake_location_service.dart';
import 'fakes/fake_tile_provider.dart';

/// Leitura de localização de teste: no centro das fixtures (Porto Alegre ·
/// Centro Histórico), com precisão de 12 m.
const LocationPronto kLeituraDeTeste = LocationPronto(
  coordenada: kFixturesCentro,
  precisaoMetros: 12,
);

/// Overrides para testes que montam o mapa (`MapPage`, `ReparaApp`) sem rede e
/// sem plugin de localização (AC-20): tiles falsos e um [LocationService] falso
/// que já entrega [leitura] (o mapa sai de "Obtendo sua localização…" e centra
/// no usuário). Passe `leitura: null` para o fake ficar em `LocationAdquirindo`
/// até o teste emitir algo.
List<Override> overridesDoMapa({
  LocationState? leitura = kLeituraDeTeste,
  LocationService? location,
  MapTileSource? tileSource,
}) => [
  mapTileSourceProvider.overrideWithValue(tileSource ?? fakeTileSource()),
  locationServiceProvider.overrideWithValue(
    location ?? FakeLocationService(inicial: leitura),
  ),
];

/// [MapOriginController] de teste: fica no estado dado e ignora as ações (não
/// assina localização nenhuma). Serve a testes que não são do mapa e só precisam
/// de uma origem (demandas) ou que contam assinaturas de localização.
class OrigemDoMapaDeTeste extends MapOriginController {
  OrigemDoMapaDeTeste([
    this.inicial = const MapNoLugar(
      centro: kFixturesCentro,
      motivo: MapMotivoSemLocalizacao.usuarioRecusou,
    ),
  ]);

  final MapOriginState inicial;

  @override
  MapOriginState build() => inicial;

  /// Troca a origem, como se uma leitura tivesse chegado.
  void definir(MapOriginState estado) => state = estado;

  @override
  void iniciar() {}

  @override
  void permitir() {}

  @override
  void centralizar() {}

  @override
  void tentarDeNovo() {}

  @override
  Future<void> abrirConfiguracoes() async {}

  @override
  void recusar() {}

  @override
  void semLocalizacao(MapMotivoSemLocalizacao motivo) {}

  @override
  void escolherLugar(Coordenada centro) {}

  @override
  void parar() {}
}

/// Origem fixa de teste (padrão: lugar escolhido no centro das fixtures,
/// depois de "Agora não").
Override origemDeTeste([MapOriginState? estado]) =>
    mapOriginControllerProvider.overrideWith(
      () =>
          estado == null ? OrigemDoMapaDeTeste() : OrigemDoMapaDeTeste(estado),
    );
