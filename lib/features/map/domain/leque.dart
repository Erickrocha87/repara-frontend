/// Layout puro do leque (AC-16): demandas no mesmo ponto abertas em volta
/// dele. Sem Flutter: recebe o centro em pixels de tela, o tamanho de cada
/// pílula e a área visível, e devolve onde desenhar cada pílula.
library;

import 'dart:math' as math;

import 'agrupamento.dart';

/// Raio mínimo do leque, em dp, entre o centro e o centro de cada pílula.
const double raioMinimoDoLeque = 94;

/// Lado do alvo de toque do botão central "Fechar e voltar ao grupo".
const double ladoDoBotaoCentralDoLeque = 48;

/// Uma pílula do leque e o seu tamanho medido, em dp.
final class PilulaDoLeque {
  const PilulaDoLeque({
    required this.id,
    required this.largura,
    required this.altura,
  });

  final String id;
  final double largura;
  final double altura;

  @override
  bool operator ==(Object other) =>
      other is PilulaDoLeque &&
      other.id == id &&
      other.largura == largura &&
      other.altura == altura;

  @override
  int get hashCode => Object.hash(id, largura, altura);

  @override
  String toString() => 'PilulaDoLeque($id, $largura, $altura)';
}

/// Onde desenhar uma pílula: [centro] e [caixa] já deslocados para dentro da
/// área visível.
final class PosicaoNoLeque {
  const PosicaoNoLeque({
    required this.id,
    required this.centro,
    required this.caixa,
  });

  final String id;
  final PontoEmTela centro;
  final CaixaEmTela caixa;

  @override
  bool operator ==(Object other) =>
      other is PosicaoNoLeque &&
      other.id == id &&
      other.centro == centro &&
      other.caixa == caixa;

  @override
  int get hashCode => Object.hash(id, centro, caixa);

  @override
  String toString() => 'PosicaoNoLeque($id, $centro, $caixa)';
}

/// Resultado do layout: o [centro] do botão central (deslocado junto com o
/// conjunto), o [raio] escolhido e as [posicoes] ordenadas por id, que é
/// também a ordem dos ângulos (a primeira no topo, as demais no sentido
/// horário).
final class LayoutDoLeque {
  const LayoutDoLeque({
    required this.centro,
    required this.raio,
    required this.posicoes,
  });

  final PontoEmTela centro;
  final double raio;
  final List<PosicaoNoLeque> posicoes;

  @override
  String toString() =>
      'LayoutDoLeque($centro, $raio, ${posicoes.length} pílulas)';
}

