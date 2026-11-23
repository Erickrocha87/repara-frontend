import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/mudanca_status.dart';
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
    required this.relatos,
    required this.distanciaMetros,
    required this.status,
    required this.posicaoMapa,
    required this.criadoEm,
    required this.historico,
    this.enderecoFormatado,
    this.numeroProtocolo,
  });

  final String id;
  final Categoria categoria;

  /// Campo de demo — não existe no backend.
  final String tituloExibicao;

  /// Endereço de demonstração; nulo na API real (não há endereço, Q2). A ficha
  /// então mostra "Local aproximado · N m" e nunca inventa um endereço.
  final String? enderecoFormatado;

  /// Campo de demo — não existe no backend.
  final int relatos;

  /// Campo de demo — não existe no backend.
  final double distanciaMetros;

  final StatusDemanda status;

  /// Campo de demo — não existe no backend.
  final Coordenada posicaoMapa;

  /// Quando a demanda foi criada.
  ///
  /// Fonte: contrato (`demanda.criado_em`); dados do mock.
  final DateTime criadoEm;

  /// Protocolo emitido pela prefeitura; nulo = "Ainda não emitido".
  ///
  /// Fonte: contrato (`demanda.numero_protocolo?`); dados do mock.
  final String? numeroProtocolo;

  /// Mudanças de status, da mais antiga à mais recente.
  ///
  /// Fonte: contrato (`historico_status_demanda`); dados do mock.
  final List<MudancaStatus> historico;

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
          posicaoMapa == other.posicaoMapa &&
          criadoEm == other.criadoEm &&
          numeroProtocolo == other.numeroProtocolo &&
          _mesmoHistorico(historico, other.historico);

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
    criadoEm,
    numeroProtocolo,
    Object.hashAll(historico),
  );

  static bool _mesmoHistorico(List<MudancaStatus> a, List<MudancaStatus> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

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
