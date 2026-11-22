import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/core/formatting/plural.dart';
import 'package:repara/features/map/presentation/widgets/category_icon.dart';

/// Pino de demanda do mapa: cápsula branca com círculo da categoria, glifo,
/// contagem de relatos (quando > 1) e ponta na coordenada (AC-5).
///
/// Geometria: o conteúdo visível ocupa [visualSize] (56 x 44, igual à caixa
/// de `ConfigAgrupamento`) com a ponta no centro da base. O box total é
/// [boxSize] (56 x 48): os 4 dp extras no topo são só área de toque, para
/// chegar ao mínimo de 48 dp sem alterar a caixa visual usada no
/// agrupamento. Use [markerAlignment] ao criar o `Marker` do flutter_map.
///
/// Selecionado: cápsula preenchida na cor da categoria, escala
/// [selectedScale] ancorada na ponta e anel branco. O widget não controla a
/// ordem de desenho: quem monta a lista de `Marker`s deve colocar o pino
/// selecionado por último para que fique por cima dos demais.
///
/// O texto da contagem ignora o fator de escala do sistema (o pino tem caixa
/// fixa); o rótulo semântico leva a contagem completa.
class DemandMarker extends StatelessWidget {
  const DemandMarker({
    required this.codigoCategoria,
    required this.nomeCategoria,
    required this.relatos,
    required this.onTap,
    this.selected = false,
    super.key,
  });

  /// Caixa total do widget (alvo de toque >= 48 dp).
  static const Size boxSize = Size(56, 48);

  /// Caixa visual, alinhada à `ConfigAgrupamento` padrão (ponta no centro da
  /// base).
  static const Size visualSize = Size(56, 44);

  /// Alinhamento para `Marker.alignment`: a ponta (base central) fica na
  /// coordenada.
  static const Alignment markerAlignment = Alignment.topCenter;

  /// Escala do pino selecionado.
  static const double selectedScale = 1.18;

  static const double _circleSize = 28;
  static const double _capsuleHeight = 36;
  static const double _tipWidth = 12;
  static const double _tipHeight = 8;

  /// `Categoria.codigo` (define cor e glifo).
  final String codigoCategoria;

  /// Nome exibido da categoria, usado no rótulo semântico.
  final String nomeCategoria;

  /// Quantidade de relatos da demanda.
  final int relatos;

  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cor = categoriaEstilo(codigoCategoria).fg;
    final reduzir = MediaQuery.disableAnimationsOf(context);
    final fundo = selected ? cor : ReparaColors.onBrand;
    final circulo = selected ? ReparaColors.onBrand : cor;
    final glifo = selected ? cor : ReparaColors.onBrand;
    final textoContagem = selected ? ReparaColors.onBrand : cor;

    final capsula = Container(
      key: const ValueKey('demand-marker-capsule'),
      height: _capsuleHeight,
      constraints: const BoxConstraints(maxWidth: 56),
      padding: EdgeInsets.fromLTRB(4, 4, relatos > 1 ? 6 : 4, 4),
      decoration: BoxDecoration(
        color: fundo,
        borderRadius: BorderRadius.circular(_capsuleHeight / 2),
        border: selected
            ? Border.all(color: ReparaColors.onBrand, width: 2)
            : null,
        boxShadow: ReparaShadows.marker,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            key: const ValueKey('demand-marker-circle'),
            width: _circleSize,
            height: _circleSize,
            decoration: BoxDecoration(color: circulo, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: CategoriaGlyph(
              codigo: codigoCategoria,
              size: 18,
              color: glifo,
            ),
          ),
          if (relatos > 1)
            Flexible(
              child: Padding(
                padding: const EdgeInsets.only(left: 4),
                child: MediaQuery.withNoTextScaling(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '$relatos',
                      maxLines: 1,
                      style: ReparaTypography.label.copyWith(
                        color: textoContagem,
                        fontSize: 12,
                        height: 1,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    final conteudo = SizedBox.fromSize(
      size: visualSize,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            bottom: 0,
            left: (visualSize.width - _tipWidth) / 2,
            child: SizedBox(
              key: const ValueKey('demand-marker-tip'),
              width: _tipWidth,
              height: _tipHeight,
              child: CustomPaint(painter: _TipPainter(color: fundo)),
            ),
          ),
          Positioned(top: 0, left: 0, right: 0, child: Center(child: capsula)),
        ],
      ),
    );

    return Semantics(
      label: '$nomeCategoria, ${pluralRelatos(relatos)}; Demonstração',
      hint: 'Toque para selecionar esta demanda',
      button: true,
      selected: selected,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox.fromSize(
          size: boxSize,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: AnimatedScale(
              scale: selected ? selectedScale : 1,
              alignment: Alignment.bottomCenter,
              duration: reduzir
                  ? Duration.zero
                  : const Duration(milliseconds: 160),
              curve: Curves.easeOut,
              child: conteudo,
            ),
          ),
        ),
      ),
    );
  }
}

/// Triângulo apontando para baixo; o vértice fica no centro da base do box.
class _TipPainter extends CustomPainter {
  const _TipPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_TipPainter oldDelegate) => oldDelegate.color != color;
}
