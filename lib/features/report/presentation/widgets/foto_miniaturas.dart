import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/features/report/domain/validacao_foto.dart';

/// Faixa de miniaturas das fotos do rascunho, com "remover" em cada uma e um
/// botão "adicionar" no fim (AC-18).
///
/// As fotos vêm dos bytes em memória; nunca são logadas. Cada miniatura é
/// decodificada pequena (`cacheWidth`) e a semântica diz só "Foto N de M".
/// Com [maxFotosPorOcorrencia] fotos o botão de adicionar continua visível e
/// chama [onAdicionar], que decide como avisar o limite.
class FotoMiniaturas extends StatelessWidget {
  const FotoMiniaturas({
    super.key,
    required this.fotos,
    required this.onRemover,
    this.onAdicionar,
    this.enabled = true,
    this.corTexto = ReparaColors.ink,
  });

  static const double tamanho = 76;
  static const addKey = Key('foto-adicionar');
  static const contadorKey = Key('foto-contador');

  /// Chave do botão de remover da foto em [indice] (0 a 4).
  static Key removerKey(int indice) => Key('foto-remover-$indice');

  final List<Uint8List> fotos;
  final void Function(int indice) onRemover;

  /// Sem [onAdicionar] o botão não aparece (na captura o obturador e a galeria
  /// é que adicionam).
  final VoidCallback? onAdicionar;
  final bool enabled;
  final Color corTexto;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final total = fotos.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            '$total de $maxFotosPorOcorrencia fotos',
            key: contadorKey,
            style: textTheme.labelMedium?.copyWith(color: corTexto),
          ),
        ),
        const SizedBox(height: ReparaSpacing.xs),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < total; i++) ...[
                _Miniatura(
                  foto: fotos[i],
                  indice: i,
                  total: total,
                  onRemover: enabled ? () => onRemover(i) : null,
                ),
                const SizedBox(width: ReparaSpacing.xs),
              ],
              if (onAdicionar case final adicionar?)
                _BotaoAdicionar(
                  onPressed: enabled ? adicionar : null,
                  cheio: total >= maxFotosPorOcorrencia,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Miniatura extends StatelessWidget {
  const _Miniatura({
    required this.foto,
    required this.indice,
    required this.total,
    required this.onRemover,
  });

  final Uint8List foto;
  final int indice;
  final int total;
  final VoidCallback? onRemover;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final cacheWidth = (FotoMiniaturas.tamanho * media.devicePixelRatio)
        .round();

    return SizedBox.square(
      dimension: FotoMiniaturas.tamanho,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(ReparaRadii.md),
            child: Image.memory(
              foto,
              fit: BoxFit.cover,
              cacheWidth: cacheWidth,
              gaplessPlayback: true,
              semanticLabel: 'Foto ${indice + 1} de $total',
              // Bytes inválidos nunca viram exceção nem texto na tela.
              errorBuilder: (context, error, stackTrace) => const ColoredBox(
                color: ReparaColors.mapCanvas,
                child: Center(
                  child: Icon(
                    Icons.broken_image_outlined,
                    color: ReparaColors.inkMuted,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            right: 0,
            child: IconButton(
              key: FotoMiniaturas.removerKey(indice),
              tooltip: 'Remover foto ${indice + 1}',
              onPressed: onRemover,
              style: IconButton.styleFrom(
                backgroundColor: ReparaColors.surface,
                foregroundColor: ReparaColors.ink,
                minimumSize: const Size.square(ReparaSizes.minTouchTarget),
                padding: EdgeInsets.zero,
              ),
              icon: const Icon(Icons.close, size: ReparaSizes.iconSm),
            ),
          ),
        ],
      ),
    );
  }
}

class _BotaoAdicionar extends StatelessWidget {
  const _BotaoAdicionar({required this.onPressed, required this.cheio});

  final VoidCallback? onPressed;
  final bool cheio;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: cheio ? 'Adicionar foto (limite de 5 atingido)' : 'Adicionar foto',
      onTap: onPressed,
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: FotoMiniaturas.tamanho,
        child: OutlinedButton(
          key: FotoMiniaturas.addKey,
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            padding: EdgeInsets.zero,
            foregroundColor: ReparaColors.ink,
            backgroundColor: ReparaColors.surface,
            side: const BorderSide(
              color: ReparaColors.border,
              width: ReparaSizes.hairline,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(ReparaRadii.md),
            ),
          ),
          child: const Icon(Icons.add_a_photo_outlined),
        ),
      ),
    );
  }
}
