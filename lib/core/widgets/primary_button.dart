import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';

/// Visual variant of [PrimaryButton].
enum PrimaryButtonVariant {
  /// Amber CTA, reserved for "Registrar" / "registrar novo" (spec A-12).
  amber,

  /// Brand green flow button (e.g. "Continuar").
  flow,

  /// Transparent button with a brand green border and label.
  outline,
}

/// Pill CTA used for primary actions; amber by default.
///
/// [variant] selects the amber CTA (default), the green [PrimaryButtonVariant.flow]
/// button or the [PrimaryButtonVariant.outline] button. All variants share the
/// shape, minimum height, loading and disabled behavior; only the amber one
/// gets the CTA shadow.
///
/// The button inherits the app's [FilledButtonThemeData] (amber background,
/// ink foreground, stadium shape and a 56 px minimum height). It has no fixed
/// height, so large text scales grow the button instead of clipping the
/// label; the theme's minimum size keeps the touch target at least 56 px tall.
///
/// While [isLoading] is true the button is disabled ([onPressed] is ignored)
/// and a small progress indicator is shown next to [label]. Callers driving an
/// async action should set [isLoading] from their own state, so a second tap
/// after the next frame cannot fire the action again.
///
/// The enabled button gets the §5.3 CTA shadow; disabled and loading states
/// are flat so they do not look actionable.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    this.onPressed,
    this.isLoading = false,
    this.icon,
    this.expand = false,
    this.autofocus = false,
    this.variant = PrimaryButtonVariant.amber,
  });

  /// Color variant; defaults to the amber CTA.
  final PrimaryButtonVariant variant;

  /// Button label.
  final String label;

  /// Action fired on tap; ignored while [isLoading] is true.
  final VoidCallback? onPressed;

  /// Disables the button and shows a progress indicator.
  final bool isLoading;

  /// Optional leading icon.
  final IconData? icon;

  /// Whether the button fills the available width.
  final bool expand;

  /// Requests focus when first mounted (used by tests and the gallery to show
  /// the focus ring deterministically).
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !isLoading;
    final leadingIcon = icon;

    final button = FilledButton(
      onPressed: isLoading ? null : onPressed,
      autofocus: autofocus,
      style: _styleFor(variant),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final labelText = Text(label, textAlign: TextAlign.center);

          return Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (isLoading) ...[
                Semantics(
                  label: 'Carregando',
                  liveRegion: true,
                  child: const ExcludeSemantics(
                    child: SizedBox.square(
                      dimension: ReparaSpacing.md,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                ),
                const SizedBox(width: ReparaSpacing.xs),
              ] else if (leadingIcon != null) ...[
                Icon(leadingIcon, size: ReparaSizes.iconSm),
                const SizedBox(width: ReparaSpacing.xs),
              ],
              // Flexible needs a bounded width; inside an unbounded Row the
              // label must be a plain child or the Row asserts.
              if (constraints.hasBoundedWidth)
                Flexible(child: labelText)
              else
                labelText,
            ],
          );
        },
      ),
    );

    return SizedBox(
      width: expand ? double.infinity : null,
      child: enabled && variant == PrimaryButtonVariant.amber
          ? DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(ReparaRadii.pill),
                boxShadow: ReparaShadows.cta,
              ),
              child: button,
            )
          : button,
    );
  }

  /// Per-variant overrides on top of the theme's amber [FilledButton] style.
  /// The amber variant returns null to inherit the theme untouched.
  static ButtonStyle? _styleFor(PrimaryButtonVariant variant) {
    switch (variant) {
      case PrimaryButtonVariant.amber:
        return null;
      case PrimaryButtonVariant.flow:
        return ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
            if (states.contains(WidgetState.disabled)) {
              return ReparaColors.border;
            }
            if (states.contains(WidgetState.pressed)) {
              return ReparaColors.brandInk;
            }
            return ReparaColors.brandPrimary;
          }),
          foregroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
            return states.contains(WidgetState.disabled)
                ? ReparaColors.inkMuted
                : ReparaColors.onBrand;
          }),
          // The theme's brand-ink ring is invisible on the green fill.
          side: WidgetStateProperty.resolveWith<BorderSide?>((states) {
            if (states.contains(WidgetState.focused)) {
              return const BorderSide(
                color: ReparaColors.accentAmber,
                width: ReparaSizes.focusRingWidth,
              );
            }
            return null;
          }),
        );
      case PrimaryButtonVariant.outline:
        return ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
            if (states.contains(WidgetState.disabled)) {
              return Colors.transparent;
            }
            if (states.contains(WidgetState.pressed)) {
              return ReparaColors.brandSoft;
            }
            return Colors.transparent;
          }),
          foregroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
            return states.contains(WidgetState.disabled)
                ? ReparaColors.inkMuted
                : ReparaColors.brandPrimary;
          }),
          side: WidgetStateProperty.resolveWith<BorderSide?>((states) {
            if (states.contains(WidgetState.focused)) {
              return const BorderSide(
                color: ReparaColors.brandInk,
                width: ReparaSizes.focusRingWidth,
              );
            }
            return BorderSide(
              color: states.contains(WidgetState.disabled)
                  ? ReparaColors.border
                  : ReparaColors.brandPrimary,
              width: ReparaSizes.outlineButtonBorderWidth,
            );
          }),
        );
    }
  }
}
