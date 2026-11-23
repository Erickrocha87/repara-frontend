/// Categoria de ocorrência.
///
/// O raio de matching é interno do backend e `GET /categorias` não o expõe:
/// só o mock o preenche; na API real fica nulo.
final class Categoria {
  const Categoria({
    required this.id,
    required this.codigo,
    required this.nome,
    this.raioMatchingMetros,
  });

  final int id;
  final String codigo;
  final String nome;
  final int? raioMatchingMetros;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Categoria &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          codigo == other.codigo &&
          nome == other.nome &&
          raioMatchingMetros == other.raioMatchingMetros;

  @override
  int get hashCode => Object.hash(id, codigo, nome, raioMatchingMetros);

  @override
  String toString() =>
      'Categoria(id: $id, codigo: $codigo, nome: $nome, '
      'raioMatchingMetros: $raioMatchingMetros)';
}
