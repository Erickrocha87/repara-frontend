import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/map/presentation/widgets/category_icon.dart';

/// Abre a lista de categorias; devolve a escolhida ou `null` se fechada.
Future<Categoria?> showCategoryPickerSheet(
  BuildContext context, {
  required Categoria? selecionada,
}) {
  return showModalBottomSheet<Categoria>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => CategoryPickerSheet(selecionada: selecionada),
  );
}

/// Bottom sheet com a lista de `categorias()` e seus estados (carregando,
/// erro com "Tentar novamente", vazia, sucesso).
class CategoryPickerSheet extends ConsumerWidget {
  const CategoryPickerSheet({super.key, required this.selecionada});

  static String optionKey(Categoria categoria) =>
      'category-option-${categoria.codigo}';

  final Categoria? selecionada;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final categorias = ref.watch(categoriasProvider);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        ReparaSpacing.md,
        ReparaSpacing.md,
        ReparaSpacing.md,
        ReparaSpacing.xs,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text('Escolha a categoria', style: textTheme.titleLarge),
          ),
          const SizedBox(height: ReparaSpacing.xs),
          Flexible(
            child: categorias.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(ReparaSpacing.xl),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, _) => _Message(
                // Só mensagem tipada; nunca o texto de uma exceção qualquer.
                message: error is ReparaFailure
                    ? error.message
                    : 'Não foi possível carregar as categorias.',
                onRetry: () => ref.invalidate(categoriasProvider),
              ),
              data: (lista) => lista.isEmpty
                  ? const _Message(
                      message: 'Nenhuma categoria disponível no momento.',
                    )
                  : ListView(
                      shrinkWrap: true,
                      children: [
                        for (final categoria in lista)
                          _Option(
                            categoria: categoria,
                            selected: categoria == selecionada,
                          ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({required this.categoria, required this.selected});

  final Categoria categoria;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      key: Key(CategoryPickerSheet.optionKey(categoria)),
      button: true,
      selected: selected,
      child: ListTile(
        minTileHeight: ReparaSizes.minTouchTarget,
        leading: Icon(
          categoriaIcon(categoria.codigo),
          color: categoriaColor(categoria.codigo),
        ),
        title: Text(categoria.nome),
        trailing: selected
            ? const Icon(Icons.check, color: ReparaColors.brandPrimary)
            : null,
        onTap: () => Navigator.of(context).pop(categoria),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final retry = onRetry;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: ReparaSpacing.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(liveRegion: true, child: Text(message)),
          if (retry != null)
            TextButton(
              onPressed: retry,
              style: TextButton.styleFrom(
                minimumSize: const Size.square(ReparaSizes.minTouchTarget),
              ),
              child: const Text('Tentar novamente'),
            ),
        ],
      ),
    );
  }
}
