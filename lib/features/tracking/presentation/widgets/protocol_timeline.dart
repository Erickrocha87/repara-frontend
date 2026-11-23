import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/core/formatting/data_hora.dart';
import 'package:repara/core/widgets/status_chip.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';
import 'package:repara/features/tracking/domain/etapas_acompanhamento.dart';
import 'package:repara/features/tracking/presentation/etapa_textos.dart';

/// Timeline vertical do acompanhamento, com os passos derivados dos status do
/// backend (Recebido, Em análise, Demanda aberta ou Somado a uma demanda, Em
/// andamento e Resolvida ou Rejeitada). Sem fila nem órgão.
///
/// Semântica: cada etapa é um nó único que fala o nome, "etapa atual",
/// "concluída" ou "pendente" e a data, quando existe.
class ProtocolTimeline extends StatelessWidget {
  const ProtocolTimeline({super.key, required this.passos});

  final List<PassoAcompanhamento> passos;

  static const String pendingText = 'Ainda sem previsão';

  /// Chave de cada etapa (`timeline-recebido`, `timeline-emAnalise`...).
  static Key stepKey(TipoEtapa etapa) => ValueKey('timeline-${etapa.name}');

  /// Rótulo semântico de [passo].
  static String semanticLabel(PassoAcompanhamento passo) {
    final estado = !passo.alcancada
        ? 'pendente'
        : passo.atual
        ? 'etapa atual'
        : 'concluída';
    final data = passo.data;
    return [
      '${rotuloEtapa(passo.tipo)}, $estado',
      if (passo.alcancada && data != null) 'em ${formatarDataHora(data)}',
    ].join(', ');
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < passos.length; i++)
          _Step(
            key: stepKey(passos[i].tipo),
            passo: passos[i],
            ultimo: i == passos.length - 1,
            proximoAlcancado: i + 1 < passos.length && passos[i + 1].alcancada,
            rotuloSemantico: semanticLabel(passos[i]),
          ),
      ],
    );
  }
}

({Color fundo, Color destaque}) _coresDaEtapa(TipoEtapa etapa) {
  final status = switch (etapa) {
    TipoEtapa.recebido ||
    TipoEtapa.emAnalise ||
    TipoEtapa.demandaAberta ||
    TipoEtapa.somadoADemanda => StatusDemanda.aberta,
    TipoEtapa.emAndamento => StatusDemanda.emAndamento,
    TipoEtapa.resolvida => StatusDemanda.resolvida,
    TipoEtapa.rejeitada => StatusDemanda.rejeitada,
  };
  final (fundo, destaque) = statusColors(status);
  return (fundo: fundo, destaque: destaque);
}

class _Step extends StatelessWidget {
  const _Step({
    super.key,
    required this.passo,
    required this.ultimo,
    required this.proximoAlcancado,
    required this.rotuloSemantico,
  });

  final PassoAcompanhamento passo;
  final bool ultimo;
  final bool proximoAlcancado;
  final String rotuloSemantico;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final data = passo.data;
    final alcancada = passo.alcancada;
    final muted = textTheme.bodyMedium?.copyWith(color: ReparaColors.inkMuted);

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
                  _Marker(passo: passo),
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
                    Text(
                      rotuloEtapa(passo.tipo),
                      style: ReparaTypography.title.copyWith(
                        color: alcancada
                            ? ReparaColors.ink
                            : ReparaColors.inkMuted,
                      ),
                    ),
                    const SizedBox(height: ReparaSpacing.xxs),
                    if (!alcancada)
                      Text(ProtocolTimeline.pendingText, style: muted)
                    else if (data != null)
                      Text(formatarDataHora(data), style: muted),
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
  const _Marker({required this.passo});

  final PassoAcompanhamento passo;

  @override
  Widget build(BuildContext context) {
    final cores = _coresDaEtapa(passo.tipo);
    final Widget? conteudo;
    final Color fundo;
    final Color? borda;
    if (!passo.alcancada) {
      fundo = ReparaColors.surfaceMuted;
      borda = ReparaColors.inkMuted;
      conteudo = null;
    } else if (passo.atual) {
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
