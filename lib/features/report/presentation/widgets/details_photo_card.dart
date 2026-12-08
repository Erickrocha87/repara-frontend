import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/features/report/presentation/widgets/details_section_label.dart';
import 'package:repara/features/report/presentation/widgets/foto_miniaturas.dart';

/// Fotos do rascunho em Detalhes: cabeçalho "Fotos" com o contador e a faixa de
/// miniaturas com remover e adicionar (AC-18).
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            const Expanded(child: DetailsSectionLabel('Fotos')),
            Semantics(
              liveRegion: true,
              child: Text(
                FotoMiniaturas.contador(fotos.length),
                key: FotoMiniaturas.contadorKey,
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(color: ReparaColors.inkMuted),
              ),
            ),
          ],
        ),
        // A faixa já reserva em cima o espaço do "x" das miniaturas.
        FotoMiniaturas(
          fotos: fotos,
          onRemover: onRemove,
          onAdicionar: onAdd,
          mostrarContador: false,
        ),
      ],
    );
  }
}
