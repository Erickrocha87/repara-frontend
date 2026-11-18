import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/features/map/application/map_origin_state.dart';

/// Rótulo e texto de cada motivo de o mapa estar na região de demonstração
/// (AC-8, AC-9). Textos em pt-BR, sem coordenadas.
abstract final class MapLocationTexts {
  /// Mensagem do cartão para [motivo]; `null` quando não há cartão (o usuário
  /// disse "Agora não").
  static String? mensagem(MapMotivoDemonstracao motivo) => switch (motivo) {
    MapMotivoDemonstracao.permissaoNegada =>
      'Permita a localização para ver o mapa onde você está; só enquanto o '
          'app está aberto',
    MapMotivoDemonstracao.permissaoNegadaPermanente =>
      'A permissão de localização está bloqueada. Abra as configurações para '
          'permitir e ver o mapa onde você está',
    MapMotivoDemonstracao.servicoDesligado =>
      'A localização do aparelho está desligada. Ative-a para ver o mapa onde '
          'você está',
    MapMotivoDemonstracao.indisponivel =>
      'Não foi possível obter sua localização agora',
    MapMotivoDemonstracao.usuarioRecusou => null,
  };

  /// Texto da ação principal do cartão para [motivo].
  static String acao(MapMotivoDemonstracao motivo) => switch (motivo) {
    MapMotivoDemonstracao.permissaoNegada ||
    MapMotivoDemonstracao.usuarioRecusou => permitir,
    MapMotivoDemonstracao.permissaoNegadaPermanente => abrirConfiguracoes,
    MapMotivoDemonstracao.servicoDesligado => ativarLocalizacao,
    MapMotivoDemonstracao.indisponivel => tentarDeNovo,
  };

  static const String permitir = 'Permitir localização';
  static const String agoraNao = 'Agora não';
  static const String abrirConfiguracoes = 'Abrir configurações';
  static const String ativarLocalizacao = 'Ativar localização';
  static const String tentarDeNovo = 'Tentar de novo';
  static const String tentando = 'Tentando…';
  static const String aguardando = 'Obtendo sua localização…';
}

/// Cartão sobre o mapa de demonstração com o motivo e as ações do estado
/// (AC-8, AC-9): "Permitir localização" + "Agora não" (permissão negada),
/// "Abrir configurações", "Ativar localização" ou "Tentar de novo".
///
/// Todo botão tem pelo menos 48 dp. O conteúdo rola se a altura for pequena
/// (tela curta, texto grande); a ação principal também existe no pill.
class MapLocationCard extends StatelessWidget {
  const MapLocationCard({
    super.key,
    required this.motivo,
    required this.tentando,
    required this.onAcaoPrincipal,
    required this.onAgoraNao,
  });

  static const permitirKey = ValueKey('map-location-card-action');
  static const agoraNaoKey = ValueKey('map-location-card-dismiss');

  final MapMotivoDemonstracao motivo;

  /// "Tentar de novo" em andamento (feedback local): botão desabilitado.
  final bool tentando;

  /// Ação principal do [motivo].
  final VoidCallback onAcaoPrincipal;

  /// "Agora não" (só com permissão negada, ainda não permanente).
  final VoidCallback onAgoraNao;

  @override
  Widget build(BuildContext context) {
    final mensagem = MapLocationTexts.mensagem(motivo);
    if (mensagem == null) return const SizedBox.shrink();
    final mostraAgoraNao = motivo == MapMotivoDemonstracao.permissaoNegada;
    final emTentativa =
        tentando && motivo == MapMotivoDemonstracao.indisponivel;

    return Semantics(
      container: true,
      liveRegion: true,
      child: Material(
        color: ReparaColors.surface,
        elevation: 2,
        borderRadius: BorderRadius.circular(ReparaRadii.md),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(ReparaSpacing.sm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                mensagem,
                style: ReparaTypography.bodySmall.copyWith(
                  color: ReparaColors.ink,
                ),
              ),
              const SizedBox(height: ReparaSpacing.xs),
              Wrap(
                spacing: ReparaSpacing.xs,
                runSpacing: ReparaSpacing.xxs,
                children: [
                  FilledButton(
                    key: permitirKey,
                    onPressed: emTentativa ? null : onAcaoPrincipal,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(
                        ReparaSizes.minTouchTarget,
                        ReparaSizes.minTouchTarget,
                      ),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      emTentativa
                          ? MapLocationTexts.tentando
                          : MapLocationTexts.acao(motivo),
                    ),
                  ),
                  if (mostraAgoraNao)
                    TextButton(
                      key: agoraNaoKey,
                      onPressed: onAgoraNao,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(
                          ReparaSizes.minTouchTarget,
                          ReparaSizes.minTouchTarget,
                        ),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(MapLocationTexts.agoraNao),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Fundo neutro com "Obtendo sua localização…" enquanto a primeira leitura não
/// chega (AC-11). Não monta mapa nem pede tiles.
class MapAwaitingLocation extends StatelessWidget {
  const MapAwaitingLocation({super.key});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: ReparaColors.mapCanvas,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(ReparaSpacing.md),
          child: Semantics(
            liveRegion: true,
            container: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Ícone estático (um spinner infinito impediria os testes de
                // assentar e não ajuda leitores de tela).
                const ExcludeSemantics(
                  child: Icon(
                    Icons.my_location,
                    size: ReparaSizes.iconSm,
                    color: ReparaColors.inkMuted,
                  ),
                ),
                const SizedBox(height: ReparaSpacing.xs),
                Text(
                  MapLocationTexts.aguardando,
                  textAlign: TextAlign.center,
                  style: ReparaTypography.bodySmall.copyWith(
                    color: ReparaColors.inkMuted,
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