/// Posiciona [pilulas] em volta de [centro] em ângulos iguais, começando no
/// topo e no sentido horário, em ordem de id (independe da ordem de
/// entrada). Usa o menor raio, a partir de [raioMinimo] e em passos de 1 dp,
/// em que nenhuma pílula se sobrepõe a outra nem ao botão central (alvo de
/// [ladoDoBotaoCentral]), com [folga] entre elas. Depois desloca o conjunto
/// inteiro (botão central incluído) para dentro de [areaVisivel] menos
/// [margem]; num eixo em que o conjunto não cabe, centraliza-o na área.
///
/// Lança [ArgumentError] com ids repetidos ou tamanhos não positivos.
LayoutDoLeque posicionarLeque({
  required PontoEmTela centro,
  required List<PilulaDoLeque> pilulas,
  required CaixaEmTela areaVisivel,
  double raioMinimo = raioMinimoDoLeque,
  double ladoDoBotaoCentral = ladoDoBotaoCentralDoLeque,
  double folga = 4,
  double margem = 8,
}) {
  final ordenadas = [...pilulas]..sort((a, b) => a.id.compareTo(b.id));
  for (var i = 0; i < ordenadas.length; i++) {
    final p = ordenadas[i];
    if (p.largura <= 0 || p.altura <= 0) {
      throw ArgumentError.value(p, 'pilulas', 'tamanho deve ser positivo');
    }
    if (i > 0 && ordenadas[i - 1].id == p.id) {
      throw ArgumentError.value(p.id, 'pilulas', 'id repetido');
    }
  }
  if (ordenadas.isEmpty) {
    return LayoutDoLeque(centro: centro, raio: raioMinimo, posicoes: const []);
  }

  final n = ordenadas.length;
  final angulos = [
    for (var i = 0; i < n; i++) -math.pi / 2 + 2 * math.pi * i / n,
  ];

  // Caixas relativas ao centro (0, 0) para o raio [r], já com meia folga de
  // cada lado: duas caixas infladas que não se sobrepõem ficam a [folga].
  List<CaixaEmTela> caixasNoRaio(double r) => [
    for (var i = 0; i < n; i++)
      _caixaCentrada(
        r * math.cos(angulos[i]),
        r * math.sin(angulos[i]),
        ordenadas[i].largura + folga,
        ordenadas[i].altura + folga,
      ),
  ];
  final botao = _caixaCentrada(
    0,
    0,
    ladoDoBotaoCentral + folga,
    ladoDoBotaoCentral + folga,
  );

  bool cabe(List<CaixaEmTela> caixas) {
    for (var i = 0; i < caixas.length; i++) {
      if (caixas[i].sobrepoe(botao)) return false;
      for (var j = i + 1; j < caixas.length; j++) {
        if (caixas[i].sobrepoe(caixas[j])) return false;
      }
    }
    return true;
  }

  // Com ângulos distintos as distâncias crescem com o raio, então sempre há
  // um raio que cabe; o teto só protege contra entradas absurdas.
  var raio = raioMinimo;
  final teto = raioMinimo + 10000;
  var caixas = caixasNoRaio(raio);
  while (!cabe(caixas) && raio < teto) {
    raio += 1;
    caixas = caixasNoRaio(raio);
  }

  // Conjunto (sem folga) relativo ao centro: pílulas e botão central.
  var esquerda = -ladoDoBotaoCentral / 2;
  var topo = -ladoDoBotaoCentral / 2;
  var direita = ladoDoBotaoCentral / 2;
  var base = ladoDoBotaoCentral / 2;
  for (var i = 0; i < n; i++) {
    final x = raio * math.cos(angulos[i]);
    final y = raio * math.sin(angulos[i]);
    esquerda = math.min(esquerda, x - ordenadas[i].largura / 2);
    direita = math.max(direita, x + ordenadas[i].largura / 2);
    topo = math.min(topo, y - ordenadas[i].altura / 2);
    base = math.max(base, y + ordenadas[i].altura / 2);
  }

  final cx = _encaixar(
    centro.x,
    esquerda,
    direita,
    areaVisivel.esquerda + margem,
    areaVisivel.direita - margem,
  );
  final cy = _encaixar(
    centro.y,
    topo,
    base,
    areaVisivel.topo + margem,
    areaVisivel.base - margem,
  );

  return LayoutDoLeque(
    centro: PontoEmTela(cx, cy),
    raio: raio,
    posicoes: [
      for (var i = 0; i < n; i++)
        _posicao(
          ordenadas[i],
          cx + raio * math.cos(angulos[i]),
          cy + raio * math.sin(angulos[i]),
        ),
    ],
  );
}

/// Novo centro num eixo para que [centro] + [ini, fim] fique em [min, max];
/// se não couber, centraliza o conjunto no intervalo.
double _encaixar(
  double centro,
  double ini,
  double fim,
  double min,
  double max,
) {
  if (fim - ini > max - min) return (min + max) / 2 - (ini + fim) / 2;
  if (centro + ini < min) return min - ini;
  if (centro + fim > max) return max - fim;
  return centro;
}

CaixaEmTela _caixaCentrada(double x, double y, double largura, double altura) =>
    CaixaEmTela(
      esquerda: x - largura / 2,
      topo: y - altura / 2,
      direita: x + largura / 2,
      base: y + altura / 2,
    );

PosicaoNoLeque _posicao(PilulaDoLeque p, double x, double y) => PosicaoNoLeque(
  id: p.id,
  centro: PontoEmTela(x, y),
  caixa: _caixaCentrada(x, y, p.largura, p.altura),
);
