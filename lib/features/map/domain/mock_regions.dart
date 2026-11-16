import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/map/domain/map_region.dart';

/// Regiões mockadas disponíveis no seletor "Trocar localização".
///
/// A primeira região ([mockRegions.first]) é usada como valor padrão
/// em [selectedRegionProvider].
const mockRegions = <MapRegion>[
  MapRegion(
    nome: 'Porto Alegre · Centro Histórico',
    centro: Coordenada(latitude: -30.0277, longitude: -51.2287),
    raioMetros: 2000,
  ),
  MapRegion(
    nome: 'Porto Alegre · Bela Vista',
    centro: Coordenada(latitude: -30.0420, longitude: -51.2010),
    raioMetros: 1500,
  ),
  MapRegion(
    nome: 'Porto Alegre · Moinhos de Vento',
    centro: Coordenada(latitude: -30.0180, longitude: -51.2050),
    raioMetros: 1200,
  ),
];
