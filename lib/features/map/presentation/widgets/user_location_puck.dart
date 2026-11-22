import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';

/// Ponto do usuário: círculo azul com borda branca e halo (AC-9).
///
/// Não recebe coordenada: o ponto geográfico é responsabilidade de quem o
/// posiciona (centro do widget na coordenada), então a coordenada nunca chega
/// à semântica, a logs nem a `toString`. O círculo de precisão em metros é
/// desenhado pela camada do mapa (`CircleMarker` com `useRadiusInMeter`).
class UserLocationPuck extends StatelessWidget {
  const UserLocationPuck({super.key});

  /// Diâmetro do halo (e da caixa do widget).
  static const double haloDiameter = 36;

  /// Diâmetro do círculo branco (borda).
  static const double ringDiameter = 20;

  /// Diâmetro do ponto azul.
  static const double dotDiameter = 14;

  /// Rótulo semântico genérico, sem coordenada.
  static const String semanticLabel = 'Sua localização';

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticLabel,
      image: true,
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: haloDiameter,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              key: const ValueKey('user-puck-halo'),
              width: haloDiameter,
              height: haloDiameter,
              decoration: const BoxDecoration(
                color: ReparaColors.mapUserDotHalo,
                shape: BoxShape.circle,
              ),
            ),
            Container(
              key: const ValueKey('user-puck-ring'),
              width: ringDiameter,
              height: ringDiameter,
              decoration: const BoxDecoration(
                color: ReparaColors.onBrand,
                shape: BoxShape.circle,
                boxShadow: ReparaShadows.marker,
              ),
            ),
            Container(
              key: const ValueKey('user-puck-dot'),
              width: dotDiameter,
              height: dotDiameter,
              decoration: const BoxDecoration(
                color: ReparaColors.userLocation,
                shape: BoxShape.circle,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
