import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/core/formatting/plural.dart';
import 'package:repara/core/widgets/app_empty_view.dart';
import 'package:repara/core/widgets/app_error_view.dart';
import 'package:repara/core/widgets/app_skeleton.dart';
import 'package:repara/core/widgets/primary_button.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/application/nearby_demands_state.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/map/presentation/widgets/demand_card.dart';

/// Bottom sheet de demandas próximas, fixado na parte inferior do mapa.
///
/// Abre em ~30% da altura da tela e expande para ~85% via "Ver lista".
/// O conteúdo reage ao estado do [NearbyDemandsController] (loading,
/// sucesso, vazio, erro) e permite selecionar uma demanda (ativa o pino no
/// mapa) ou recarregar em caso de erro.
class NearbyDemandsSheet extends StatelessWidget {
  const NearbyDemandsSheet({
    super.key,
    required this.isExpanded,
    required this.onToggleExpanded,
    required this.onDemandTap,
    required this.onRetry,
  });

  /// Se o sheet está expandido (~85%) ou colapsado (~30%).
  final bool isExpanded;

  /// Acionado para alternar entre colapsado e expandido.
  final VoidCallback onToggleExpanded;

  /// Acionado quando o usuário toca em uma demanda da lista.
  final void Function(DemandaProxima demand) onDemandTap;

  /// Acionado quando o usuário tenta novamente após um erro.
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Consumer(
      builder: (context, ref, child) {
        final state = ref.watch(nearbyDemandsControllerProvider);

        // Se o controller está em AsyncError, renderiza AppErrorView diretamente.
        if (state is AsyncError) {
          return AppErrorView(
            message: state.error.toString(),
            onRetry: () =>
                ref.read(nearbyDemandsControllerProvider.notifier).reload(),
            retryLabel: 'Tentar novamente',
          );
        }

        return _SheetContent(
          asyncState: state.value,
          isExpanded: isExpanded,
          onToggleExpanded: onToggleExpanded,
          onDemandTap: onDemandTap,
          onRetry: onRetry,
          isLoading: state.isLoading,
        );
      },
    );
  }
}

/// Conteúdo do sheet, renderizado conforme o estado de demanda.
class _SheetContent extends StatelessWidget {
  const _SheetContent({
    required this.asyncState,
    required this.isExpanded,
    required this.onToggleExpanded,
    required this.onDemandTap,
    required this.onRetry,
    required this.isLoading,
  });

  final NearbyDemandsState? asyncState;
  final bool isExpanded;
  final VoidCallback onToggleExpanded;
  final void Function(DemandaProxima demand) onDemandTap;
  final VoidCallback onRetry;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Handle (arrastar para recolher / expandir).
        GestureDetector(
          onVerticalDragUpdate: (details) {
            // Deixa o ListView rolar quando o usuário arrasta no conteúdo;
            // o redimensionamento é controlado pelo botão "Ver lista".
          },
          child: Container(
            width: 36,
            height: 4,
            margin: const EdgeInsets.only(top: ReparaSpacing.xs),
            decoration: BoxDecoration(
              color: scheme.outlineVariant,
              borderRadius: BorderRadius.circular(ReparaRadii.pill),
            ),
          ),
        ),
        const SizedBox(height: ReparaSpacing.sm),
        // Cabeçalho: título, contagem e "Ver lista".
        _Header(
          isExpanded: isExpanded,
          onToggleExpanded: onToggleExpanded,
          demandCount: _demandCount(asyncState),
        ),
        const SizedBox(height: ReparaSpacing.sm),
        // Divider fino.
        Container(
          height: ReparaSizes.hairline,
          width: double.infinity,
          color: ReparaColors.border,
          margin: const EdgeInsets.symmetric(horizontal: ReparaSpacing.md),
        ),
        const SizedBox(height: ReparaSpacing.sm),
        // Conteúdo rolável.
        Expanded(child: _buildContent(context)),
      ],
    );
  }

  Widget _buildContent(BuildContext context) {
    if (isLoading) {
      return const _SheetLoading();
    }

    switch (asyncState) {
      case null:
      case NearbyDemandsLoading():
        return const _SheetLoading();
      case final NearbyDemandsSuccess s:
        return _DemandList(
          demands: s.demands,
          selectedId: s.selectedId,
          onDemandTap: onDemandTap,
        );
      case NearbyDemandsEmpty():
        return const _SheetEmpty();
      case final NearbyDemandsError s:
        return _SheetError(failure: s.failure, onRetry: onRetry);
    }
  }

  int _demandCount(NearbyDemandsState? state) {
    if (state is NearbyDemandsSuccess) return state.demands.length;
    return 0;
  }
}

