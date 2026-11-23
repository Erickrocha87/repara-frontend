import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';

/// Botão "Continuar com o Google" do design (Entrar e Conta).
///
/// Não inicia login por si: quem o usa decide o que o toque faz ([onPressed]
/// nulo = desabilitado). Com [emAndamento] fica desabilitado, mostra um
/// indicador e troca o rótulo por [loadingLabel] (anunciado como região viva).
/// O rótulo quebra de linha com texto grande em vez de estourar, e a altura
/// cresce com ele (mínimo de 54 dp).
class GoogleButton extends StatelessWidget {
  const GoogleButton({
    required this.onPressed,
    this.emAndamento = false,
    super.key,
  });

  static const String label = 'Continuar com o Google';
  static const String loadingLabel = 'Entrando com o Google…';

  final VoidCallback? onPressed;
  final bool emAndamento;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: emAndamento ? null : onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(ReparaSizes.primaryButtonHeight),
        foregroundColor: ReparaColors.ink,
        side: const BorderSide(
          color: ReparaColors.borderStrong,
          width: ReparaSizes.outlineButtonBorderWidth,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ReparaRadii.button),
        ),
        textStyle: ReparaTypography.title,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (emAndamento)
            const SizedBox.square(
              dimension: ReparaSizes.iconSm,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            const Icon(Icons.login, size: ReparaSizes.iconSm),
          const SizedBox(width: ReparaSpacing.xs),
          Flexible(
            child: Semantics(
              liveRegion: emAndamento,
              child: Text(
                emAndamento ? loadingLabel : label,
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
