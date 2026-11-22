/// Agrupamento puro de pinos do mapa (AC-6). Sem Flutter nem flutter_map:
/// recebe pontos já projetados para pixels de tela e devolve pinos isolados
/// e clusters cujas caixas desenhadas nunca se sobrepõem.
library;

/// Retângulo em pixels de tela. Bordas que apenas se tocam não se sobrepõem.
final class CaixaEmTela {
  const CaixaEmTela({
    required this.esquerda,
    required this.topo,
    required this.direita,
    required this.base,
  });

  final double esquerda;
  final double topo;
  final double direita;
  final double base;

  double get largura => direita - esquerda;
  double get altura => base - topo;

  /// Verdadeiro quando a área da interseção é positiva.
  bool sobrepoe(CaixaEmTela outra) =>
      esquerda < outra.direita &&
      outra.esquerda < direita &&
      topo < outra.base &&
      outra.topo < base;

  @override
  bool operator ==(Object other) =>
      other is CaixaEmTela &&
      other.esquerda == esquerda &&
      other.topo == topo &&
      other.direita == direita &&
      other.base == base;

  @override
  int get hashCode => Object.hash(esquerda, topo, direita, base);

  @override
  String toString() => 'CaixaEmTela($esquerda, $topo, $direita, $base)';
}

/// Ponto em pixels de tela (tipo próprio para manter o domínio puro).
final class PontoEmTela {
  const PontoEmTela(this.x, this.y);

  final double x;
  final double y;

  @override
  bool operator ==(Object other) =>
      other is PontoEmTela && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => 'PontoEmTela($x, $y)';
}

/// Âncora (ponta do pino) de uma demanda, já projetada em pixels de tela.
final class PontoParaAgrupar {
  const PontoParaAgrupar({required this.id, required this.x, required this.y});

  final String id;
  final double x;
  final double y;
}

/// Tamanhos e ancoragem usados para calcular as caixas desenhadas.
///
/// A caixa do pino tem a ponta em `(x, y)`: ocupa
/// `[x - largura * ancoraX, x + largura * (1 - ancoraX)]` na horizontal e
/// `[y - altura * ancoraY, y + altura * (1 - ancoraY)]` na vertical. Os
/// padrões (ponta no centro da base) casam com o `DemandMarker`. O cluster é
/// um círculo (caixa quadrada) centrado no centroide dos membros.
final class ConfigAgrupamento {
  const ConfigAgrupamento({
    this.pinLargura = 56,
    this.pinAltura = 44,
    this.pinAncoraX = 0.5,
    this.pinAncoraY = 1,
    this.clusterDiametro = 44,
    this.clusterDiametroCompacto = 38,
    this.limiteCompacto = 9,
  });

  final double pinLargura;
  final double pinAltura;

  /// Posição da ponta na caixa do pino, fração de 0 a 1 da largura.
  final double pinAncoraX;

  /// Posição da ponta na caixa do pino, fração de 0 a 1 da altura.
  final double pinAncoraY;

  final double clusterDiametro;

  /// Diâmetro usado quando o cluster tem até [limiteCompacto] itens.
  final double clusterDiametroCompacto;
  final int limiteCompacto;

  double diametroCluster(int membros) =>
      membros <= limiteCompacto ? clusterDiametroCompacto : clusterDiametro;
}

/// Item desenhado: pino isolado ou cluster.
sealed class ItemAgrupado {
  const ItemAgrupado();

  /// Caixa efetivamente desenhada.
  CaixaEmTela get limites;

  /// Ids dos membros, em ordem crescente.
  List<String> get ids;
}

final class PinoIsolado extends ItemAgrupado {
  const PinoIsolado({
    required this.id,
    required this.ancora,
    required this.limites,
  });

  final String id;
  final PontoEmTela ancora;

  @override
  final CaixaEmTela limites;

  @override
  List<String> get ids => [id];
}

final class Cluster extends ItemAgrupado {
  const Cluster({
    required this.ids,
    required this.centroide,
    required this.limites,
  });

  /// Ids dos membros, em ordem crescente.
  @override
  final List<String> ids;

  /// Média das âncoras dos membros.
  final PontoEmTela centroide;

  @override
  final CaixaEmTela limites;
}

