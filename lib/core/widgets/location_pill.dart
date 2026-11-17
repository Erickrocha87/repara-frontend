import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';

/// Outlined pill showing the current region/location with an optional trailing
/// text action (for example, "Trocar").
///
/// The trailing [TextButton] is rendered only when [onTrailingTap] is
/// provided, so there is never a dead button. The label uses an [Expanded]
/// slot and the pill grows vertically at large text scales instead of
/// overflowing horizontally.
class LocationPill extends StatelessWidget {
  const LocationPill({
    super.key,
    required this.label,
    this.onTrailingTap,
    this.trailingLabel = 'Trocar',
    this.icon = Icons.explore_outlined,
  });

  /// Location/region label.
  final String label;

  /// Optional trailing action; null hides the trailing button.
  final VoidCallback? onTrailingTap;

  /// Trailing button label.
  final String trailingLabel;

  /// Leading icon.
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final trailingTap = onTrailingTap;
    final scheme = Theme.of(context).colorScheme;
    // Com texto muito grande o botão tomaria quase toda a largura e o rótulo
    // viraria uma coluna de letras: nesse caso o botão desce para baixo do
    // rótulo.
    final stackAction =
        trailingTap != null &&
        MediaQuery.textScalerOf(context).scale(1) > _stackActionTextScale;

    final labelRow = Row(
      children: [
        Icon(icon, color: scheme.primary, size: ReparaSizes.iconSm),
        const SizedBox(width: ReparaSpacing.xs),
        Expanded(
          // Uma linha com reticências mantém o pill na altura mínima (48 dp)
          // em telas estreitas; o nome completo segue na semântica. Com texto
          // grande a ação desce e o rótulo ganha a largura toda, então pode
          // quebrar em até duas linhas.
          child: Text(
            label,
            maxLines: stackAction ? 2 : 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ),
        if (trailingTap != null && !stackAction)
          TextButton(onPressed: trailingTap, child: Text(trailingLabel)),
      ],
    );

    return Container(
      constraints: const BoxConstraints(
        minHeight: ReparaSizes.locationPillHeight,
      ),
      padding: const EdgeInsets.only(
        left: ReparaSpacing.md,
        right: ReparaSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(ReparaRadii.selector),
        border: Border.all(color: scheme.outline, width: ReparaSizes.hairline),
      ),
      child: stackAction
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: ReparaSpacing.xs),
                  child: labelRow,
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: trailingTap,
                    child: Text(trailingLabel),
                  ),
                ),
              ],
            )
          : labelRow,
    );
  }

  /// Escala de texto acima da qual a ação sai da linha do rótulo.
  static const double _stackActionTextScale = 1.5;
}
