import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/features/map/application/map_origin_state.dart';
import 'package:repara/features/map/application/map_search_controller.dart';
import 'package:repara/features/map/domain/geocoding_source.dart';
import 'package:repara/features/map/presentation/widgets/map_location_states.dart';
import 'package:repara/features/map/presentation/widgets/map_search_field.dart';
import 'package:repara/features/map/presentation/widgets/map_search_results.dart';

/// Tela "Sem localização" (design m13), dentro da aba Mapa, no lugar do mapa
/// (AC-6): ícone de mapa, "Onde você quer ver os problemas?", o campo
/// "Endereço ou bairro" com os resultados logo abaixo (AC-7), divisor, o botão
/// "Usar minha localização" e a ajuda sobre Configurações.
///
/// Sem fonte de busca o campo aparece desabilitado com a explicação (AC-11).
///
/// Só desenha e avisa. A busca (texto, foco e estado) é a da `MapPage`, com o
/// mesmo `MapSearchController` do mapa; a ação de "Usar minha localização"
/// segue o [motivo] e é decidida pela página. Para serviço desligado e
/// indisponível uma linha curta explica o motivo.
///
/// Privacidade: nem o texto digitado nem a coordenada de um lugar vão para
/// semântica além do próprio campo e dos itens da lista.
class MapNoLocationView extends StatelessWidget {
  const MapNoLocationView({
    super.key,
    required this.motivo,
    required this.tentando,
    required this.onUsarMinhaLocalizacao,
    required this.temBusca,
    required this.busca,
    required this.textoBusca,
    required this.focoBusca,
    required this.onMudarTexto,
    required this.onEnviarBusca,
    required this.onLimparBusca,
    required this.onEscolherLugar,
    required this.onTentarBuscaDeNovo,
  });

  static const usarMinhaLocalizacaoKey = ValueKey('map-no-location-use-mine');

  /// Campo desabilitado quando não há chave de busca (build só de dev, AC-11).
  static const String buscaIndisponivel =
      'Busca de endereço indisponível nesta versão.';

  /// Altura máxima do cartão de resultados (5 lugares de 48 dp e a
  /// atribuição); com texto grande ele rola por dentro.
  static const double alturaMaximaResultados = 6 * ReparaSizes.minTouchTarget;

  final MapMotivoSemLocalizacao motivo;

  /// "Tentar de novo" (motivo indisponível) em andamento: o botão mostra
  /// "Tentando…" e fica desabilitado.
  final bool tentando;
  final VoidCallback onUsarMinhaLocalizacao;

  /// Há fonte de busca (chave configurada); sem ela o campo aparece
  /// desabilitado com [MapNoLocationView.buscaIndisponivel].
  final bool temBusca;
  final MapSearchState busca;
  final TextEditingController textoBusca;
  final FocusNode focoBusca;
  final ValueChanged<String> onMudarTexto;
  final VoidCallback onEnviarBusca;
  final VoidCallback onLimparBusca;
  final ValueChanged<LugarEncontrado> onEscolherLugar;
  final VoidCallback onTentarBuscaDeNovo;