/// Agrupa [pontos] até que nenhuma caixa desenhada se sobreponha a outra.
///
/// Determinístico e independente da ordem da entrada: os pontos são
/// ordenados por (id, x, y); a cada passo funde-se o par sobreposto com os
/// centros mais próximos (empate: menor índice estável). Cada fusão reduz o
/// número de itens, então termina em no máximo `n - 1` passos. A saída vem
/// ordenada pelo menor membro de cada item. Os ids devem ser únicos.
///
/// Complexidade: O(n^3) no pior caso (até `n - 1` fusões, cada uma varrendo
/// todos os pares). O chamador deve passar apenas pontos dentro da área
/// visível (viewport); o pré-filtro é responsabilidade de quem chama.
List<ItemAgrupado> agruparPinos(
  List<PontoParaAgrupar> pontos, {
  ConfigAgrupamento config = const ConfigAgrupamento(),
}) {
  final ordenados = [...pontos]
    ..sort((a, b) {
      final porId = a.id.compareTo(b.id);
      if (porId != 0) return porId;
      final porX = a.x.compareTo(b.x);
      return porX != 0 ? porX : a.y.compareTo(b.y);
    });

  final itens = <_Item>[
    for (var i = 0; i < ordenados.length; i++)
      _Item.pino(i, ordenados[i], config),
  ];

  while (true) {
    _Item? melhorA;
    _Item? melhorB;
    var melhorDist = double.infinity;
    for (var i = 0; i < itens.length; i++) {
      for (var j = i + 1; j < itens.length; j++) {
        final a = itens[i];
        final b = itens[j];
        if (!a.caixa.sobrepoe(b.caixa)) continue;
        final dx = a.centroX - b.centroX;
        final dy = a.centroY - b.centroY;
        final dist = dx * dx + dy * dy;
        // Itens ficam ordenados por índice estável, então o primeiro par
        // encontrado vence empates.
        if (dist < melhorDist) {
          melhorDist = dist;
          melhorA = a;
          melhorB = b;
        }
      }
    }
    if (melhorA == null || melhorB == null) break;
    itens
      ..remove(melhorA)
      ..remove(melhorB)
      ..add(_Item.fundido(melhorA, melhorB, ordenados, config))
      ..sort((a, b) => a.primeiro.compareTo(b.primeiro));
  }

  return [for (final item in itens) item.paraSaida(ordenados)];
}

final class _Item {
  _Item._({
    required this.membros,
    required this.centroX,
    required this.centroY,
    required this.caixa,
  });

  factory _Item.pino(int indice, PontoParaAgrupar p, ConfigAgrupamento c) {
    final caixa = CaixaEmTela(
      esquerda: p.x - c.pinLargura * c.pinAncoraX,
      topo: p.y - c.pinAltura * c.pinAncoraY,
      direita: p.x + c.pinLargura * (1 - c.pinAncoraX),
      base: p.y + c.pinAltura * (1 - c.pinAncoraY),
    );
    return _Item._(
      membros: [indice],
      centroX: (caixa.esquerda + caixa.direita) / 2,
      centroY: (caixa.topo + caixa.base) / 2,
      caixa: caixa,
    );
  }

  factory _Item.fundido(
    _Item a,
    _Item b,
    List<PontoParaAgrupar> pontos,
    ConfigAgrupamento c,
  ) {
    final membros = [...a.membros, ...b.membros]..sort();
    // Soma em ordem estável de índice: a média não depende da entrada.
    var somaX = 0.0;
    var somaY = 0.0;
    for (final m in membros) {
      somaX += pontos[m].x;
      somaY += pontos[m].y;
    }
    final cx = somaX / membros.length;
    final cy = somaY / membros.length;
    final metade = c.diametroCluster(membros.length) / 2;
    return _Item._(
      membros: membros,
      centroX: cx,
      centroY: cy,
      caixa: CaixaEmTela(
        esquerda: cx - metade,
        topo: cy - metade,
        direita: cx + metade,
        base: cy + metade,
      ),
    );
  }

  /// Índices estáveis dos membros, crescentes.
  final List<int> membros;
  final double centroX;
  final double centroY;
  final CaixaEmTela caixa;

  int get primeiro => membros.first;

  ItemAgrupado paraSaida(List<PontoParaAgrupar> pontos) {
    if (membros.length == 1) {
      final p = pontos[membros.first];
      return PinoIsolado(
        id: p.id,
        ancora: PontoEmTela(p.x, p.y),
        limites: caixa,
      );
    }
    return Cluster(
      ids: [for (final m in membros) pontos[m].id]..sort(),
      centroide: PontoEmTela(centroX, centroY),
      limites: caixa,
    );
  }
}
