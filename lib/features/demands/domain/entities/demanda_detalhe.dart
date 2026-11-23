import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/mudanca_status.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';

/// Detalhe de uma demanda para a ficha do mapa (`GET /demandas/{id}`).
///
/// Traz o que a lista do mapa não traz: histórico de status e o protocolo da
/// prefeitura. A posição é a arredondada pelo servidor (grade de ~55 m), nunca
/// o ponto exato.
final class DemandaDetalhe {
  const DemandaDetalhe({
    required this.id,
    required this.categoria,
    required this.relatos,
    required this.posicao,
    required this.criadoEm,
    required this.historico,
    this.status,
    this.numeroProtocolo,
    this.encerradoEm,
  });

  final String id;
  final Categoria categoria;

  /// Status atual; nulo quando o servidor manda um valor que o app não
  /// conhece (tolerado, sem falha).
  final StatusDemanda? status;

  final int relatos;

  /// Posição arredondada (dado pessoal: fora de logs e de `toString`).
  final Coordenada posicao;

  final DateTime criadoEm;

  /// Só definido quando a demanda foi resolvida ou rejeitada.
  final DateTime? encerradoEm;

  /// Protocolo da prefeitura; nulo = "Ainda não emitido".
  final String? numeroProtocolo;

  /// Mudanças de status, da mais antiga à mais recente (como o servidor manda).
  /// Entradas com status desconhecido não entram aqui.
  final List<MudancaStatus> historico;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DemandaDetalhe &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          categoria == other.categoria &&
          status == other.status &&
          relatos == other.relatos &&
          posicao == other.posicao &&
          criadoEm == other.criadoEm &&
          encerradoEm == other.encerradoEm &&
          numeroProtocolo == other.numeroProtocolo &&
          _mesmoHistorico(historico, other.historico);

  @override
  int get hashCode => Object.hash(
    id,
    categoria,
    status,
    relatos,
    posicao,
    criadoEm,
    encerradoEm,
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
      'DemandaDetalhe(id: $id, categoria: $categoria, status: $status, '
      'relatos: $relatos, historico: ${historico.length} mudanças)';
}
