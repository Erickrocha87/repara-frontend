import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/features/report/data/location_service.dart';

/// Pill de estado do GPS da captura, com a ação certa para cada falha.
///
/// - [LocationAdquirindo]: "Obtendo localização…".
/// - [LocationPronto]: "Local capturado · precisão ±N m" (N arredondado).
/// - negada: "Tentar de novo" (pede a permissão outra vez).
/// - negada permanentemente / serviço desligado: "Abrir configurações" e
///   "Tentar de novo" (para reler o estado depois de voltar das configurações).
/// - indisponível: "Tentar de novo".
///
/// Os textos são fixos em pt-BR: nada vem de exceções. A coordenada nunca é
/// exibida nem entra na semântica; só a precisão.
class CaptureLocationStatus extends StatelessWidget {
  const CaptureLocationStatus({
    super.key,
    required this.estado,
    required this.onAbrirConfiguracoes,
    required this.onTentarDeNovo,
  });

  final LocationState estado;

  /// Abre as configurações do sistema (permissão ou serviço de localização).
  final VoidCallback onAbrirConfiguracoes;

  /// Cancela e assina a localização de novo.
  final VoidCallback onTentarDeNovo;

  /// Texto da pill para [estado].
  static String mensagem(LocationState estado) {
    switch (estado) {
      case LocationAdquirindo():
        return 'Obtendo localização…';
      case LocationPronto(:final precisaoMetros):
        // Precisão desconhecida (<= 0) não é anunciada como "±0 m".
        return precisaoMetros > 0
            ? 'Local capturado · precisão ±${precisaoMetros.round()} m'
            : 'Local capturado';
      case LocationPermissaoNegada():
        return 'Sem permissão de localização. Precisamos dela para registrar '
            'o local.';
      case LocationPermissaoNegadaPermanente():
        return 'Permissão de localização bloqueada. Ative nas configurações '
            'do aparelho.';
      case LocationServicoDesligado():
        return 'A localização do aparelho está desligada. Ative para '
            'continuar.';
      case LocationIndisponivel():
        return 'Não foi possível obter sua localização.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final falha = estado is! LocationAdquirindo && estado is! LocationPronto;
    final abrirConfiguracoes =
        estado is LocationPermissaoNegadaPermanente ||
        estado is LocationServicoDesligado;

    return Semantics(
      container: true,
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: ReparaColors.captureChip.withValues(
            alpha: ReparaOpacity.captureChip,
          ),
          borderRadius: BorderRadius.circular(ReparaRadii.selector),
          border: Border.all(
            color: ReparaColors.captureDivider,
            width: ReparaSizes.hairline,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: ReparaSpacing.sm,
            vertical: ReparaSpacing.xs,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: ReparaSpacing.xxs),
                    child: Icon(
                      falha ? Icons.location_off_outlined : Icons.my_location,
                      size: ReparaSizes.iconSm,
                      color: falha
                          ? ReparaColors.errorDark
                          : ReparaColors.captureText,
                    ),
                  ),
                  const SizedBox(width: ReparaSpacing.xs),
                  Flexible(
                    child: Text(
                      mensagem(estado),
                      style: textTheme.labelMedium?.copyWith(
                        color: ReparaColors.captureText,
                      ),
                    ),
                  ),
                ],
              ),
              if (falha)
                Wrap(
                  children: [
                    if (abrirConfiguracoes)
                      TextButton(
                        onPressed: onAbrirConfiguracoes,
                        child: const Text('Abrir configurações'),
                      ),
                    TextButton(
                      onPressed: onTentarDeNovo,
                      child: const Text('Tentar de novo'),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
