import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/core/formatting/data_hora.dart';
import 'package:repara/core/widgets/demo_badge.dart';
import 'package:repara/features/tracking/domain/acompanhamento_demanda.dart';

/// Rótulo pt-BR de [etapa] ("Encaminhada" é o rótulo de
/// `StatusDemanda.emAndamento`, A-13).
String rotuloEtapa(EtapaAcompanhamento etapa) {
  return switch (etapa) {
    EtapaAcompanhamento.aberta => 'Aberta',
    EtapaAcompanhamento.confirmada => 'Confirmada',
    EtapaAcompanhamento.encaminhada => 'Encaminhada',
    EtapaAcompanhamento.resolvida => 'Resolvida',
  };
}

/// Timeline vertical do acompanhamento: Aberta, Confirmada, Encaminhada e
/// Resolvida.
///
/// DEMONSTRAÇÃO (R-2): a etapa Confirmada, o órgão e as datas das etapas
/// seguintes são inventados pelo mock. Por isso a etapa Confirmada (sempre) e
/// cada etapa com órgão (Encaminhada, Resolvida) levam o selo [DemoBadge] ao
/// lado do título, que cobre a data e o órgão dessa linha. A etapa Aberta
/// (a ocorrência do usuário) não leva selo.
///
/// Semântica: cada etapa é um nó único que fala o nome, "etapa atual",
/// "concluída" ou "pendente", a data, o órgão e, nas etapas com selo, "dados
/// de demonstração".
class ProtocolTimeline extends StatelessWidget {
  const ProtocolTimeline({
    super.key,
    required this.passos,
    required this.etapaAtual,
  });

  final List<PassoAcompanhamento> passos;
  final EtapaAcompanhamento etapaAtual;

  static const String pendingText = 'Ainda sem previsão';

  /// Chave de cada etapa (`timeline-aberta`, `timeline-confirmada`...).
  static Key stepKey(EtapaAcompanhamento etapa) =>
      ValueKey('timeline-${etapa.name}');

  /// Rótulo semântico de [passo].
  static String semanticLabel(
    PassoAcompanhamento passo, {
    required EtapaAcompanhamento etapaAtual,
  }) {
    final estado = !passo.alcancada
        ? 'pendente'
        : passo.etapa == etapaAtual
        ? 'etapa atual'
        : 'concluída';
    final data = passo.data;
    final orgao = passo.orgao;
    return [
      '${rotuloEtapa(passo.etapa)}, $estado',
      if (passo.alcancada && data != null) 'em ${formatarDataHora(data)}',
      if (passo.alcancada && orgao != null) 'órgão: $orgao',
      if (_temSelo(passo)) DemoBadge.semanticLabel.toLowerCase(),
    ].join(', ');
  }

  /// O selo cobre o que o mock inventa: a etapa Confirmada (sempre, mesmo
  /// pendente) e os passos com órgão (Encaminhada e Resolvida). A etapa Aberta
  /// é a própria ocorrência do usuário (data de criação) e não leva selo.
  static bool _temSelo(PassoAcompanhamento passo) =>
      passo.etapa == EtapaAcompanhamento.confirmada || passo.orgao != null;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < passos.length; i++)
          _Step(
            key: stepKey(passos[i].etapa),
            passo: passos[i],
            atual: passos[i].etapa == etapaAtual,
            ultimo: i == passos.length - 1,
            proximoAlcancado: i + 1 < passos.length && passos[i + 1].alcancada,
            rotuloSemantico: semanticLabel(passos[i], etapaAtual: etapaAtual),
          ),
      ],
    );
  }
}

