import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/features/map/application/map_origin_state.dart';

/// Rótulo e texto de cada motivo de o mapa estar na região de demonstração
/// (AC-8, AC-9) e dos demais cartões flutuantes do mapa. Textos em pt-BR, sem
/// coordenadas.
abstract final class MapLocationTexts {
  /// Mensagem do cartão para [motivo]; `null` quando não há mensagem (o
  /// usuário disse "Agora não": o cartão só avisa a região e oferece
  /// [usarMinhaLocalizacao]).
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
    MapMotivoDemonstracao.permissaoNegada => permitir,
    MapMotivoDemonstracao.usuarioRecusou => usarMinhaLocalizacao,
    MapMotivoDemonstracao.permissaoNegadaPermanente => abrirConfiguracoes,
    MapMotivoDemonstracao.servicoDesligado => ativarLocalizacao,
    MapMotivoDemonstracao.indisponivel => tentarDeNovo,
  };

  static const String regiaoDemonstracao =
      'Região de demonstração · Porto Alegre';
  static const String usarMinhaLocalizacao = 'Usar minha localização';
  static const String permitir = 'Permitir localização';
  static const String agoraNao = 'Agora não';
  static const String abrirConfiguracoes = 'Abrir configurações';
  static const String ativarLocalizacao = 'Ativar localização';
  static const String tentarDeNovo = 'Tentar de novo';
  static const String tentando = 'Tentando…';
  static const String aguardando = 'Obtendo sua localização…';

  // Demandas ao redor da origem.
  static const String carregandoDemandas = 'Carregando demandas por perto…';
  static const String vazioTitulo = 'Nenhuma demanda por perto';
  static const String vazioMensagem =
      'Tente outra região ou registre uma nova ocorrência.';
  static const String vazioAcao = 'Registrar';
  static const String erroTitulo = 'Não foi possível carregar as demandas.';
  static const String erroAcao = 'Tentar novamente';
  static const String verTodas = 'Ver todas';

  /// Aviso do filtro sem resultado para a categoria [nome].
  static String semDemandaNaCategoria(String? nome) => nome == null
      ? 'Nenhuma demanda desta categoria por perto'
      : 'Nenhuma demanda de $nome por perto';
}

/// Superfície flutuante dos avisos do mapa (design: raio 16, sombra
/// `floating`). Região viva para leitores de tela.
class MapFloatingCard extends StatelessWidget {
  const MapFloatingCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: ReparaColors.surface,
          borderRadius: BorderRadius.circular(ReparaRadii.floating),
          boxShadow: ReparaShadows.floating,
        ),
        child: Padding(
          padding: const EdgeInsets.all(ReparaSpacing.sm),
          child: child,
        ),
      ),
    );
  }
}

/// Botão de ação de um cartão flutuante (alvo de pelo menos 48 dp).
class _AcaoDoCartao extends StatelessWidget {
  const _AcaoDoCartao({
    super.key,
    required this.rotulo,
    required this.onPressed,
    this.principal = true,
  });

  final String rotulo;
  final VoidCallback? onPressed;
  final bool principal;

  @override
  Widget build(BuildContext context) {
    const minimo = Size(ReparaSizes.minTouchTarget, ReparaSizes.minTouchTarget);
    if (!principal) {
      return TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          minimumSize: minimo,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: Text(rotulo),
      );
    }
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        minimumSize: minimo,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Text(rotulo),
    );
  }
}

/// Cartão flutuante com [mensagem] (e [titulo] opcional) e, se houver
/// [rotuloAcao], uma ação. Serve a carregamento, vazio, erro e filtro sem
/// resultado das demandas.
class MapMessageCard extends StatelessWidget {
  const MapMessageCard({
    super.key,
    required this.mensagem,
    this.titulo,
    this.rotuloAcao,
    this.onAcao,
    this.acaoKey,
  });

  final String mensagem;
  final String? titulo;

  /// Texto da ação; sem ele (ou sem [onAcao]) o cartão não tem botão.
  final String? rotuloAcao;
  final VoidCallback? onAcao;
  final Key? acaoKey;

  @override
  Widget build(BuildContext context) {
    final titulo = this.titulo;
    final rotuloAcao = this.rotuloAcao;
    final onAcao = this.onAcao;
    return MapFloatingCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (titulo != null) ...[
            Text(
              titulo,
              style: ReparaTypography.labelLarge.copyWith(
                color: ReparaColors.ink,
              ),
            ),
            const SizedBox(height: ReparaSpacing.xxs),
          ],
          Text(
            mensagem,
            style: ReparaTypography.bodySmall.copyWith(
              color: titulo == null ? ReparaColors.ink : ReparaColors.inkMuted,
            ),
          ),
          if (rotuloAcao != null && onAcao != null) ...[
            const SizedBox(height: ReparaSpacing.xs),
            _AcaoDoCartao(key: acaoKey, rotulo: rotuloAcao, onPressed: onAcao),
          ],
        ],
      ),
    );
  }
}

/// Cartão sobre o mapa de demonstração com o motivo e as ações do estado
/// (AC-8, AC-9): "Permitir localização" + "Agora não" (permissão negada),
/// "Abrir configurações", "Ativar localização" ou "Tentar de novo". Quem disse
/// "Agora não" vê só o aviso da região e "Usar minha localização".
///
/// Todo botão tem pelo menos 48 dp. Quem o posiciona o põe numa área rolável
/// (tela curta, texto grande).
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
    final mostraAgoraNao = motivo == MapMotivoDemonstracao.permissaoNegada;
    final emTentativa =
        tentando && motivo == MapMotivoDemonstracao.indisponivel;

    return MapFloatingCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            MapLocationTexts.regiaoDemonstracao,
            style: ReparaTypography.labelLarge.copyWith(
              color: ReparaColors.ink,
            ),
          ),
          if (mensagem != null) ...[
            const SizedBox(height: ReparaSpacing.xxs),
            Text(
              mensagem,
              style: ReparaTypography.bodySmall.copyWith(
                color: ReparaColors.inkMuted,
              ),
            ),
          ],
          const SizedBox(height: ReparaSpacing.xs),
          Wrap(
            spacing: ReparaSpacing.xs,
            runSpacing: ReparaSpacing.xxs,
            children: [
              _AcaoDoCartao(
                key: permitirKey,
                onPressed: emTentativa ? null : onAcaoPrincipal,
                rotulo: emTentativa
                    ? MapLocationTexts.tentando
                    : MapLocationTexts.acao(motivo),
              ),
              if (mostraAgoraNao)
                _AcaoDoCartao(
                  key: agoraNaoKey,
                  onPressed: onAgoraNao,
                  rotulo: MapLocationTexts.agoraNao,
                  principal: false,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Fundo neutro enquanto a primeira leitura da localização não chega (AC-11).
/// Não monta mapa nem pede tiles; o aviso é o [MapAwaitingCard].
class MapAwaitingLocation extends StatelessWidget {
  const MapAwaitingLocation({super.key});

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(color: ReparaColors.mapCanvas);
  }
}

/// Cartão "Obtendo sua localização…" (AC-11).
class MapAwaitingCard extends StatelessWidget {
  const MapAwaitingCard({super.key});

  @override
  Widget build(BuildContext context) {
    return const MapMessageCard(mensagem: MapLocationTexts.aguardando);
  }
}
