/// Categoria de ocorrência com raio de matching configurado no backend.
final class Categoria {
  const Categoria({
    required this.id,
    required this.codigo,
    required this.nome,
    required this.raioMatchingMetros,
  });

  final int id;
  final String codigo;
  final String nome;
  final int raioMatchingMetros;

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
