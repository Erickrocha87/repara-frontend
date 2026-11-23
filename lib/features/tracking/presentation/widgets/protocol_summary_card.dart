import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/core/formatting/data_hora.dart';
import 'package:repara/core/widgets/status_chip.dart';
import 'package:repara/core/widgets/surface_card.dart';
import 'package:repara/features/map/presentation/widgets/category_icon.dart';
import 'package:repara/features/tracking/domain/acompanhamento_demanda.dart';
import 'package:repara/features/tracking/presentation/etapa_textos.dart';

/// Card do registro no Acompanhamento: categoria, frase da situação, chip do
/// status da demanda (quando existe), número do protocolo da prefeitura
/// (quando existe) e as datas de registro e atualização.
///
/// Só mostra o que o backend informa: sem relatos, dias em aberto, fila nem
/// órgão.
class ProtocolSummaryCard extends StatelessWidget {
  const ProtocolSummaryCard({super.key, required this.acompanhamento});

  final AcompanhamentoDemanda acompanhamento;

  static const statusKey = Key('protocol-status');
  static const situationKey = Key('protocol-situation');
  static const numberKey = Key('protocol-number');
  static const createdKey = Key('protocol-created');
  static const updatedKey = Key('protocol-updated');
  static const mineKey = Key('protocol-mine');

  static const String numberLabel = 'Protocolo da prefeitura';
  static const String createdLabel = 'Registrado em';
  static const String updatedLabel = 'Atualizado em';
  static const String mineText = 'Este registro é seu.';

  @override
  Widget build(BuildContext context) {
    final a = acompanhamento;
    final categoria = a.categoria;
    final statusDemanda = a.statusDemanda;
    final numero = a.numeroProtocolo;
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
                    if (statusDemanda != null) ...[
                      const SizedBox(height: ReparaSpacing.xs),
                      StatusChip(key: statusKey, status: statusDemanda),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: ReparaSpacing.md),
          Text(
            fraseDaSituacao(a.statusOcorrencia, a.statusDemanda),
            key: situationKey,
            style: ReparaTypography.body,
          ),
          const SizedBox(height: ReparaSpacing.md),
          const Divider(height: ReparaSizes.hairline),
          const SizedBox(height: ReparaSpacing.sm),
          if (numero != null)
            _Linha(key: numberKey, rotulo: numberLabel, valor: numero),
          _Linha(
            key: createdKey,
            rotulo: createdLabel,
            valor: formatarDataHora(a.criadoEm),
          ),
          _Linha(
            key: updatedKey,
            rotulo: updatedLabel,
            valor: formatarDataHora(a.atualizadoEm),
          ),
          if (a.minha) ...[
            const SizedBox(height: ReparaSpacing.xs),
            Text(
              mineText,
              key: mineKey,
              style: ReparaTypography.caption.copyWith(
                color: ReparaColors.inkMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Linha extends StatelessWidget {
  const _Linha({super.key, required this.rotulo, required this.valor});

  final String rotulo;
  final String valor;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.only(bottom: ReparaSpacing.xxs),
        child: Wrap(
          spacing: ReparaSpacing.xs,
          children: [
            Text(
              '$rotulo:',
              style: ReparaTypography.bodySmall.copyWith(
                color: ReparaColors.inkMuted,
              ),
            ),
            Text(valor, style: ReparaTypography.bodySmall),
          ],
        ),
      ),
    );
  }
}
