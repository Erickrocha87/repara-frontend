import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';

/// Top bar of the report flow screens: back button, optional title and an
/// optional trailing widget (typically a `StepBadge`).
///
/// The back button is a 48 dp target with the "Voltar" tooltip, which also
/// serves as its semantic label. The title wraps up to two lines so large text
/// scales do not overflow. The bar ignores safe areas; the screen owns them.
class FlowTopBar extends StatelessWidget {
  const FlowTopBar({
    super.key,
    required this.onBack,
    this.title,
    this.trailing,
  });

  /// Fired by the back button.
  final VoidCallback onBack;

  /// Optional centered-start title.
  final String? title;

  /// Optional widget at the end of the bar, e.g. a `StepBadge`.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final titleText = title;
    final trailingWidget = trailing;

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: ReparaSizes.appBarHeight),
      child: Row(
        children: [
          IconButton(
            onPressed: onBack,
            tooltip: 'Voltar',
            icon: const Icon(Icons.arrow_back),
          ),
          const SizedBox(width: ReparaSpacing.xxs),
          Expanded(
            child: titleText == null
                ? const SizedBox.shrink()
                : Semantics(
                    header: true,
                    child: Text(
                      titleText,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
          ),
          if (trailingWidget != null) ...[
            const SizedBox(width: ReparaSpacing.xs),
            trailingWidget,
            const SizedBox(width: ReparaSpacing.md),
          ],
        ],
      ),
    );
  }
}