  @override
  Widget build(BuildContext context) {
    final mensagem = MapLocationTexts.mensagem(motivo);
    final emTentativa =
        tentando && motivo == MapMotivoSemLocalizacao.indisponivel;
    final textTheme = Theme.of(context).textTheme;

    return ColoredBox(
      color: ReparaColors.canvas,
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            ReparaSpacing.lg,
            MediaQuery.paddingOf(context).top + ReparaSpacing.xs,
            ReparaSpacing.lg,
            ReparaSpacing.lg,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: constraints.maxHeight.isFinite
                  ? constraints.maxHeight -
                        MediaQuery.paddingOf(context).top -
                        ReparaSpacing.xs -
                        ReparaSpacing.lg
                  : 0,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Align(
                  alignment: Alignment.centerLeft,
                  child: _IconeDoMapa(),
                ),
                const SizedBox(height: _espaco),
                Semantics(
                  header: true,
                  child: Text(
                    MapLocationTexts.semLocalizacaoTitulo,
                    style: textTheme.headlineMedium?.copyWith(
                      color: ReparaColors.ink,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(height: ReparaSpacing.xs),
                Text(
                  MapLocationTexts.semLocalizacaoTexto,
                  style: ReparaTypography.body.copyWith(
                    color: ReparaColors.inkMuted,
                  ),
                ),
                if (temBusca) ...[
                  const SizedBox(height: _espaco),
                  MapSearchField(
                    controller: textoBusca,
                    focusNode: focoBusca,
                    onChanged: onMudarTexto,
                    onSubmitted: onEnviarBusca,
                    onLimpar: onLimparBusca,
                    rotuloDoCampo: MapLocationTexts.campoEndereco,
                    contornado: true,
                  ),
                  if (busca is! BuscaInativa) ...[
                    const SizedBox(height: ReparaSpacing.xs),
                    MapSearchResults(
                      estado: busca,
                      alturaMaxima: alturaMaximaResultados,
                      onEscolher: onEscolherLugar,
                      onTentarDeNovo: onTentarBuscaDeNovo,
                    ),
                  ],
                ] else ...[
                  const SizedBox(height: _espaco),
                  const _CampoIndisponivel(),
                ],
                const SizedBox(height: _espaco),
                const Divider(
                  height: ReparaSizes.hairline,
                  thickness: ReparaSizes.hairline,
                  color: ReparaColors.border,
                ),
                const SizedBox(height: _espaco),
                if (mensagem != null) ...[
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      mensagem,
                      textAlign: TextAlign.center,
                      style: ReparaTypography.bodySmall.copyWith(
                        color: ReparaColors.ink,
                      ),
                    ),
                  ),
                  const SizedBox(height: ReparaSpacing.xs),
                ],
                _BotaoUsarMinhaLocalizacao(
                  tentando: emTentativa,
                  onPressed: onUsarMinhaLocalizacao,
                ),
                const SizedBox(height: ReparaSpacing.xs),
                Text(
                  MapLocationTexts.ajudaConfiguracoes,
                  textAlign: TextAlign.center,
                  style: ReparaTypography.bodySmall.copyWith(
                    color: ReparaColors.inkFaint,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Espaço entre os blocos (design: 18).
  static const double _espaco = 18;
}

/// Campo "Endereço ou bairro" desabilitado (AC-11): sem chave de busca não há
/// fonte de lugares. Anunciado como desabilitado, com a explicação no hint.
class _CampoIndisponivel extends StatelessWidget {
  const _CampoIndisponivel();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      enabled: false,
      label: MapLocationTexts.campoEndereco,
      hint: MapNoLocationView.buscaIndisponivel,
      child: ExcludeSemantics(
        child: Container(
          constraints: const BoxConstraints(
            minHeight: MapSearchField.alturaContornado,
          ),
          padding: const EdgeInsets.symmetric(horizontal: ReparaSpacing.sm),
          decoration: BoxDecoration(
            color: ReparaColors.canvas,
            borderRadius: const BorderRadius.all(
              Radius.circular(ReparaRadii.floating),
            ),
            border: Border.all(
              color: ReparaColors.border,
              width: 1.5,
              strokeAlign: BorderSide.strokeAlignInside,
            ),
          ),
          child: Row(
            children: [
              const Icon(Icons.search, color: ReparaColors.inkFaint),
              const SizedBox(width: ReparaSpacing.xs),
              Expanded(
                child: Text(
                  MapNoLocationView.buscaIndisponivel,
                  style: ReparaTypography.body.copyWith(
                    color: ReparaColors.inkFaint,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Quadrado branco de 56 dp, raio 18, contorno fino, com o ícone do mapa.
class _IconeDoMapa extends StatelessWidget {
  const _IconeDoMapa();

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: ReparaColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: ReparaColors.border,
            width: ReparaSizes.hairline,
          ),
        ),
        child: const Icon(Icons.map_outlined, color: ReparaColors.inkMuted),
      ),
    );
  }
}

/// Botão secundário "Usar minha localização" (fundo branco, contorno, ícone
/// azul). Com [tentando] mostra "Tentando…" e fica desabilitado.
class _BotaoUsarMinhaLocalizacao extends StatelessWidget {
  const _BotaoUsarMinhaLocalizacao({
    required this.tentando,
    required this.onPressed,
  });

  final bool tentando;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      key: MapNoLocationView.usarMinhaLocalizacaoKey,
      onPressed: tentando ? null : onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(ReparaSizes.primaryButtonHeight),
        backgroundColor: ReparaColors.surface,
        foregroundColor: ReparaColors.ink,
        side: const BorderSide(color: ReparaColors.borderStrong),
        shape: const StadiumBorder(),
        textStyle: ReparaTypography.title,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: tentando
                ? const SizedBox.square(
                    dimension: ReparaSpacing.md,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(
                    Icons.my_location,
                    size: ReparaSizes.iconSm,
                    color: ReparaColors.userLocation,
                  ),
          ),
          const SizedBox(width: ReparaSpacing.xs),
          Flexible(
            child: Text(
              tentando
                  ? MapLocationTexts.tentando
                  : MapLocationTexts.usarMinhaLocalizacao,
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}
