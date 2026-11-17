import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/core/formatting/distance.dart';
import 'package:repara/core/formatting/plural.dart';
import 'package:repara/core/widgets/demo_badge.dart';
import 'package:repara/core/widgets/primary_button.dart';
import 'package:repara/features/demands/domain/entities/demanda_semelhante.dart';

/// Card de uma demanda possivelmente duplicada (tela 04, "Possível
/// duplicidade").
///
/// Todos os números (distância, relatos, idade, semelhança) vêm do mock: a
/// regra de semelhança é UNKNOWN do backend (A-2). Por isso o card sempre
/// carrega o [DemoBadge] (R-2).
///
/// A ação "É o mesmo problema" usa o botão verde (a mais próxima, preenchido)
/// ou o outline; nunca o âmbar, reservado a "registrar novo" (A-12). Com
/// [onSameProblem] nulo o botão fica desabilitado (envio em andamento).
class SimilarDemandCard extends StatelessWidget {
  const SimilarDemandCard({
    super.key,
    required this.demanda,
    required this.titulo,
    required this.onSameProblem,
  });

  final DemandaSemelhante demanda;

  /// Nome da categoria do rascunho (as semelhantes são sempre da mesma
  /// categoria, A-2).
  final String titulo;

  /// Toque em "É o mesmo problema"; nulo desabilita o botão.
  final VoidCallback? onSameProblem;

  static const String sameProblemLabel = 'É o mesmo problema';
  static const String closestLabel = 'Mais próximo';

  /// Chave do botão "É o mesmo problema" da demanda [id].
  static Key sameProblemKey(String id) => ValueKey<String>('similar-same-$id');

  /// Idade da demanda: "hoje", "há 1 dia" ou "há N dias".
  static String idade(int dias) {
    if (dias <= 0) {
      return 'hoje';
    }
    return dias == 1 ? 'há 1 dia' : 'há $dias dias';
  }

  static String _distanciaFalada(DemandaSemelhante demanda) {
    final metros = demanda.distanciaMetros.round();
    return '$metros ${metros == 1 ? 'metro' : 'metros'}';
  }

  /// Rótulo lido pelo botão "É o mesmo problema": com a distância, para a
  /// pessoa distinguir os botões de cards diferentes sem ler o resto do card.
  static String rotuloSemanticoBotao(DemandaSemelhante demanda) =>
      '$sameProblemLabel — a ${_distanciaFalada(demanda)}';

  /// Texto para leitores de tela do bloco de informações do card.
  static String resumoSemantico(DemandaSemelhante demanda) {
    return 'Demanda semelhante a ${_distanciaFalada(demanda)}, '
        '${pluralRelatos(demanda.relatos)}, ${idade(demanda.criadaHaDias)}, '
        'semelhança ${demanda.semelhanca == Semelhanca.alta ? 'alta' : 'média'}'
        '${demanda.maisProximo ? ', mais próximo' : ''}; Demonstração';
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final destaque = demanda.maisProximo;
    final alta = demanda.semelhanca == Semelhanca.alta;
    final registrado = demanda.criadaHaDias <= 0
        ? 'registrado hoje'
        : 'registrado ${idade(demanda.criadaHaDias)}';

    return DecoratedBox(
      decoration: BoxDecoration(
        color: ReparaColors.surface,
        borderRadius: BorderRadius.circular(ReparaRadii.lg),
        border: Border.all(
          color: destaque ? ReparaColors.brandPrimary : ReparaColors.border,
          width: destaque ? ReparaSizes.focusRingWidth : ReparaSizes.hairline,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(ReparaSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              container: true,
              label: resumoSemantico(demanda),
              excludeSemantics: true,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox.square(
                    dimension: ReparaSizes.demandThumbnail,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: ReparaColors.brandSoft,
                        borderRadius: BorderRadius.all(
                          Radius.circular(ReparaRadii.md),
                        ),
                      ),
                      child: Icon(
                        Icons.report_problem_outlined,
                        color: ReparaColors.brandPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: ReparaSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: ReparaSpacing.xs,
                          runSpacing: ReparaSpacing.xxs,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(titulo, style: textTheme.titleSmall),
                            if (destaque)
                              const _Chip(
                                label: closestLabel,
                                background: ReparaColors.brandSoft,
                                foreground: ReparaColors.brandPrimary,
                              ),
                          ],
                        ),
                        const SizedBox(height: ReparaSpacing.xxs),
                        Text(
                          'a ${formatDistance(demanda.distanciaMetros)} daqui '
                          '· $registrado',
                          style: textTheme.bodySmall?.copyWith(
                            color: ReparaColors.inkMuted,
                          ),
                        ),
                        const SizedBox(height: ReparaSpacing.xs),
                        Wrap(
                          spacing: ReparaSpacing.xs,
                          runSpacing: ReparaSpacing.xxs,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _Chip(
                              label: pluralRelatos(demanda.relatos),
                              background: ReparaColors.canvas,
                              foreground: ReparaColors.ink,
                              bordered: true,
                            ),
                            _Chip(
                              label: alta
                                  ? 'semelhança alta'
                                  : 'semelhança média',
                              background: alta
                                  ? ReparaColors.brandSoft
                                  : ReparaColors.surfaceMuted,
                              foreground: alta
                                  ? ReparaColors.brandPrimary
                                  : ReparaColors.inkMuted,
                            ),
                            const DemoBadge(),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: ReparaSpacing.sm),
            Semantics(
              button: true,
              enabled: onSameProblem != null,
              label: rotuloSemanticoBotao(demanda),
              onTap: onSameProblem,
              excludeSemantics: true,
              child: PrimaryButton(
                key: sameProblemKey(demanda.id),
                label: sameProblemLabel,
                variant: destaque
                    ? PrimaryButtonVariant.flow
                    : PrimaryButtonVariant.outline,
                expand: true,
                onPressed: onSameProblem,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.background,
    required this.foreground,
    this.bordered = false,
  });

  final String label;
  final Color background;
  final Color foreground;
  final bool bordered;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(ReparaRadii.sm),
        border: bordered
            ? Border.all(
                color: ReparaColors.border,
                width: ReparaSizes.hairline,
              )
            : null,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: ReparaSpacing.xs,
          vertical: ReparaSpacing.xxs / 2,
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: foreground),
        ),
      ),
    );
  }
}
