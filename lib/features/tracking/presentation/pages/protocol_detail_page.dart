import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:repara/app/router/app_routes.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/core/formatting/codigo_protocolo.dart';
import 'package:repara/core/widgets/app_error_view.dart';
import 'package:repara/core/widgets/app_skeleton.dart';
import 'package:repara/core/widgets/copy_code_button.dart';
import 'package:repara/core/widgets/flow_top_bar.dart';
import 'package:repara/core/widgets/primary_button.dart';
import 'package:repara/core/widgets/surface_card.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/application/nearby_demands_state.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/tracking/application/tracking_providers.dart';
import 'package:repara/features/tracking/domain/acompanhamento_demanda.dart';
import 'package:repara/features/tracking/presentation/widgets/protocol_summary_card.dart';
import 'package:repara/features/tracking/presentation/widgets/protocol_timeline.dart';

/// Tela 06 do fluxo: Acompanhamento de um protocolo.
///
/// Abre em tela cheia (sem a bottom nav) pela rota `/protocolos/:codigo`.
/// Mostra o código do protocolo com "Copiar código", o card da demanda com as
/// métricas (relatos, dias em aberto e "#N na fila") e a timeline de etapas.
///
/// - Tudo o que o mock inventa (fila, etapa Confirmada, órgão e datas) vem sem
///   selo visual; a fila some quando a demanda está resolvida.
/// - Estados: carregando (skeleton com semântica), erro curado com "Tentar
///   novamente" (invalida o provider; só a mensagem de `ReparaFailure` é
///   exibida) e sucesso. Código desconhecido é um erro curado como os outros.
/// - "Ver no mapa" abre a aba Mapa (`go`) e, se a demanda do protocolo estiver
///   na lista já carregada do mapa, a seleciona; a seleção abre a ficha da
///   demanda no mapa, como o toque no pino (AC-15). LIMITAÇÃO: a lista do mapa e o
///   registro do acompanhamento vêm de mocks separados; só demandas que o mock
///   do acompanhamento reaproveitou das fixtures (relato somado a uma demanda
///   existente) coincidem. Sem coincidência (ou com o mapa ainda não carregado)
///   o mapa só é aberto, sem selecionar nada.
/// - Privacidade: o código só vai ao clipboard por ação explícita; nada é
///   logado.
class ProtocolDetailPage extends ConsumerWidget {
  const ProtocolDetailPage({required this.codigo, super.key});

  /// Código vindo da rota `/protocolos/:codigo`.
  final String codigo;

  static const codeKey = Key('protocol-code');
  static const copyKey = Key('protocol-copy');
  static const mapKey = Key('protocol-see-on-map');
  static const loadingKey = Key('protocol-loading');

  static const String title = 'Acompanhamento';
  static const String protocolLabel = 'Protocolo';
  static const String copyTooltip = 'Copiar o código do protocolo';
  static const String situationLabel = 'Situação';
  static const String mapLabel = 'Ver no mapa';
  static const String loadingLabel = 'Carregando acompanhamento';
  static const String errorTitle = 'Não foi possível carregar o acompanhamento';
  static const String genericError =
      'Não foi possível carregar o acompanhamento. Tente novamente.';

  /// Abre a aba Mapa; seleciona [demandaId] se ela estiver na lista carregada.
  void _verNoMapa(BuildContext context, WidgetRef ref, String demandaId) {
    final nearby = ref.read(nearbyDemandsControllerProvider).value;
    if (nearby is NearbyDemandsSuccess &&
        nearby.demands.any((d) => d.id == demandaId)) {
      ref
          .read(nearbyDemandsControllerProvider.notifier)
          .selectDemanda(demandaId);
    }
    context.go(AppRoutes.map);
  }

  void _voltar(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.protocolos);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(acompanhamentoProvider(codigo));

