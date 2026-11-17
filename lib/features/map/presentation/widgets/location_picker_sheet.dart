import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/core/widgets/surface_card.dart';
import 'package:repara/features/map/domain/map_region.dart';

/// Bottom sheet que apresenta as regiões mockadas para o usuário "Trocar".
///
/// Ao tocar uma região, [onRegionSelected] é invocada com a região
/// escolhida. A sheet fecha após a seleção.
class LocationPickerSheet extends StatelessWidget {
  const LocationPickerSheet({
    super.key,
    required this.regions,
    required this.selectedRegion,
    required this.onRegionSelected,
  });

  /// Regiões disponíveis para seleção.
  final List<MapRegion> regions;

  /// Região atualmente selecionada (destacada na lista).
  final MapRegion selectedRegion;

  /// Acionado quando o usuário escolhe uma região.
  final void Function(MapRegion region) onRegionSelected;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: ReparaSpacing.xs),
          Center(
            child: Container(
              width: ReparaSizes.sheetHandleWidth,
              height: ReparaSizes.sheetHandleHeight,
              decoration: BoxDecoration(
                color: ReparaColors.border,
                borderRadius: BorderRadius.circular(ReparaRadii.pill),
              ),
            ),
          ),
          const SizedBox(height: ReparaSpacing.md),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: ReparaSpacing.md),
            child: Text(
              'Escolha a região',
              style: ReparaTypography.h3.copyWith(color: ReparaColors.ink),
            ),
          ),
          const SizedBox(height: ReparaSpacing.sm),
          ...regions.map(
            (region) => Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: ReparaSpacing.md,
                vertical: ReparaSpacing.xxs,
              ),
              child: SurfaceCard(
                onTap: () => onRegionSelected(region),
                padding: const EdgeInsets.all(ReparaSpacing.md),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            region.nome,
                            style: ReparaTypography.body.copyWith(
                              color: ReparaColors.ink,
                              fontWeight: region == selectedRegion
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                            ),
                          ),
                          const SizedBox(height: ReparaSpacing.xxs),
                          Text(
                            'raio ${region.raioMetros.round()} m',
                            style: ReparaTypography.caption.copyWith(
                              color: ReparaColors.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (region == selectedRegion)
                      const Icon(
                        Icons.check_circle,
                        color: ReparaColors.brandPrimary,
                        size: ReparaSizes.iconSm,
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: ReparaSpacing.lg),
        ],
      ),
    );
  }
}
