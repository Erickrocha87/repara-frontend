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
    this.mostrarContador = true,
    this.fundoEscuro = false,
  });

  static const double tamanho = 76;

  /// Diâmetro do "x" desenhado no canto da miniatura; a área de toque segue
  /// [ReparaSizes.minTouchTarget].
  static const double _xVisivel = 28;

  /// Quanto o "x" passa para fora da miniatura (em cima e à direita).
  static const double _xSaliencia = 8;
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

  /// Mostra "N de 5 fotos" acima da faixa. Detalhes desliga e mostra o
  /// contador no cabeçalho da seção ([contador]).
  final bool mostrarContador;

  /// A faixa está sobre fundo escuro (captura): o "x" fica claro.
  final bool fundoEscuro;

  /// Texto do contador, também usado pelo cabeçalho de Detalhes.
  static String contador(int total) => '$total de $maxFotosPorOcorrencia fotos';

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final total = fotos.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (mostrarContador) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              contador(total),
              key: contadorKey,
              style: textTheme.labelMedium?.copyWith(color: corTexto),
            ),
          ),
          const SizedBox(height: ReparaSpacing.xs),
        ],
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          // Espaço para o "x" que passa um pouco para fora da miniatura.
          padding: const EdgeInsets.only(top: _xSaliencia, right: _xSaliencia),
          child: Row(
            children: [
              for (var i = 0; i < total; i++) ...[
                _Miniatura(
                  foto: fotos[i],
                  indice: i,
                  total: total,
                  fundoEscuro: fundoEscuro,
                  onRemover: enabled ? () => onRemover(i) : null,
                ),
                const SizedBox(width: ReparaSpacing.sm),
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
    required this.fundoEscuro,
    required this.onRemover,
  });

  final Uint8List foto;
  final int indice;
  final int total;
  final bool fundoEscuro;
  final VoidCallback? onRemover;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final cacheWidth = (FotoMiniaturas.tamanho * media.devicePixelRatio)
        .round();
    // O toque (48) fica centrado no "x" visível (28), que passa
    // [FotoMiniaturas._xSaliencia] para fora do canto.
    const toque = ReparaSizes.minTouchTarget;
    const deslocamento =
        FotoMiniaturas._xSaliencia + (toque - FotoMiniaturas._xVisivel) / 2;
    final fundoX = fundoEscuro ? ReparaColors.surface : ReparaColors.ink;
    final corX = fundoEscuro ? ReparaColors.ink : ReparaColors.onBrand;
    final bordaX = fundoEscuro
        ? ReparaColors.captureBackground
        : ReparaColors.canvas;

    return SizedBox.square(
      dimension: FotoMiniaturas.tamanho,
      child: Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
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
            top: -deslocamento,
            right: -deslocamento,
            child: IconButton(
              key: FotoMiniaturas.removerKey(indice),
              tooltip: 'Remover foto ${indice + 1}',
              onPressed: onRemover,
              style: IconButton.styleFrom(
                minimumSize: const Size.square(toque),
                fixedSize: const Size.square(toque),
                padding: EdgeInsets.zero,
              ),
              icon: DecoratedBox(
                decoration: BoxDecoration(
                  color: fundoX,
                  shape: BoxShape.circle,
                  border: Border.all(color: bordaX, width: 2),
                ),
                child: SizedBox.square(
                  dimension: FotoMiniaturas._xVisivel,
                  child: Icon(Icons.close, size: 14, color: corX),
                ),
              ),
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
            foregroundColor: ReparaColors.brandPrimary,
            backgroundColor: ReparaColors.surface,
            side: const BorderSide(
              color: ReparaColors.borderStrong,
              width: ReparaSizes.outlineButtonBorderWidth,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(ReparaRadii.md),
            ),
          ),
          // Com texto grande o conteúdo encolhe para caber no quadrado.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.add, size: ReparaSizes.iconSm),
                const SizedBox(height: ReparaSpacing.xxs),
                Text(
                  'Adicionar',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: ReparaColors.brandPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
