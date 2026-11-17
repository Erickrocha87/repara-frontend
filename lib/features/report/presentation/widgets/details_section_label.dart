import 'package:flutter/material.dart';
import 'package:repara/app/theme/tokens.dart';

/// Rótulo de seção de Detalhes ("Categoria", "Local"), anunciado como cabeçalho.
class DetailsSectionLabel extends StatelessWidget {
  const DetailsSectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(
        text.toUpperCase(),
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: ReparaColors.inkMuted,
          letterSpacing: ReparaSizes.sectionLabelLetterSpacing,
        ),
      ),
    );
  }
}
