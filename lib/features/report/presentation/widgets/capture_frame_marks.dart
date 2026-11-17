import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';

/// Cantos de enquadramento e a dica "Enquadre o problema dentro das marcas"
/// sobre o preview da câmera. Não captura toques.
class CaptureFrameMarks extends StatelessWidget {
  const CaptureFrameMarks({super.key});

  static const double _markSize = 34;
  static const double _markInset = 20;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned(
            left: _markInset,
            top: _markInset,
            child: _Mark(quarterTurns: 0),
          ),
          const Positioned(
            right: _markInset,
            top: _markInset,
            child: _Mark(quarterTurns: 1),
          ),
          const Positioned(
            right: _markInset,
            bottom: _markInset,
            child: _Mark(quarterTurns: 2),
          ),
          const Positioned(
            left: _markInset,
            bottom: _markInset,
            child: _Mark(quarterTurns: 3),
          ),
          Positioned(
            left: _markInset,
            right: _markInset,
            bottom: _markInset + _markSize + ReparaSpacing.xs,
            child: Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: ReparaColors.captureChip.withValues(
                    alpha: ReparaOpacity.captureChip,
                  ),
                  borderRadius: BorderRadius.circular(ReparaRadii.sm),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: ReparaSpacing.sm,
                    vertical: ReparaSpacing.xxs,
                  ),
                  child: Text(
                    'Enquadre o problema dentro das marcas',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: ReparaColors.captureText),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Mark extends StatelessWidget {
  const _Mark({required this.quarterTurns});

  final int quarterTurns;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: RotatedBox(
        quarterTurns: quarterTurns,
        child: const SizedBox.square(
          dimension: CaptureFrameMarks._markSize,
          child: CustomPaint(painter: _MarkPainter()),
        ),
      ),
    );
  }
}

/// Desenha o canto superior esquerdo; os outros são o mesmo desenho girado.
class _MarkPainter extends CustomPainter {
  const _MarkPainter();

  static const double _stroke = 3;
  static const double _radius = 10;

  @override
  void paint(Canvas canvas, Size size) {
    const inset = _stroke / 2;
    final path = Path()
      ..moveTo(inset, size.height)
      ..lineTo(inset, _radius)
      ..arcToPoint(
        const Offset(_radius, inset),
        radius: const Radius.circular(_radius - inset),
      )
      ..lineTo(size.width, inset);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = _stroke
        ..color = ReparaColors.captureText.withValues(
          alpha: ReparaOpacity.captureMarks,
        ),
    );
  }

  @override
  bool shouldRepaint(_MarkPainter oldDelegate) => false;
}