({Color fundo, Color destaque}) _coresDaEtapa(EtapaAcompanhamento etapa) {
  return switch (etapa) {
    EtapaAcompanhamento.aberta => (
      fundo: ReparaColors.statusOpenBackground,
      destaque: ReparaColors.statusOpenForeground,
    ),
    EtapaAcompanhamento.confirmada => (
      fundo: ReparaColors.statusResolvedBackground,
      destaque: ReparaColors.statusResolvedForeground,
    ),
    EtapaAcompanhamento.encaminhada => (
      fundo: ReparaColors.statusInProgressBackground,
      destaque: ReparaColors.statusInProgressForeground,
    ),
    EtapaAcompanhamento.resolvida => (
      fundo: ReparaColors.brandSoft,
      destaque: ReparaColors.success,
    ),
  };
}

class _Step extends StatelessWidget {
  const _Step({
    super.key,
    required this.passo,
    required this.atual,
    required this.ultimo,
    required this.proximoAlcancado,
    required this.rotuloSemantico,
  });

  final PassoAcompanhamento passo;
  final bool atual;
  final bool ultimo;
  final bool proximoAlcancado;
  final String rotuloSemantico;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final data = passo.data;
    final orgao = passo.orgao;
    final alcancada = passo.alcancada;

    return Semantics(
      container: true,
      label: rotuloSemantico,
      excludeSemantics: true,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: ReparaSizes.timelineMarker,
              child: Column(
                children: [
                  _Marker(passo: passo, atual: atual),
                  if (!ultimo)
                    Expanded(
                      child: Center(
                        child: SizedBox(
                          width: ReparaSizes.timelineConnector,
                          child: ColoredBox(
                            color: proximoAlcancado
                                ? ReparaColors.brandSoft
                                : ReparaColors.border,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: ReparaSpacing.sm),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(bottom: ultimo ? 0 : ReparaSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: ReparaSpacing.xs,
                      runSpacing: ReparaSpacing.xxs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          rotuloEtapa(passo.etapa),
                          style: ReparaTypography.title.copyWith(
                            color: alcancada
                                ? ReparaColors.ink
                                : ReparaColors.inkMuted,
                          ),
                        ),
                        if (ProtocolTimeline._temSelo(passo)) const DemoBadge(),
                      ],
                    ),
                    const SizedBox(height: ReparaSpacing.xxs),
                    if (!alcancada)
                      Text(
                        ProtocolTimeline.pendingText,
                        style: textTheme.bodyMedium?.copyWith(
                          color: ReparaColors.inkMuted,
                        ),
                      )
                    else ...[
                      if (data != null)
                        Text(
                          formatarDataHora(data),
                          style: textTheme.bodyMedium?.copyWith(
                            color: ReparaColors.inkMuted,
                          ),
                        ),
                      if (orgao != null)
                        Text(
                          orgao,
                          style: textTheme.bodyMedium?.copyWith(
                            color: ReparaColors.inkMuted,
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Marker extends StatelessWidget {
  const _Marker({required this.passo, required this.atual});

  final PassoAcompanhamento passo;
  final bool atual;

  @override
  Widget build(BuildContext context) {
    final cores = _coresDaEtapa(passo.etapa);
    final Widget? conteudo;
    final Color fundo;
    final Color? borda;
    if (!passo.alcancada) {
      fundo = ReparaColors.surfaceMuted;
      borda = ReparaColors.inkMuted;
      conteudo = null;
    } else if (atual) {
      fundo = cores.fundo;
      borda = cores.destaque;
      conteudo = DecoratedBox(
        decoration: BoxDecoration(
          color: cores.destaque,
          shape: BoxShape.circle,
        ),
        child: const SizedBox.square(dimension: ReparaSizes.timelineMarkerDot),
      );
    } else {
      fundo = ReparaColors.brandSoft;
      borda = null;
      conteudo = const Icon(
        Icons.check,
        size: ReparaSizes.iconXs,
        color: ReparaColors.brandPrimary,
      );
    }
    return SizedBox.square(
      dimension: ReparaSizes.timelineMarker,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fundo,
          shape: BoxShape.circle,
          border: borda == null
              ? null
              : Border.all(
                  color: borda,
                  width: ReparaSizes.outlineButtonBorderWidth,
                ),
        ),
        child: Center(child: conteudo),
      ),
    );
  }
}
