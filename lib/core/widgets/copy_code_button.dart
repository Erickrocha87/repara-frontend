import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:repara/app/theme/tokens.dart';

/// Botão "Copiar código" com feedback, compartilhado pela tela de Protocolo e
/// pelo Acompanhamento.
///
/// - Copia [codigo] para o clipboard só por ação explícita do usuário (o
///   clipboard não é marcado como sensível, ADR-004).
/// - Sucesso: o rótulo vira [copiedLabel] por [copiedDuration] (região viva,
///   anunciada por leitores de tela). Qualquer falha (`on Object`: canal
///   ausente, plugin de outra plataforma) mostra [failureMessage]; o erro cru
///   nunca é exibido.
/// - O `Timer` é cancelado no `dispose` e a cada novo toque.
/// - Alvo de toque de pelo menos [ReparaSizes.minTouchTarget]. O botão ocupa a
///   largura do pai; [tooltip] é opcional (quando existe, só é lido no foco ou
///   no toque longo, sem duplicar o rótulo).
class CopyCodeButton extends StatefulWidget {
  const CopyCodeButton({
    super.key,
    required this.codigo,
    required this.foregroundColor,
    required this.borderColor,
    required this.failureColor,
    this.backgroundColor,
    this.buttonKey,
    this.tooltip,
    this.failureMessage = defaultFailureMessage,
  });

  /// Código a copiar.
  final String codigo;

  /// Cor do texto e do ícone do botão.
  final Color foregroundColor;

  /// Cor do contorno do botão.
  final Color borderColor;

  /// Cor do aviso de falha.
  final Color failureColor;

  /// Chave do botão em si (para testes e semântica).
  /// Fundo do botão; sem ele o botão é só contorno.
  final Color? backgroundColor;

  final Key? buttonKey;

  /// Dica do botão (tooltip), opcional.
  final String? tooltip;

  /// Aviso curado exibido quando a cópia falha.
  final String failureMessage;

  static const String copyLabel = 'Copiar código';
  static const String copiedLabel = 'Código copiado';
  static const String defaultFailureMessage =
      'Não foi possível copiar. Anote o código acima.';

  /// Tempo em que o botão mostra "Código copiado".
  static const Duration copiedDuration = Duration(milliseconds: 2200);

  @override
  State<CopyCodeButton> createState() => _CopyCodeButtonState();
}

class _CopyCodeButtonState extends State<CopyCodeButton> {
  Timer? _timer;
  bool _copiado = false;
  bool _falhaAoCopiar = false;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _copiar() async {
    try {
      await Clipboard.setData(ClipboardData(text: widget.codigo));
      // Qualquer falha (não só PlatformException) vira a mensagem curada; o
      // erro cru não é exibido.
    } on Object {
      if (mounted) {
        _timer?.cancel();
        setState(() {
          _copiado = false;
          _falhaAoCopiar = true;
        });
      }
      return;
    }
    if (!mounted) {
      return;
    }
    _timer?.cancel();
    setState(() {
      _copiado = true;
      _falhaAoCopiar = false;
    });
    _timer = Timer(CopyCodeButton.copiedDuration, () {
      if (mounted) {
        setState(() => _copiado = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final tooltip = widget.tooltip;

    // O rótulo troca dentro do botão e a região viva faz o leitor de tela
    // anunciar "Código copiado".
    Widget button = OutlinedButton(
      key: widget.buttonKey,
      onPressed: () => unawaited(_copiar()),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, ReparaSizes.minTouchTarget),
        foregroundColor: widget.foregroundColor,
        backgroundColor: widget.backgroundColor,
        side: BorderSide(color: widget.borderColor),
      ),
      child: Semantics(
        liveRegion: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              _copiado ? Icons.check : Icons.copy_outlined,
              size: ReparaSizes.iconSm,
            ),
            const SizedBox(width: ReparaSpacing.xs),
            Flexible(
              child: Text(
                _copiado
                    ? CopyCodeButton.copiedLabel
                    : CopyCodeButton.copyLabel,
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
    if (tooltip != null) {
      button = Tooltip(message: tooltip, child: button);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        button,
        if (_falhaAoCopiar) ...[
          const SizedBox(height: ReparaSpacing.xs),
          Semantics(
            liveRegion: true,
            child: Text(
              widget.failureMessage,
              textAlign: TextAlign.center,
              style: textTheme.labelSmall?.copyWith(color: widget.failureColor),
            ),
          ),
        ],
      ],
    );
  }
}
