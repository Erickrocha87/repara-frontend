import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:repara/app/theme/tokens.dart';

/// Prévia da foto do rascunho em Detalhes, com o botão "Refazer foto".
///
/// A foto vem dos bytes em memória do rascunho; nunca é logada. A imagem é
/// decodificada já na largura da tela (`cacheWidth`), sem copiar os bytes.
/// A semântica diz só "Foto da ocorrência".
class DetailsPhotoCard extends StatelessWidget {
  const DetailsPhotoCard({super.key, required this.foto, required this.onRedo});

  static const double height = 150;
  static const redoKey = Key('details-redo-photo');

  final Uint8List foto;
  final VoidCallback onRedo;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final cacheWidth = (media.size.width * media.devicePixelRatio).round();

    return ClipRRect(
      borderRadius: BorderRadius.circular(ReparaRadii.lg),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: ReparaColors.mapCanvas,
          border: Border.all(
            color: ReparaColors.border,
            width: ReparaSizes.hairline,
          ),
          borderRadius: BorderRadius.circular(ReparaRadii.lg),
        ),
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.memory(
                foto,
                fit: BoxFit.cover,
                cacheWidth: cacheWidth,
                gaplessPlayback: true,
                semanticLabel: 'Foto da ocorrência',
                // Bytes inválidos nunca viram exceção nem texto na tela.
                errorBuilder: (context, error, stackTrace) => const Center(
                  child: Icon(
                    Icons.broken_image_outlined,
                    color: ReparaColors.inkMuted,
                  ),
                ),
              ),
              Positioned(
                right: ReparaSpacing.xs,
                bottom: ReparaSpacing.xs,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: ReparaColors.surface,
                    borderRadius: BorderRadius.circular(ReparaRadii.md),
                  ),
                  child: TextButton.icon(
                    key: redoKey,
                    onPressed: onRedo,
                    style: TextButton.styleFrom(
                      minimumSize: const Size.square(
                        ReparaSizes.minTouchTarget,
                      ),
                      foregroundColor: ReparaColors.ink,
                    ),
                    icon: const Icon(
                      Icons.photo_camera_outlined,
                      size: ReparaSizes.iconSm,
                    ),
                    label: const Text('Refazer foto'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
