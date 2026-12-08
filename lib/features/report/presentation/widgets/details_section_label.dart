import 'package:flutter/material.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';

/// Rótulo de seção de Detalhes ("Fotos", "Categoria", "Local", "Descrição"),
/// anunciado como cabeçalho.
class DetailsSectionLabel extends StatelessWidget {
  const DetailsSectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(text, style: detailsSectionLabelStyle(context)),
    );
  }
}

/// Estilo do rótulo de seção, também usado pelo rótulo da descrição (que não é
/// cabeçalho: faz parte do campo para o leitor de tela).
TextStyle detailsSectionLabelStyle(BuildContext context) => ReparaTypography
    .title
    .copyWith(color: ReparaColors.ink, fontWeight: FontWeight.w700);
