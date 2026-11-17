import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';

/// Ícone e cor de apresentação de uma categoria (pino do mapa e card da
/// lista), indexados por `Categoria.codigo`.
///
/// É um mapeamento puramente visual; códigos desconhecidos usam um ícone
/// genérico de local e a cor da marca. Concentrar os dois num único `switch`
/// evita que pino e card divirjam.
({IconData icon, Color color}) _estiloDaCategoria(String codigo) {
  return switch (codigo) {
    'BURACO' => (icon: Icons.route, color: ReparaColors.markerBuraco),
    'ESGOTO' => (icon: Icons.report, color: ReparaColors.markerEsgoto),
    'DEJETO' => (icon: Icons.delete_outline, color: ReparaColors.markerDejeto),
    'POSTE_CAIDO' ||
    'POSTE' => (icon: Icons.lightbulb_outline, color: ReparaColors.markerPoste),
    _ => (icon: Icons.location_on, color: ReparaColors.brandPrimary),
  };
}

/// Ícone da categoria [codigo].
IconData categoriaIcon(String codigo) => _estiloDaCategoria(codigo).icon;

/// Cor da categoria [codigo] (token `marker.*`, spec §5.1).
Color categoriaColor(String codigo) => _estiloDaCategoria(codigo).color;
