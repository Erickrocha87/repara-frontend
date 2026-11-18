import 'package:latlong2/latlong.dart';

import 'package:repara/features/demands/domain/entities/coordenada.dart';

/// Conversões entre o tipo de domínio [Coordenada] e o [LatLng] do mapa.
///
/// Vivem na camada de apresentação para o `domain` não importar `latlong2`.
extension CoordenadaParaLatLng on Coordenada {
  LatLng toLatLng() => LatLng(latitude, longitude);
}

extension LatLngParaCoordenada on LatLng {
  Coordenada toCoordenada() =>
      Coordenada(latitude: latitude, longitude: longitude);
}
