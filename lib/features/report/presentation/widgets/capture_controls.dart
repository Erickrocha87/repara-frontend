import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/features/report/data/camera_session.dart';

/// Obturador da captura: 76 dp (`ReparaSizes.captureShutter`).
///
/// [onPressed] nulo deixa o botão desabilitado (sem preview, sem localização
/// ou capturando), visual e semanticamente.
class CaptureShutterButton extends StatelessWidget {
  const CaptureShutterButton({super.key, required this.onPressed});

  final VoidCallback? onPressed;

  static const double _ringWidth = 5;
  static const double _core = 56;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final core = enabled
        ? ReparaColors.accentAmber
        : ReparaColors.captureSurfaceAlt;
    final ring = enabled
        ? ReparaColors.accentAmber.withValues(alpha: ReparaOpacity.shutterRing)
        : ReparaColors.captureDivider;

    return Semantics(
      button: true,
      enabled: enabled,
      label: 'Tirar foto',
      excludeSemantics: true,
      onTap: onPressed,
      child: SizedBox.square(
        dimension: ReparaSizes.captureShutter,
        child: InkResponse(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: ring, width: _ringWidth),
            ),
            child: Center(
              child: DecoratedBox(
                decoration: BoxDecoration(color: core, shape: BoxShape.circle),
                child: SizedBox.square(
                  dimension: _core,
                  child: Icon(
                    Icons.photo_camera_outlined,
                    size: 26,
                    color: enabled
                        ? ReparaColors.ink
                        : ReparaColors.captureTextMuted,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Botão quadrado 48 dp da lateral do obturador (galeria e flash).
class _SideButton extends StatelessWidget {
  const _SideButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      icon: Icon(icon, size: 22),
      style: IconButton.styleFrom(
        backgroundColor: ReparaColors.captureSurface,
        disabledBackgroundColor: ReparaColors.captureSurface,
        foregroundColor: ReparaColors.captureText,
        disabledForegroundColor: ReparaColors.captureTextMuted,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ReparaRadii.md),
          side: const BorderSide(
            color: ReparaColors.captureDivider,
            width: ReparaSizes.hairline,
          ),
        ),
      ),
    );
  }
}

/// Abre o seletor de imagens do sistema.
class CaptureGalleryButton extends StatelessWidget {
  const CaptureGalleryButton({super.key, required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return _SideButton(
      icon: Icons.photo_library_outlined,
      tooltip: 'Escolher da galeria',
      onPressed: onPressed,
    );
  }
}

/// Alterna o flash entre os modos da câmera. O rótulo semântico diz o modo
/// atual.
class CaptureFlashButton extends StatelessWidget {
  const CaptureFlashButton({
    super.key,
    required this.modo,
    required this.onPressed,
  });

  final ModoFlash modo;
  final VoidCallback? onPressed;

  /// Nome do modo em pt-BR.
  static String nome(ModoFlash modo) => switch (modo) {
    ModoFlash.desligado => 'desligado',
    ModoFlash.automatico => 'automático',
    ModoFlash.ligado => 'ligado',
  };

  @override
  Widget build(BuildContext context) {
    return _SideButton(
      icon: switch (modo) {
        ModoFlash.desligado => Icons.flash_off,
        ModoFlash.automatico => Icons.flash_auto,
        ModoFlash.ligado => Icons.flash_on,
      },
      tooltip: 'Flash ${nome(modo)}',
      onPressed: onPressed,
    );
  }
}
