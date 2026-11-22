import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';

/// Botão "Continuar com o Google" do design (Entrar e Conta).
///
/// NÃO inicia login algum: não há pacote nem contrato de autenticação. Quem o
/// usa decide o que o toque faz ([onPressed] nulo = desabilitado). O rótulo
/// quebra de linha com texto grande em vez de estourar, e a altura cresce com
/// ele (mínimo de 54 dp).
class GoogleButton extends StatelessWidget {
  const GoogleButton({required this.onPressed, super.key});

  static const String label = 'Continuar com o Google';

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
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
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.login, size: ReparaSizes.iconSm),
          SizedBox(width: ReparaSpacing.xs),
          Flexible(child: Text(label, textAlign: TextAlign.center)),
        ],
      ),
    );
  }
}
