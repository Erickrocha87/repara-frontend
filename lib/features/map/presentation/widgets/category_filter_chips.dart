import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/map/presentation/widgets/category_icon.dart';

/// Chips de filtro por categoria do mapa (design m02): "Todas" e um chip por
/// categoria, com ponto colorido, seleção única e rolagem horizontal.
///
/// O chip tem 38 dp de altura visual ([ReparaSizes.chipHeight]) e um alvo de
/// toque de pelo menos 48 dp. Com texto grande o chip cresce em vez de cortar o
/// rótulo, e a fileira rola. Cada chip anuncia "selecionado" na semântica.
///
/// Não conhece o estado do filtro: recebe [selecionadaId] (`Categoria.id`;
/// nulo = "Todas") e avisa a escolha por [onSelecionada] (nulo = "Todas").
class CategoryFilterChips extends StatelessWidget {
  const CategoryFilterChips({
    super.key,
    required this.categorias,
    required this.selecionadaId,
    required this.onSelecionada,
    this.padding = const EdgeInsets.symmetric(horizontal: ReparaSpacing.md),
  });

  /// Rótulo do chip que remove o filtro.
  static const String rotuloTodas = 'Todas';

  /// Rótulo semântico do grupo de chips.
  static const String rotuloGrupo = 'Filtrar por categoria';

  /// Chave do chip "Todas".
  static const todasKey = ValueKey('chip-categoria-todas');

  /// Chave do chip da categoria de [id].
  static ValueKey<String> chaveDaCategoria(int id) =>
      ValueKey('chip-categoria-$id');

  final List<Categoria> categorias;
  final int? selecionadaId;
  final ValueChanged<int?> onSelecionada;

  /// Folga nas laterais (a fileira rola por baixo dela).
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: rotuloGrupo,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: padding,
        // A sombra dos chips sai da caixa de 48 dp; não cortá-la.
        clipBehavior: Clip.none,
        child: Row(
          children: [
            _FilterChip(
              key: todasKey,
              rotulo: rotuloTodas,
              selecionado: selecionadaId == null,
              onTap: () => onSelecionada(null),
            ),
            for (final categoria in categorias) ...[
              const SizedBox(width: ReparaSpacing.xs),
              _FilterChip(
                key: chaveDaCategoria(categoria.id),
                rotulo: categoria.nome,
                corDoPonto: categoriaColor(categoria.codigo),
                selecionado: selecionadaId == categoria.id,
                onTap: () => onSelecionada(categoria.id),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    super.key,
    required this.rotulo,
    required this.selecionado,
    required this.onTap,
    this.corDoPonto,
  });

  /// Folga vertical que leva os 38 dp visuais ao alvo de 48 dp.
  static const double _folgaDoAlvo =
      (ReparaSizes.minTouchTarget - ReparaSizes.chipHeight) / 2;

  /// Espaço entre o ponto e o rótulo (design: 7).
  static const double _espacoDoPonto = 7;
  static const double _diametroDoPonto = 10;

  /// Sombra do chip (design: `0 1px 2px` e `0 4px 12px -6px`).
  static const List<BoxShadow> _sombra = [
    BoxShadow(color: Color(0x1F16201D), blurRadius: 2, offset: Offset(0, 1)),
    BoxShadow(
      color: Color(0x3316201D),
      blurRadius: 12,
      spreadRadius: -6,
      offset: Offset(0, 4),
    ),
  ];

  final String rotulo;
  final bool selecionado;
  final VoidCallback onTap;

  /// Cor do ponto; nulo no chip "Todas".
  final Color? corDoPonto;

  @override
  Widget build(BuildContext context) {
    final corDoTexto = selecionado ? ReparaColors.onBrand : ReparaColors.ink;
    final ponto = corDoPonto;
    return Semantics(
      button: true,
      selected: selecionado,
      inMutuallyExclusiveGroup: true,
      label: rotulo,
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: ReparaSizes.minTouchTarget,
            minHeight: ReparaSizes.minTouchTarget,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: _folgaDoAlvo),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(ReparaRadii.pill),
                boxShadow: _sombra,
              ),
              child: Material(
                color: selecionado ? ReparaColors.ink : ReparaColors.surface,
                shape: const StadiumBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onTap,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: ReparaSizes.chipHeight,
                    ),
                    child: Padding(
                      padding: EdgeInsets.only(
                        left: ponto == null
                            ? ReparaSpacing.md
                            : ReparaSpacing.xs + 2,
                        right: ReparaSpacing.md - 2,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (ponto != null) ...[
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: ponto,
                                shape: BoxShape.circle,
                              ),
                              child: const SizedBox.square(
                                dimension: _diametroDoPonto,
                              ),
                            ),
                            const SizedBox(width: _espacoDoPonto),
                          ],
                          Text(
                            rotulo,
                            maxLines: 1,
                            style: ReparaTypography.labelLarge.copyWith(
                              color: corDoTexto,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
