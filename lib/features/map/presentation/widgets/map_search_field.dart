import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MaxLengthEnforcement;

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';

/// Campo flutuante "Buscar endereço ou bairro" do mapa (design m02): 52 dp,
/// raio 16, sombra `floating`, ícone de lupa e botão de limpar.
///
/// Só desenha e avisa: quem busca é o `MapSearchController`. O texto e o foco
/// pertencem à página ([controller], [focusNode]). Nada do que se digita é
/// registrado em log.
class MapSearchField extends StatelessWidget {
  const MapSearchField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onSubmitted,
    required this.onLimpar,
  });

  /// Texto de ajuda e rótulo semântico do campo.
  static const String rotulo = 'Buscar endereço ou bairro';

  /// Tooltip e rótulo do botão de limpar.
  static const String rotuloLimpar = 'Limpar busca';

  static const fieldKey = ValueKey('map-search-field');
  static const clearKey = ValueKey('map-search-clear');

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmitted;
  final VoidCallback onLimpar;

  @override
  Widget build(BuildContext context) {
    const raio = BorderRadius.all(Radius.circular(ReparaRadii.floating));
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: ReparaColors.surface,
        borderRadius: raio,
        boxShadow: ReparaShadows.floating,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: ReparaSizes.floatingControlSize,
        ),
        child: Row(
          children: [
            const SizedBox(width: ReparaSpacing.sm),
            const ExcludeSemantics(
              child: Icon(Icons.search, color: ReparaColors.inkMuted),
            ),
            const SizedBox(width: ReparaSpacing.xs),
            Expanded(
              // O hint do `InputDecoration` não chega ao leitor de tela como
              // rótulo: o rótulo é explícito.
              child: Semantics(
                label: rotulo,
                child: TextField(
                  key: fieldKey,
                  controller: controller,
                  focusNode: focusNode,
                  onChanged: onChanged,
                  onSubmitted: (_) => onSubmitted(),
                  onTapOutside: (_) => focusNode.unfocus(),
                  textInputAction: TextInputAction.search,
                  keyboardType: TextInputType.streetAddress,
                  // Privacidade: o que se digita não vai para sugestões do
                  // teclado nem para o histórico dele.
                  autocorrect: false,
                  enableSuggestions: false,
                  enableIMEPersonalizedLearning: false,
                  maxLength: 200,
                  maxLengthEnforcement: MaxLengthEnforcement.enforced,
                  style: ReparaTypography.body.copyWith(
                    color: ReparaColors.ink,
                  ),
                  decoration: InputDecoration(
                    // Widget (e não `hintText`) para o rótulo semântico vir só
                    // do `Semantics` acima, sem ser lido duas vezes.
                    hint: ExcludeSemantics(
                      child: Text(
                        rotulo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ReparaTypography.body.copyWith(
                          color: ReparaColors.inkMuted,
                        ),
                      ),
                    ),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    counterText: '',
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      vertical: ReparaSpacing.sm,
                    ),
                  ),
                ),
              ),
            ),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (context, valor, _) {
                if (valor.text.isEmpty) {
                  return const SizedBox(width: ReparaSpacing.sm);
                }
                return Tooltip(
                  message: rotuloLimpar,
                  excludeFromSemantics: true,
                  child: Semantics(
                    label: rotuloLimpar,
                    button: true,
                    excludeSemantics: true,
                    child: IconButton(
                      key: clearKey,
                      onPressed: onLimpar,
                      icon: const Icon(Icons.close, color: ReparaColors.ink),
                      style: IconButton.styleFrom(
                        fixedSize: const Size.square(
                          ReparaSizes.minTouchTarget,
                        ),
                        minimumSize: const Size.square(
                          ReparaSizes.minTouchTarget,
                        ),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
