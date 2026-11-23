import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/features/report/presentation/widgets/foto_miniaturas.dart';

/// Fotos do rascunho em Detalhes: miniaturas com remover e adicionar (AC-18).
///
/// As fotos vêm dos bytes em memória do rascunho; nunca são logadas. Remover a
/// última foto devolve o usuário à captura (decisão da tela). "Adicionar" volta
/// à captura, que está logo abaixo na pilha.
class DetailsPhotoCard extends StatelessWidget {
  const DetailsPhotoCard({
    super.key,
    required this.fotos,
    required this.onRemove,
    required this.onAdd,
  });

  final List<Uint8List> fotos;
  final void Function(int indice) onRemove;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: ReparaColors.surface,
        border: Border.all(
          color: ReparaColors.border,
          width: ReparaSizes.hairline,
        ),
        borderRadius: BorderRadius.circular(ReparaRadii.lg),
      ),
      child: Padding(
        padding: const EdgeInsets.all(ReparaSpacing.sm),
        child: SizedBox(
          width: double.infinity,
          child: FotoMiniaturas(
            fotos: fotos,
            onRemover: onRemove,
            onAdicionar: onAdd,
          ),
        ),
      ),
    );
  }
}
