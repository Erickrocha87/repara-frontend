import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';

/// Entidade de domínio que representa uma demanda registrada.
final class Demanda {
  const Demanda({
    required this.id,
    required this.categoria,
    required this.localizacao,
    required this.status,
    required this.criadoEm,
    required this.atualizadoEm,
    this.numeroProtocolo,
    this.encerradoEm,
  });

  final String id;
  final Categoria categoria;
  final Coordenada localizacao;
  final StatusDemanda status;
  final String? numeroProtocolo;
  final DateTime criadoEm;
  final DateTime atualizadoEm;
  final DateTime? encerradoEm;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Demanda &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          categoria == other.categoria &&
          localizacao == other.localizacao &&
          status == other.status &&
          numeroProtocolo == other.numeroProtocolo &&
          criadoEm == other.criadoEm &&
          atualizadoEm == other.atualizadoEm &&
          encerradoEm == other.encerradoEm;

  @override
  int get hashCode => Object.hash(
    id,
    categoria,
    localizacao,
    status,
    numeroProtocolo,
    criadoEm,
    atualizadoEm,
    encerradoEm,
  );

  @override
  String toString() =>
      'Demanda('
      'id: $id, '
      'categoria: $categoria, '
      'localizacao: $localizacao, '
      'status: $status, '
      'numeroProtocolo: $numeroProtocolo, '
      'criadoEm: $criadoEm, '
      'atualizadoEm: $atualizadoEm, '
      'encerradoEm: $encerradoEm'
      ')';
}