/// Cabeçalho do sheet: handle visual, título com contagem e "Ver lista".
class _Header extends StatelessWidget {
  const _Header({
    required this.isExpanded,
    required this.onToggleExpanded,
    required this.demandCount,
  });

  final bool isExpanded;
  final VoidCallback onToggleExpanded;
  final int demandCount;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: ReparaSpacing.md),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${pluralDemandas(demandCount)} por perto',
                  style: ReparaTypography.h3.copyWith(
                    color: ReparaColors.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: ReparaSpacing.xxs),
                Text(
                  isExpanded
                      ? 'Toque num card para destacar o pino no mapa'
                      : 'Toque em “Ver lista” para ver todas',
                  style: ReparaTypography.caption.copyWith(
                    color: ReparaColors.inkMuted,
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: onToggleExpanded,
            child: Text(
              isExpanded ? 'Ver menos' : 'Ver lista',
              style: ReparaTypography.labelLarge.copyWith(
                color: ReparaColors.brandPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Lista rolável de cards de demanda.
class _DemandList extends StatelessWidget {
  const _DemandList({
    required this.demands,
    required this.selectedId,
    required this.onDemandTap,
  });

  final List<DemandaProxima> demands;
  final String? selectedId;
  final void Function(DemandaProxima demand) onDemandTap;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: ReparaSpacing.md),
      itemCount: demands.length,
      separatorBuilder: (_, __) => const SizedBox(height: ReparaSpacing.xs),
      itemBuilder: (context, index) {
        final demand = demands[index];
        return DemandCard(
          demand: demand,
          selected: selectedId == demand.id,
          onTap: () => onDemandTap(demand),
        );
      },
    );
  }
}

/// Estado de carregamento do sheet (skeletons).
class _SheetLoading extends StatelessWidget {
  const _SheetLoading();

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: ReparaSpacing.md),
      itemCount: 6,
      separatorBuilder: (_, __) => const SizedBox(height: ReparaSpacing.xs),
      itemBuilder: (_, __) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppSkeleton(
            width: ReparaSizes.iconTile * 1.6,
            height: ReparaSizes.iconTile * 1.6,
            borderRadius: BorderRadius.circular(ReparaRadii.md),
          ),
          const SizedBox(height: ReparaSpacing.md),
          AppSkeleton(width: double.infinity, height: ReparaSpacing.md),
          const SizedBox(height: ReparaSpacing.xxs),
          AppSkeleton(width: 200, height: ReparaSpacing.sm),
          const SizedBox(height: ReparaSpacing.sm),
          AppSkeleton(
            width: 120,
            height: ReparaSizes.statusChipHeight,
            borderRadius: BorderRadius.circular(ReparaRadii.pill),
          ),
        ],
      ),
    );
  }
}

/// Estado vazio — nenhuma demanda encontrada na região.
class _SheetEmpty extends StatelessWidget {
  const _SheetEmpty();

  @override
  Widget build(BuildContext context) {
    return AppEmptyView(
      title: 'Nenhuma demanda por perto',
      message: 'Tente outra região ou registre uma nova ocorrência.',
      icon: Icons.inbox_outlined,
      action: PrimaryButton(
        label: 'Registrar',
        onPressed: null, // navegação tratada pelo CTA do mapa
      ),
    );
  }
}

/// Estado de erro com botão de retry.
class _SheetError extends StatelessWidget {
  const _SheetError({required this.failure, required this.onRetry});

  final ReparaFailure failure;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return AppErrorView(
      message: failure.message,
      onRetry: onRetry,
      retryLabel: 'Tentar novamente',
    );
  }
}
