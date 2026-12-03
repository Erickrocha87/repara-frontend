import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/features/map/domain/agrupamento.dart';
import 'package:repara/features/map/domain/resumo_de_grupo.dart';
import 'package:repara/features/map/presentation/widgets/category_icon.dart';

/// Cluster de demandas: disco branco com a contagem em ink e anel de 5 dp
/// dividido pelas categorias dos membros (AC-12, AC-13).
///
/// O diâmetro vem de [ConfigAgrupamento.diametroCluster] (44 dp; 38 dp até 9
/// itens) e já inclui o contorno branco de 2 dp. O alvo de toque é no mínimo
/// 48 dp. O widget é centrado na coordenada do centroide: use [boxSizeFor] e
/// `Alignment.center` no `Marker`. O texto ignora o fator de escala do
/// sistema (caixa fixa); a contagem completa está no rótulo semântico.
class ClusterMarker extends StatelessWidget {
  const ClusterMarker({
    required this.count,
    required this.onTap,
    this.segmentos = const [],
    this.abreLeque = false,
    super.key,
  });

  /// Quantidade de demandas agrupadas.
  final int count;

  /// Acionado ao tocar.
  final VoidCallback onTap;

  /// Categorias dos membros, já na ordem do anel (veja [resumoDeCategorias]).
  /// Vazio: anel inteiro na cor da marca e rótulo sem categorias.
  final List<ParcelaDeCategoria> segmentos;

  /// Se o toque abre o leque (rótulo "no mesmo ponto ... Abrir") em vez de
  /// aproximar ("nesta região ... Aproximar").
  final bool abreLeque;

  static const ConfigAgrupamento _config = ConfigAgrupamento();

  /// Largura do anel de categorias.
  static const double larguraAnel = 5;

  /// Contorno branco em volta do anel.
  static const double larguraContorno = 2;

  /// Diâmetro desenhado para [count] membros.
  static double diameterFor(int count) => _config.diametroCluster(count);

  /// Caixa total (alvo de toque) para [count] membros.
  static Size boxSizeFor(int count) {
    final lado = diameterFor(count) < ReparaSizes.minTouchTarget
        ? ReparaSizes.minTouchTarget
        : diameterFor(count);
    return Size.square(lado);
  }

  /// Rótulo semântico (AC-13): contagem, categorias em minúsculas na ordem
  /// do anel unidas por vírgula e "e", e a ação. Sem coordenadas.
  static String semanticLabelFor(
    int count,
    List<ParcelaDeCategoria> segmentos, {
    bool abreLeque = false,
  }) {
    final onde = abreLeque ? 'no mesmo ponto' : 'nesta região';
    final acao = abreLeque ? 'Abrir' : 'Aproximar';
    final nomes = [for (final s in segmentos) s.nome.toLowerCase()];
    final categorias = switch (nomes.length) {
      0 => '',
      1 => ': ${nomes.single}',
      _ => ': ${nomes.sublist(0, nomes.length - 1).join(', ')} e ${nomes.last}',
    };
    return '$count demandas $onde$categorias. $acao';
  }

  @override
  Widget build(BuildContext context) {
    final diametro = diameterFor(count);
    return Semantics(
      label: semanticLabelFor(count, segmentos, abreLeque: abreLeque),
      button: true,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox.fromSize(
          size: boxSizeFor(count),
          child: MediaQuery.withNoTextScaling(
            child: Center(
              child: Container(
                key: const ValueKey('cluster-marker-circle'),
                width: diametro,
                height: diametro,
                decoration: const BoxDecoration(
                  color: ReparaColors.surface,
                  shape: BoxShape.circle,
                  boxShadow: ReparaShadows.marker,
                ),
                child: CustomPaint(
                  key: const ValueKey('cluster-marker-ring'),
                  painter: ClusterRingPainter(arcosDoAnel(segmentos)),
                  child: Padding(
                    padding: const EdgeInsets.all(
                      larguraContorno + larguraAnel + 1,
                    ),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '$count',
                          maxLines: 1,
                          style: ReparaTypography.label.copyWith(
                            color: ReparaColors.ink,
                            fontSize: diametro < _config.clusterDiametro
                                ? 14
                                : 15,
                            height: 1,
                            fontWeight: FontWeight.w800,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pinta o anel de categorias: um arco por [ArcoDoAnel], na cor de
/// [categoriaEstilo], dentro do contorno branco. Sem arcos, um anel inteiro
/// na cor da marca. Os separadores são o fundo branco entre os arcos.
class ClusterRingPainter extends CustomPainter {
  const ClusterRingPainter(this.arcos);

  final List<ArcoDoAnel> arcos;

  static double _rad(double graus) => graus * math.pi / 180;

  @override
  void paint(Canvas canvas, Size size) {
    const largura = ClusterMarker.larguraAnel;
    final raio =
        size.shortestSide / 2 - ClusterMarker.larguraContorno - largura / 2;
    if (raio <= 0) return;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: raio,
    );
    final tinta = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = largura
      ..strokeCap = StrokeCap.butt
      ..isAntiAlias = true;
    if (arcos.isEmpty) {
      canvas.drawCircle(
        rect.center,
        raio,
        tinta..color = ReparaColors.brandPrimary,
      );
      return;
    }
    for (final a in arcos) {
      if (a.varreduraGraus <= 0) continue;
      tinta.color = categoriaEstilo(a.codigo).fg;
      // 0° do domínio é o topo; no canvas, 0 rad aponta para a direita.
      canvas.drawArc(
        rect,
        _rad(a.inicioGraus - 90),
        _rad(a.varreduraGraus),
        false,
        tinta,
      );
    }
  }

  @override
  bool shouldRepaint(ClusterRingPainter oldDelegate) {
    if (oldDelegate.arcos.length != arcos.length) return true;
    for (var i = 0; i < arcos.length; i++) {
      if (oldDelegate.arcos[i] != arcos[i]) return true;
    }
    return false;
  }
}
