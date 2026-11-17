/// Grau de semelhança entre o rascunho e uma demanda já existente.
///
/// UNKNOWN do backend: a regra que define "alta" e "média" não é conhecida.
/// Os valores gerados pelo mock são de demonstração (a UI mostra `DemoBadge`).
enum Semelhanca { alta, media }

/// Demanda ativa já registrada que pode ser o mesmo problema do rascunho.
///
/// ATENÇÃO: regra de semelhança, número de relatos e prazos ("há N dias") são
/// UNKNOWN do backend. Hoje todos os campos vêm do mock e são demonstração;
/// serão revistos quando a integração real existir. Não contém coordenadas,
/// foto nem texto livre do usuário.
final class DemandaSemelhante {
  const DemandaSemelhante({
    required this.id,
    required this.distanciaMetros,
    required this.relatos,
    required this.criadaHaDias,
    required this.semelhanca,
    this.maisProximo = false,
  });

  final String id;

  /// Distância até o local do rascunho, em metros.
  final double distanciaMetros;

  /// Quantidade de relatos já somados à demanda.
  final int relatos;

  /// Idade da demanda, em dias ("há N dias").
  final int criadaHaDias;

  final Semelhanca semelhanca;

  /// Verdadeiro para a demanda mais próxima do rascunho ("Mais próximo").
  final bool maisProximo;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DemandaSemelhante &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          distanciaMetros == other.distanciaMetros &&
          relatos == other.relatos &&
          criadaHaDias == other.criadaHaDias &&
          semelhanca == other.semelhanca &&
          maisProximo == other.maisProximo;

  @override
  int get hashCode => Object.hash(
    id,
    distanciaMetros,
    relatos,
    criadaHaDias,
    semelhanca,
    maisProximo,
  );

  @override
  String toString() =>
      'DemandaSemelhante(id: $id, semelhanca: ${semelhanca.name}, '
      'relatos: $relatos, maisProximo: $maisProximo)';
}
