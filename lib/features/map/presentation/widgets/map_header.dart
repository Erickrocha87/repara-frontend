import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';

/// Cabeçalho da tela do mapa (spec §8.1, item 2).
///
/// Renderiza o tile da marca (40 × 40, verde, ícone de pin branco) e o
/// wordmark "Repara" (`brand.ink`, h1). O botão de busca (lupa) é uma
/// melhoria P2 (Q5b em aberto) e não é incluído enquanto não aprovado,
/// para evitar botão sem ação no layout.
class MapHeader extends StatelessWidget {
  const MapHeader({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.only(
          top: ReparaSpacing.xs,
          left: ReparaSpacing.md,
          right: ReparaSpacing.md,
          bottom: ReparaSpacing.xs,
        ),
        child: Row(
          children: [
            // Tile da marca: quadrado verde 40 × 40 com ícone de pin branco.
            Container(
              width: ReparaSizes.iconTile,
              height: ReparaSizes.iconTile,
              decoration: BoxDecoration(
                color: ReparaColors.brandPrimary,
                borderRadius: BorderRadius.circular(ReparaRadii.md),
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.location_pin,
                color: ReparaColors.onBrand,
                size: ReparaSizes.iconSm,
              ),
            ),
            const SizedBox(width: ReparaSpacing.sm),
            // Wordmark "Repara".
            // Com texto muito grande o wordmark encolhe em vez de estourar.
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  'Repara',
                  style: ReparaTypography.h1.copyWith(
                    color: ReparaColors.brandInk,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
