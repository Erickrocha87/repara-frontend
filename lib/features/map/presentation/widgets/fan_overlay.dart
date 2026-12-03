import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/core/formatting/plural.dart';
import 'package:repara/features/map/domain/agrupamento.dart';
import 'package:repara/features/map/domain/leque.dart';
import 'package:repara/features/map/presentation/widgets/category_icon.dart';

/// Uma demanda do leque: o que a pílula mostra (sem coordenada).
@immutable
class MembroDoLeque {
  const MembroDoLeque({
    required this.id,
    required this.codigoCategoria,
    required this.nomeCategoria,
    required this.relatos,
  });

  final String id;
  final String codigoCategoria;
  final String nomeCategoria;
  final int relatos;
}

/// Leque aberto sobre o mapa (AC-15, AC-17): linhas do centro a cada pílula,
/// botão central "Fechar e voltar ao grupo" e uma pílula por membro.
///
/// [centro] e [areaVisivel] estão nas coordenadas locais do widget (que cobre
/// o mapa inteiro). As posições vêm de [posicionarLeque] (AC-16); a largura de
/// cada pílula é limitada (nome com reticências) para o conjunto caber na
/// largura de [areaVisivel]. Fora das pílulas e do botão o widget não recebe
/// toque: o véu e o mapa, por baixo, recebem.
///
/// Abre com as pílulas saindo do centro em [duracao]; com
/// `MediaQuery.disableAnimations` aparece já aberto.
class FanOverlay extends StatefulWidget {
  const FanOverlay({
    super.key,
    required this.centro,
    required this.membros,
    required this.areaVisivel,
    required this.onEscolher,
    required this.onFechar,
  });

  final Offset centro;
  final List<MembroDoLeque> membros;
  final Rect areaVisivel;

  /// Toque numa pílula, com o id da demanda.
  final ValueChanged<String> onEscolher;

  /// Toque no botão central.
  final VoidCallback onFechar;

  /// Rótulo (semântica e tooltip) do botão central.
  static const String rotuloFechar = 'Fechar e voltar ao grupo';

  /// Chave do botão central.
  static const Key fecharKey = ValueKey('leque-fechar');

  /// Chave da pílula da demanda [id].
  static Key pilulaKey(String id) => ValueKey('leque-pilula-$id');

  /// Tempo das pílulas saindo do centro.
  static const Duration duracao = Duration(milliseconds: 200);

  /// Diâmetro desenhado do botão central (o alvo é
  /// [ladoDoBotaoCentralDoLeque]).
  static const double diametroBotao = 40;

  /// Altura da cápsula desenhada; a caixa (alvo de toque) tem
  /// [alturaDaPilula].
  static const double alturaDaCapsula = 36;
  static const double alturaDaPilula = ReparaSizes.minTouchTarget;

  /// Limites da largura de uma pílula: acima do máximo o nome ganha
  /// reticências; a largura desce em passos de [_passoDeLargura] até o
  /// conjunto caber, sem passar do mínimo.
  static const double larguraMaximaDaPilula = 168;
  static const double larguraMinimaDaPilula = 64;
  static const double _passoDeLargura = 8;

  /// Margem que [posicionarLeque] deixa nas bordas da área.
  static const double _margem = 8;

  static const double _circulo = 28;
  static const double _respiroEsquerdo = 4;
  static const double _respiroDireito = 12;
  static const double _espacoNome = 7;
  static const double _espacoContagem = 4;

  static final TextStyle estiloNome = ReparaTypography.label.copyWith(
    color: ReparaColors.ink,
    fontSize: 14,
    height: 1.2,
    fontWeight: FontWeight.w700,
    // Explícito: sem ele o `Text` herdaria o espaçamento do tema e ficaria
    // mais largo que a medida de [larguraNatural].
    letterSpacing: 0,
  );

  static final TextStyle estiloContagem = estiloNome.copyWith(
    color: ReparaColors.inkFaint,
  );

  /// Rótulo semântico de uma pílula: "Categoria, N relato(s)".
  static String semanticLabelFor(MembroDoLeque m) =>
      '${m.nomeCategoria}, ${pluralRelatos(m.relatos)}';

