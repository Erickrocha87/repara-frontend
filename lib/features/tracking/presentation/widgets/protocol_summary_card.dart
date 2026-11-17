import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/core/widgets/demo_badge.dart';
import 'package:repara/core/widgets/status_chip.dart';
import 'package:repara/core/widgets/surface_card.dart';
import 'package:repara/features/map/presentation/widgets/category_icon.dart';
import 'package:repara/features/tracking/domain/acompanhamento_demanda.dart';

/// Card da demanda no Acompanhamento: categoria, chip de status e as métricas
/// relatos, dias em aberto e "#N na fila".
///
/// A fila é DEMONSTRAÇÃO (R-2): leva [DemoBadge] e some quando a etapa é
/// `resolvida` (não faz sentido haver fila depois de resolvida).
///
/// O STATUS do acompanhamento também é de demonstração: o mock o deriva da
/// etapa inventada pelos dias em aberto (ex.: 14 dias vira "em andamento"), o
/// que pode contradizer o status da mesma demanda no mapa. Por isso o chip
/// leva [DemoBadge] ao lado. Os relatos são a foto do envio (o `RegistroMock`
/// guarda o total no momento do registro e não acompanha relatos de outras
/// pessoas depois) e os dias em aberto seguem a demanda ligada ao protocolo;
/// nenhum dos dois leva selo.
class ProtocolSummaryCard extends StatelessWidget {
  const ProtocolSummaryCard({super.key, required this.acompanhamento});

  final AcompanhamentoDemanda acompanhamento;

  static const statusKey = Key('protocol-status');

  static const queueKey = Key('protocol-queue');
  static const relatosKey = Key('protocol-relatos');
  static const diasKey = Key('protocol-dias');

  /// Se a fila é exibida: só enquanto a demanda não foi resolvida.
  static bool mostraFila(AcompanhamentoDemanda a) =>
      a.etapaAtual != EtapaAcompanhamento.resolvida;

  @override
  Widget build(BuildContext context) {
    final a = acompanhamento;
    final categoria = a.categoria;
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: ReparaSizes.demandThumbnail,
                height: ReparaSizes.demandThumbnail,
                decoration: BoxDecoration(
                  color: ReparaColors.surfaceMuted,
                  borderRadius: BorderRadius.circular(ReparaRadii.md),
                ),
                alignment: Alignment.center,
                child: Icon(
                  categoriaIcon(categoria.codigo),
                  color: categoriaColor(categoria.codigo),
                  size: ReparaSizes.iconSm,
                ),
              ),
              const SizedBox(width: ReparaSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        categoria.nome,
                        style: ReparaTypography.title,
                      ),
                    ),
                    const SizedBox(height: ReparaSpacing.xs),
                    Wrap(
                      key: statusKey,
                      spacing: ReparaSpacing.xs,
                      runSpacing: ReparaSpacing.xxs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        StatusChip(status: a.status),
                        const DemoBadge(),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: ReparaSpacing.md),
          const Divider(height: ReparaSizes.hairline),
          const SizedBox(height: ReparaSpacing.sm),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Metric(
                  key: relatosKey,
                  value: '${a.relatos}',
                  label: a.relatos == 1 ? 'relato' : 'relatos',
                ),
                const _MetricDivider(),
                _Metric(
                  key: diasKey,
                  value: '${a.diasEmAberto}',
                  label: a.diasEmAberto == 1
                      ? 'dia em aberto'
                      : 'dias em aberto',
                ),
                if (mostraFila(a)) ...[
                  const _MetricDivider(),
                  _Metric(
                    key: queueKey,
                    value: '#${a.posicaoNaFila}',
                    label: 'na fila',
                    badge: const DemoBadge(),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricDivider extends StatelessWidget {
  const _MetricDivider();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: ReparaSizes.hairline,
      child: ColoredBox(color: ReparaColors.border),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    super.key,
    required this.value,
    required this.label,
    this.badge,
  });

  final String value;
  final String label;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    final badgeWidget = badge;
    return Expanded(
      child: MergeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: ReparaSpacing.xxs),
          child: Column(
            children: [
              Text(
                value,
                textAlign: TextAlign.center,
                style: ReparaTypography.h2.copyWith(
                  color: ReparaColors.brandInk,
                ),
              ),
              Text(
                label,
                textAlign: TextAlign.center,
                style: ReparaTypography.caption.copyWith(
                  color: ReparaColors.inkMuted,
                ),
              ),
              if (badgeWidget != null) ...[
                const SizedBox(height: ReparaSpacing.xxs),
                badgeWidget,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
