import 'package:flutter/material.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/map/presentation/widgets/category_icon.dart';

/// Categoria escolhida em Detalhes, com "Alterar".
///
/// Quando [sugerida] é verdadeiro mostra "sugerida automaticamente · confiança
/// 87%". MOCK: não existe classificador de imagem; a sugestão é só a primeira
/// categoria da lista e a confiança é um valor fixo de demonstração.
class DetailsCategoryCard extends StatelessWidget {
  const DetailsCategoryCard({
    super.key,
    required this.categoria,
    required this.sugerida,
    required this.onAlterar,
  });

  /// Confiança exibida da sugestão: valor fixo de demonstração (mock).
  static const String confiancaMock = '87%';

  static const alterarKey = Key('details-change-category');

  final Categoria categoria;

  /// Verdadeiro se a categoria é a sugestão automática (mock) e não uma
  /// escolha do usuário.
  final bool sugerida;
  final VoidCallback onAlterar;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: ReparaColors.brandSoft,
        borderRadius: BorderRadius.circular(ReparaRadii.lg),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: ReparaSpacing.sm,
          vertical: ReparaSpacing.xs,
        ),
        child: Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: categoriaColor(categoria.codigo),
                borderRadius: BorderRadius.circular(ReparaRadii.md),
              ),
              child: SizedBox.square(
                dimension: ReparaSizes.iconTile,
                child: Center(
                  child: CategoriaGlyph(
                    codigo: categoria.codigo,
                    color: ReparaColors.onBrand,
                    size: ReparaSizes.iconSm,
                  ),
                ),
              ),
            ),
            const SizedBox(width: ReparaSpacing.sm),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: ReparaSpacing.xs),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      categoria.nome,
                      style: textTheme.titleMedium?.copyWith(
                        color: ReparaColors.brandInk,
                      ),
                    ),
                    const SizedBox(height: ReparaSpacing.xxs),
                    Text(
                      sugerida
                          ? 'sugerida automaticamente · '
                                'confiança $confiancaMock'
                          : 'escolhida por você',
                      style: textTheme.labelSmall?.copyWith(
                        color: ReparaColors.brandPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            TextButton(
              key: alterarKey,
              onPressed: onAlterar,
              style: TextButton.styleFrom(
                minimumSize: const Size.square(ReparaSizes.minTouchTarget),
              ),
              child: const Text('Alterar'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Categoria ainda sem valor: carregando a lista, falha ao carregá-la ou lista
/// vazia. Nesses casos "Continuar" fica desabilitado.
class DetailsCategoryPlaceholder extends StatelessWidget {
  const DetailsCategoryPlaceholder({
    super.key,
    required this.message,
    this.loading = false,
    this.onRetry,
    this.onChoose,
  });

  static const retryKey = Key('details-category-retry');
  static const chooseKey = Key('details-category-choose');

  final String message;
  final bool loading;
  final VoidCallback? onRetry;

  /// Abre o seletor quando a lista carregou e nada foi escolhido ainda.
  final VoidCallback? onChoose;

  @override
  Widget build(BuildContext context) {
    final retry = onRetry;
    final choose = onChoose;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: ReparaColors.surfaceMuted,
        borderRadius: BorderRadius.circular(ReparaRadii.lg),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: ReparaSpacing.md,
          vertical: ReparaSpacing.xs,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: ReparaSizes.minTouchTarget,
          ),
          child: Row(
            children: [
              if (loading) ...[
                const SizedBox.square(
                  dimension: ReparaSpacing.md,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: ReparaSpacing.sm),
              ],
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    message,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              ),
              if (retry != null)
                TextButton(
                  key: retryKey,
                  onPressed: retry,
                  style: TextButton.styleFrom(
                    minimumSize: const Size.square(ReparaSizes.minTouchTarget),
                  ),
                  child: const Text('Tentar novamente'),
                ),
              if (choose != null)
                TextButton(
                  key: chooseKey,
                  onPressed: choose,
                  style: TextButton.styleFrom(
                    minimumSize: const Size.square(ReparaSizes.minTouchTarget),
                  ),
                  child: const Text('Escolher'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
