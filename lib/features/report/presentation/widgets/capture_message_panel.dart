import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';

/// Mensagem centralizada no painel da câmera (explicação das permissões e
/// estados de câmera negada/indisponível), com ícone e ações.
///
/// Tem altura própria; quem a hospeda (o painel da captura) rola se faltar
/// espaço.
class CaptureMessagePanel extends StatelessWidget {
  const CaptureMessagePanel({
    super.key,
    required this.icon,
    required this.message,
    this.actions = const <Widget>[],
  });

  final IconData icon;
  final String message;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(ReparaSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 40, color: ReparaColors.captureTextMuted),
          const SizedBox(height: ReparaSpacing.sm),
          Semantics(
            liveRegion: true,
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
          for (final action in actions) ...[
            const SizedBox(height: ReparaSpacing.sm),
            action,
          ],
        ],
      ),
    );
  }
}
