/// Resumo das categorias de um grupo de demandas (anel do cluster, AC-12 e
/// AC-13). Puro: sem Flutter.
library;

/// Ordem de desempate entre categorias com a mesma quantidade. Códigos
/// desconhecidos vêm depois, em ordem alfabética de código.
const List<String> ordemDasCategorias = [
  'BURACO',
  'ESGOTO',
  'POSTE_CAIDO',
  'DEJETO',
];

/// Uma categoria e quantas demandas do grupo pertencem a ela.
final class ParcelaDeCategoria {
  const ParcelaDeCategoria({
    required this.codigo,
    required this.nome,
    required this.quantidade,
  });

  final String codigo;

  /// Nome de exibição da categoria (usado no rótulo semântico).
  final String nome;
  final int quantidade;

  @override
  bool operator ==(Object other) =>
      other is ParcelaDeCategoria &&
      other.codigo == codigo &&
      other.nome == nome &&
      other.quantidade == quantidade;

  @override
  int get hashCode => Object.hash(codigo, nome, quantidade);

  @override
  String toString() => 'ParcelaDeCategoria($codigo, $nome, $quantidade)';
}

/// Conta [codigos] por categoria e ordena por quantidade decrescente; no
/// empate, pela [ordemDasCategorias] e depois pelo código. [nomes] dá o nome
/// de exibição de cada código; sem nome, usa o próprio código.
List<ParcelaDeCategoria> resumoDeCategorias(
  List<String> codigos, {
  Map<String, String> nomes = const {},
}) {
  final contagem = <String, int>{};
  for (final c in codigos) {
    contagem[c] = (contagem[c] ?? 0) + 1;
  }
  int posicao(String codigo) {
    final i = ordemDasCategorias.indexOf(codigo);
    return i < 0 ? ordemDasCategorias.length : i;
  }

  final chaves = contagem.keys.toList()
    ..sort((a, b) {
      final porQuantidade = contagem[b]!.compareTo(contagem[a]!);
      if (porQuantidade != 0) return porQuantidade;
      final porOrdem = posicao(a).compareTo(posicao(b));
      return porOrdem != 0 ? porOrdem : a.compareTo(b);
    });
  return [
    for (final c in chaves)
      ParcelaDeCategoria(
        codigo: c,
        nome: nomes[c] ?? c,
        quantidade: contagem[c]!,
      ),
  ];
}

/// Arco do anel, em graus a partir do topo e no sentido horário.
final class ArcoDoAnel {
  const ArcoDoAnel({
    required this.codigo,
    required this.inicioGraus,
    required this.varreduraGraus,
  });

  final String codigo;
  final double inicioGraus;
  final double varreduraGraus;

  @override
  bool operator ==(Object other) =>
      other is ArcoDoAnel &&
      other.codigo == codigo &&
      other.inicioGraus == inicioGraus &&
      other.varreduraGraus == varreduraGraus;

  @override
  int get hashCode => Object.hash(codigo, inicioGraus, varreduraGraus);

  @override
  String toString() => 'ArcoDoAnel($codigo, $inicioGraus, $varreduraGraus)';
}

/// Divide 360° entre [parcelas] na proporção das quantidades, na ordem dada.
/// Com mais de uma parcela, cada arco termina [separadorGraus] antes do
/// próximo (separador branco); com uma só, o arco fecha o círculo.
List<ArcoDoAnel> arcosDoAnel(
  List<ParcelaDeCategoria> parcelas, {
  double separadorGraus = 2,
}) {
  final total = parcelas.fold<int>(0, (s, p) => s + p.quantidade);
  if (total <= 0) return const [];
  final separador = parcelas.length > 1 ? separadorGraus : 0.0;
  final arcos = <ArcoDoAnel>[];
  var acumulado = 0;
  for (final p in parcelas) {
    final inicio = 360 * acumulado / total;
    acumulado += p.quantidade;
    final fim = 360 * acumulado / total;
    final varredura = fim - inicio - separador;
    arcos.add(
      ArcoDoAnel(
        codigo: p.codigo,
        inicioGraus: inicio,
        varreduraGraus: varredura < 0 ? 0 : varredura,
      ),
    );
  }
  return arcos;
}
