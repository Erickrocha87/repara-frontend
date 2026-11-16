import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';

/// Read model de UI para demandas próximas exibidas no mapa e na lista.
///
/// ATENÇÃO: os campos marcados como "campo de demo" são dados gerados
/// localmente para demonstração. Esses campos **não existem no backend**
/// e serão removidos ou substituídos quando a integração real for
/// implementada.
final class DemandaProxima {
  const DemandaProxima({
    required this.id,
    required this.categoria,
    required this.tituloExibicao,
    required this.enderecoFormatado,
    required this.relatos,
    required this.distanciaMetros,
    required this.status,
    required this.posicaoMapa,
  });

  final String id;
  final Categoria categoria;

  /// Campo de demo — não existe no backend.
  final String tituloExibicao;

  /// Campo de demo — não existe no backend.
  final String enderecoFormatado;

  /// Campo de demo — não existe no backend.
  final int relatos;

  /// Campo de demo — não existe no backend.
  final double distanciaMetros;

  final StatusDemanda status;

  /// Campo de demo — não existe no backend.
  final Coordenada posicaoMapa;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DemandaProxima &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          categoria == other.categoria &&
          tituloExibicao == other.tituloExibicao &&
          enderecoFormatado == other.enderecoFormatado &&
          relatos == other.relatos &&
          distanciaMetros == other.distanciaMetros &&
          status == other.status &&
          posicaoMapa == other.posicaoMapa;

  @override
  int get hashCode => Object.hash(
    id,
    categoria,
    tituloExibicao,
    enderecoFormatado,
    relatos,
    distanciaMetros,
    status,
    posicaoMapa,
  );

  @override
  String toString() =>
      'DemandaProxima('
      'id: $id, '
      'categoria: $categoria, '
      'tituloExibicao: $tituloExibicao, '
      'status: $status, '
      'distanciaMetros: $distanciaMetros'
      ')';
}