    return Scaffold(
      backgroundColor: ReparaColors.canvas,
      body: SafeArea(
        child: Column(
          children: [
            ColoredBox(
              color: ReparaColors.surface,
              child: FlowTopBar(onBack: () => _voltar(context), title: title),
            ),
            const Divider(height: ReparaSizes.hairline),
            Expanded(
              child: async.when(
                loading: () => const _LoadingView(),
                error: (error, _) => AppErrorView(
                  title: errorTitle,
                  message: error is ReparaFailure
                      ? error.message
                      : genericError,
                  isRetrying: async.isLoading,
                  onRetry: () => ref.invalidate(acompanhamentoProvider(codigo)),
                ),
                data: (acompanhamento) => _Content(
                  codigo: codigo,
                  acompanhamento: acompanhamento,
                  onVerNoMapa: () =>
                      _verNoMapa(context, ref, acompanhamento.demandaId),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoadingView extends StatelessWidget {
  const _LoadingView();

  @override
  Widget build(BuildContext context) {
    return const SingleChildScrollView(
      key: ProtocolDetailPage.loadingKey,
      padding: EdgeInsets.all(ReparaSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSkeleton(
            height: ReparaSizes.demandThumbnail,
            semanticLabel: ProtocolDetailPage.loadingLabel,
          ),
          SizedBox(height: ReparaSpacing.md),
          AppSkeleton(height: ReparaSizes.demandThumbnail),
          SizedBox(height: ReparaSpacing.md),
          AppSkeleton(height: ReparaSizes.demandThumbnail),
        ],
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({
    required this.codigo,
    required this.acompanhamento,
    required this.onVerNoMapa,
  });

  final String codigo;
  final AcompanhamentoDemanda acompanhamento;
  final VoidCallback onVerNoMapa;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(ReparaSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  ProtocolDetailPage.protocolLabel.toUpperCase(),
                  style: textTheme.labelMedium?.copyWith(
                    color: ReparaColors.inkMuted,
                    letterSpacing: ReparaSizes.sectionLabelLetterSpacing,
                  ),
                ),
                const SizedBox(height: ReparaSpacing.xxs),
                Semantics(
                  container: true,
                  label: rotuloSemanticoCodigo(codigo),
                  excludeSemantics: true,
                  child: SelectableText(
                    codigo,
                    key: ProtocolDetailPage.codeKey,
                    style: ReparaTypography.h2.copyWith(
                      color: ReparaColors.brandInk,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(height: ReparaSpacing.sm),
                CopyCodeButton(
                  codigo: codigo,
                  buttonKey: ProtocolDetailPage.copyKey,
                  tooltip: ProtocolDetailPage.copyTooltip,
                  foregroundColor: ReparaColors.brandPrimary,
                  borderColor: ReparaColors.brandPrimary,
                  failureColor: ReparaColors.inkMuted,
                ),
              ],
            ),
          ),
          const SizedBox(height: ReparaSpacing.md),
          ProtocolSummaryCard(acompanhamento: acompanhamento),
          const SizedBox(height: ReparaSpacing.md),
          SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    ProtocolDetailPage.situationLabel.toUpperCase(),
                    style: textTheme.labelMedium?.copyWith(
                      color: ReparaColors.inkMuted,
                      letterSpacing: ReparaSizes.sectionLabelLetterSpacing,
                    ),
                  ),
                ),
                const SizedBox(height: ReparaSpacing.md),
                ProtocolTimeline(
                  passos: acompanhamento.timeline,
                  etapaAtual: acompanhamento.etapaAtual,
                ),
              ],
            ),
          ),
          const SizedBox(height: ReparaSpacing.md),
          PrimaryButton(
            key: ProtocolDetailPage.mapKey,
            variant: PrimaryButtonVariant.outline,
            label: ProtocolDetailPage.mapLabel,
            icon: Icons.map_outlined,
            expand: true,
            onPressed: onVerNoMapa,
          ),
        ],
      ),
    );
  }
}
