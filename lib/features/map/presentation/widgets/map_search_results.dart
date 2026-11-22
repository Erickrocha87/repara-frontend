import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/features/map/application/map_search_controller.dart';
import 'package:repara/features/map/data/map_tile_source.dart';
import 'package:repara/features/map/domain/geocoding_source.dart';

/// Textos da busca de endereço (pt-BR, sem texto digitado nem coordenadas).
abstract final class MapSearchTexts {
  static const String buscando = 'Buscando…';
  static const String vazio = 'Nenhum lugar encontrado';
  static const String tentarDeNovo = 'Tentar de novo';
  static const String semRede =
      'Sem conexão para buscar. Verifique sua internet.';
  static const String limite =
      'Muitas buscas em pouco tempo. Tente de novo em instantes.';
  static const String indisponivel = 'A busca está indisponível no momento.';

  static String erro(GeocodingFailure falha) => switch (falha) {
    GeocodingSemRede() => semRede,
    GeocodingLimiteExcedido() => limite,
    GeocodingIndisponivel() => indisponivel,
  };
}

/// Cartão flutuante com o resultado da busca: carregando, vazio, erro (com
/// "Tentar de novo") ou até 5 lugares, cada um com pelo menos 48 dp.
///
/// Região viva para leitores de tela. A altura é limitada por [alturaMaxima] e
/// o conteúdo rola dentro dela (texto grande, tela curta).
class MapSearchResults extends StatelessWidget {
  const MapSearchResults({
    super.key,
    required this.estado,
    required this.alturaMaxima,
    required this.onEscolher,
    required this.onTentarDeNovo,
  });

  static const retryKey = ValueKey('map-search-retry');
  static ValueKey<String> itemKey(int indice) =>
      ValueKey('map-search-result-$indice');

  final MapSearchState estado;
  final double alturaMaxima;
  final ValueChanged<LugarEncontrado> onEscolher;
  final VoidCallback onTentarDeNovo;

  @override
  Widget build(BuildContext context) {
    final conteudo = switch (estado) {
      BuscaInativa() => null,
      BuscaCarregando() => const _Linha(
        icone: SizedBox.square(
          dimension: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        texto: MapSearchTexts.buscando,
      ),
      BuscaVazia() => const _Linha(
        icone: Icon(Icons.search_off, color: ReparaColors.inkMuted),
        texto: MapSearchTexts.vazio,
      ),
      BuscaComErro(:final falha) => _Linha(
        icone: const Icon(Icons.cloud_off_outlined, color: ReparaColors.error),
        texto: MapSearchTexts.erro(falha),
        acao: TextButton(
          key: retryKey,
          onPressed: onTentarDeNovo,
          style: TextButton.styleFrom(
            minimumSize: const Size(
              ReparaSizes.minTouchTarget,
              ReparaSizes.minTouchTarget,
            ),
          ),
          child: const Text(MapSearchTexts.tentarDeNovo),
        ),
      ),
      BuscaComResultados(:final lugares) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < lugares.length; i++)
            _ItemDeLugar(
              key: itemKey(i),
              lugar: lugares[i],
              onTap: () => onEscolher(lugares[i]),
            ),
          // A resposta do provedor traz a atribuição dele (MapTiler e OSM); é
          // mostrada junto dos resultados.
          Padding(
            padding: const EdgeInsets.fromLTRB(
              ReparaSpacing.sm,
              0,
              ReparaSpacing.sm,
              ReparaSpacing.xs,
            ),
            child: Text(
              kMapTilerAttribution,
              style: ReparaTypography.caption.copyWith(
                color: ReparaColors.inkMuted,
              ),
            ),
          ),
        ],
      ),
    };
    if (conteudo == null) return const SizedBox.shrink();
    return Semantics(
      container: true,
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: ReparaColors.surface,
          borderRadius: BorderRadius.circular(ReparaRadii.floating),
          boxShadow: ReparaShadows.floating,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(ReparaRadii.floating),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: alturaMaxima),
            child: Material(
              type: MaterialType.transparency,
              child: SingleChildScrollView(child: conteudo),
            ),
          ),
        ),
      ),
    );
  }
}

class _Linha extends StatelessWidget {
  const _Linha({required this.icone, required this.texto, this.acao});

  final Widget icone;
  final String texto;
  final Widget? acao;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(ReparaSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(child: icone),
              const SizedBox(width: ReparaSpacing.xs),
              Expanded(
                child: Text(
                  texto,
                  style: ReparaTypography.bodySmall.copyWith(
                    color: ReparaColors.ink,
                  ),
                ),
              ),
            ],
          ),
          ?acao,
        ],
      ),
    );
  }
}

class _ItemDeLugar extends StatelessWidget {
  const _ItemDeLugar({super.key, required this.lugar, required this.onTap});

  final LugarEncontrado lugar;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final rotulo = lugar.descricao.isEmpty
        ? lugar.nome
        : '${lugar.nome}, ${lugar.descricao}';
    return Semantics(
      button: true,
      label: rotulo,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: ReparaSizes.minTouchTarget,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: ReparaSpacing.sm,
              vertical: ReparaSpacing.xs,
            ),
            child: Row(
              children: [
                const Icon(Icons.place_outlined, color: ReparaColors.inkMuted),
                const SizedBox(width: ReparaSpacing.xs),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        lugar.nome,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: ReparaTypography.labelLarge.copyWith(
                          color: ReparaColors.ink,
                        ),
                      ),
                      if (lugar.descricao.isNotEmpty)
                        Text(
                          lugar.descricao,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: ReparaTypography.caption.copyWith(
                            color: ReparaColors.inkMuted,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
