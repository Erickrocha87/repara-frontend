import 'dart:typed_data';

import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';

/// Rascunho local de uma nova ocorrência em processo de preenchimento.
///
/// Este objeto é estado de aplicação — não é payload de API.
/// Será transformado em payload de rede em fase futura quando o backend
/// estiver disponível.
final class NovaOcorrenciaDraft {
  const NovaOcorrenciaDraft({
    required this.descricao,
    required this.criadoEm,
    this.categoria,
    this.localizacao,
    this.precisaoGps,
    this.foto,
  });

  final Categoria? categoria;
  final String descricao;
  final Coordenada? localizacao;
  final double? precisaoGps;
  final Uint8List? foto;
  final DateTime criadoEm;

  /// Verdadeiro quando o draft contém todos os campos obrigatórios
  /// para submissão: [categoria], [localizacao] e [descricao] não vazia.
  bool get isReadyToSubmit =>
      categoria != null && localizacao != null && descricao.trim().isNotEmpty;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NovaOcorrenciaDraft &&
          runtimeType == other.runtimeType &&
          categoria == other.categoria &&
          descricao == other.descricao &&
          localizacao == other.localizacao &&
          precisaoGps == other.precisaoGps &&
          criadoEm == other.criadoEm;

  @override
  int get hashCode =>
      Object.hash(categoria, descricao, localizacao, precisaoGps, criadoEm);

  @override
  String toString() =>
      'NovaOcorrenciaDraft('
      'categoria: $categoria, '
      'descricaoVazia: ${descricao.trim().isEmpty}, '
      'temLocalizacao: ${localizacao != null}, '
      'temFoto: ${foto != null}, '
      'isReadyToSubmit: $isReadyToSubmit'
      ')';
}
