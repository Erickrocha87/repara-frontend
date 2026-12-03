import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/features/map/application/map_origin_state.dart';

/// Textos da tela "Sem localização" (m13, AC-6) e dos cartões flutuantes do
/// mapa. Textos em pt-BR, sem
/// coordenadas.
abstract final class MapLocationTexts {
  /// Linha curta que explica o [motivo] na tela "Sem localização" (m13);
  /// `null` quando o motivo não precisa de explicação (recusou, negada,
  /// negada permanente: a ajuda sobre Configurações já cobre).
  static String? mensagem(MapMotivoSemLocalizacao motivo) => switch (motivo) {
    MapMotivoSemLocalizacao.servicoDesligado =>
      'A localização do aparelho está desligada. Ative-a para ver o mapa onde '
          'você está.',
    MapMotivoSemLocalizacao.indisponivel =>
      'Não foi possível obter sua localização agora.',
    MapMotivoSemLocalizacao.permissaoNegada ||
    MapMotivoSemLocalizacao.permissaoNegadaPermanente ||
    MapMotivoSemLocalizacao.usuarioRecusou => null,
  };

  /// Título do estado "Sem localização" (m13).
  static const String semLocalizacaoTitulo = 'Onde você quer ver os problemas?';
  static const String semLocalizacaoTexto =
      'Digite um endereço ou bairro para abrir o mapa nesse lugar.';
  static const String campoEndereco = 'Endereço ou bairro';
  static const String ajudaConfiguracoes =
      'Se você bloqueou antes, ative em Configurações › Apps › Repara › '
      'Localização.';
  static const String usarMinhaLocalizacao = 'Usar minha localização';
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
  });

  final String rotulo;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    const minimo = Size(ReparaSizes.minTouchTarget, ReparaSizes.minTouchTarget);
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