  /// Largura natural (sem limite) da pílula de [m]. O texto não escala com o
  /// sistema (caixa fixa, como os pinos); o rótulo semântico leva tudo.
  static double larguraNatural(MembroDoLeque m) =>
      (_larguraSemNome(m) + _medir(m.nomeCategoria, estiloNome)).ceilToDouble();

  /// Largura da pílula de [m] sem o nome (círculo, respiros e contagem): o
  /// limite de largura nunca a corta, para a linha não transbordar.
  static double _larguraSemNome(MembroDoLeque m) {
    var largura = _respiroEsquerdo + _circulo + _espacoNome + _respiroDireito;
    if (m.relatos > 1) {
      largura += _espacoContagem + _medir('${m.relatos}', estiloContagem);
    }
    return largura;
  }

  static double _medir(String texto, TextStyle estilo) {
    final p = TextPainter(
      text: TextSpan(text: texto, style: estilo),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final largura = p.width;
    p.dispose();
    return largura;
  }

  /// Layout do leque para [membros] em volta de [centro]: limita a largura das
  /// pílulas até o conjunto caber na largura de [area] (ou chegar ao mínimo).
  static LayoutDoLeque layoutPara({
    required Offset centro,
    required List<MembroDoLeque> membros,
    required Rect area,
  }) {
    final naturais = {for (final m in membros) m.id: larguraNatural(m)};
    final pisos = {
      for (final m in membros) m.id: _larguraSemNome(m).ceilToDouble(),
    };
    final disponivel = area.width - 2 * _margem;
    var teto = larguraMaximaDaPilula;
    while (true) {
      final layout = posicionarLeque(
        centro: PontoEmTela(centro.dx, centro.dy),
        pilulas: [
          for (final m in membros)
            PilulaDoLeque(
              id: m.id,
              largura: math.max(pisos[m.id]!, math.min(naturais[m.id]!, teto)),
              altura: alturaDaPilula,
            ),
        ],
        areaVisivel: CaixaEmTela(
          esquerda: area.left,
          topo: area.top,
          direita: area.right,
          base: area.bottom,
        ),
        margem: _margem,
      );
      var esquerda = layout.centro.x - ladoDoBotaoCentralDoLeque / 2;
      var direita = layout.centro.x + ladoDoBotaoCentralDoLeque / 2;
      for (final p in layout.posicoes) {
        esquerda = math.min(esquerda, p.caixa.esquerda);
        direita = math.max(direita, p.caixa.direita);
      }
      if (direita - esquerda <= disponivel || teto <= larguraMinimaDaPilula) {
        return layout;
      }
      teto = math.max(larguraMinimaDaPilula, teto - _passoDeLargura);
    }
  }

  @override
  State<FanOverlay> createState() => _FanOverlayState();
}

class _FanOverlayState extends State<FanOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _abertura = AnimationController(
    vsync: this,
    duration: FanOverlay.duracao,
  );
  bool _iniciado = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_iniciado) return;
    _iniciado = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _abertura.value = 1;
    } else {
      _abertura.forward();
    }
  }

  @override
  void dispose() {
    _abertura.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final layout = FanOverlay.layoutPara(
      centro: widget.centro,
      membros: widget.membros,
      area: widget.areaVisivel,
    );
    final porId = {for (final m in widget.membros) m.id: m};
    final centro = Offset(layout.centro.x, layout.centro.y);
    return AnimatedBuilder(
      animation: _abertura,
      builder: (context, _) {
        final t = Curves.easeOut.transform(_abertura.value);
        Offset noTempo(PontoEmTela destino) =>
            Offset.lerp(centro, Offset(destino.x, destino.y), t)!;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _LinhasDoLeque(
                    centro: centro,
                    pontas: [
                      for (final p in layout.posicoes) noTempo(p.centro),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: centro.dx - ladoDoBotaoCentralDoLeque / 2,
              top: centro.dy - ladoDoBotaoCentralDoLeque / 2,
              width: ladoDoBotaoCentralDoLeque,
              height: ladoDoBotaoCentralDoLeque,
              child: _BotaoCentral(onTap: widget.onFechar),
            ),
            for (final p in layout.posicoes)
              Positioned(
                key: FanOverlay.pilulaKey(p.id),
                left: noTempo(p.centro).dx - p.caixa.largura / 2,
                top: noTempo(p.centro).dy - p.caixa.altura / 2,
                width: p.caixa.largura,
                height: p.caixa.altura,
                child: _Pilula(
                  membro: porId[p.id]!,
                  onTap: () => widget.onEscolher(p.id),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Linhas finas do centro até cada pílula.
class _LinhasDoLeque extends CustomPainter {
  const _LinhasDoLeque({required this.centro, required this.pontas});

  final Offset centro;
  final List<Offset> pontas;

  @override
  void paint(Canvas canvas, Size size) {
    final tinta = Paint()
      ..color = ReparaColors.ink.withValues(alpha: 0.35)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (final p in pontas) {
      canvas.drawLine(centro, p, tinta);
    }
  }

  @override
  bool shouldRepaint(_LinhasDoLeque old) {
    if (old.centro != centro || old.pontas.length != pontas.length) {
      return true;
    }
    for (var i = 0; i < pontas.length; i++) {
      if (old.pontas[i] != pontas[i]) return true;
    }
    return false;
  }
}

/// Botão central: círculo ink de 40 dp com anel branco, alvo de 48 dp.
class _BotaoCentral extends StatelessWidget {
  const _BotaoCentral({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      key: FanOverlay.fecharKey,
      label: FanOverlay.rotuloFechar,
      button: true,
      excludeSemantics: true,
      onTap: onTap,
      child: Tooltip(
        message: FanOverlay.rotuloFechar,
        excludeFromSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Center(
            child: Container(
              width: FanOverlay.diametroBotao,
              height: FanOverlay.diametroBotao,
              decoration: BoxDecoration(
                color: ReparaColors.ink,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: ReparaColors.surface.withValues(alpha: 0.9),
                    spreadRadius: 4,
                  ),
                  BoxShadow(
                    color: ReparaColors.ink.withValues(alpha: 0.45),
                    offset: const Offset(0, 6),
                    blurRadius: 14,
                    spreadRadius: -4,
                  ),
                ],
              ),
              child: const Icon(
                Icons.close,
                size: ReparaSizes.iconSm,
                color: ReparaColors.onBrand,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pílula de uma demanda: círculo da categoria, nome (com reticências) e
/// relatos quando > 1. Caixa de 48 dp de altura (alvo de toque).
class _Pilula extends StatelessWidget {
  const _Pilula({required this.membro, required this.onTap});

  final MembroDoLeque membro;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cor = categoriaEstilo(membro.codigoCategoria).fg;
    return Semantics(
      label: FanOverlay.semanticLabelFor(membro),
      button: true,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Center(
          child: MediaQuery.withNoTextScaling(
            child: Container(
              height: FanOverlay.alturaDaCapsula,
              padding: const EdgeInsets.fromLTRB(
                FanOverlay._respiroEsquerdo,
                4,
                FanOverlay._respiroDireito,
                4,
              ),
              decoration: const BoxDecoration(
                color: ReparaColors.surface,
                borderRadius: BorderRadius.all(
                  Radius.circular(FanOverlay.alturaDaCapsula / 2),
                ),
                boxShadow: ReparaShadows.marker,
              ),
              child: Row(
                children: [
                  Container(
                    width: FanOverlay._circulo,
                    height: FanOverlay._circulo,
                    decoration: BoxDecoration(
                      color: cor,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: CategoriaGlyph(
                      codigo: membro.codigoCategoria,
                      size: 18,
                      color: ReparaColors.onBrand,
                    ),
                  ),
                  const SizedBox(width: FanOverlay._espacoNome),
                  Flexible(
                    child: Text(
                      membro.nomeCategoria,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: FanOverlay.estiloNome,
                    ),
                  ),
                  if (membro.relatos > 1)
                    Padding(
                      padding: const EdgeInsets.only(
                        left: FanOverlay._espacoContagem,
                      ),
                      child: Text(
                        '${membro.relatos}',
                        maxLines: 1,
                        style: FanOverlay.estiloContagem,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
