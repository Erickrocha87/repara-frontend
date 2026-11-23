import 'dart:typed_data';

import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/report/domain/origem_localizacao.dart';

/// Tamanho máximo da descrição, em unidades UTF-16 (`String.length`), como o
/// servidor conta (`docs/API_CONTRACT.md`, `descricao`: máx. 2000).
const int limiteDescricaoCaracteres = 2000;

/// Corta [texto] em [limiteDescricaoCaracteres], sem partir um par substituto
/// (emoji) ao meio.
String limitarDescricao(String texto) {
  if (texto.length <= limiteDescricaoCaracteres) return texto;
  var fim = limiteDescricaoCaracteres;
  final ultimo = texto.codeUnitAt(fim - 1);
  if (ultimo >= 0xD800 && ultimo <= 0xDBFF) fim--;
  return texto.substring(0, fim);
}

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
    this.origemLocalizacao = OrigemLocalizacao.gps,
    this.localizacaoGps,
    this.fotos = const <Uint8List>[],
  });

  final Categoria? categoria;
  final String descricao;
  final Coordenada? localizacao;
  final double? precisaoGps;

  /// `gps` (leitura direta) ou `ajustada` (pino movido pelo usuário).
  final OrigemLocalizacao origemLocalizacao;

  /// Leitura original do GPS. Só é preenchida quando o pino foi ajustado: o
  /// servidor a usa para conferir o deslocamento (`latitudeGps/longitudeGps`).
  final Coordenada? localizacaoGps;

  /// De 1 a 5 fotos já validadas (JPEG ou PNG).
  final List<Uint8List> fotos;
  final DateTime criadoEm;

  /// Verdadeiro quando o draft contém todos os campos obrigatórios
  /// para submissão: [categoria], [localizacao], [descricao] não vazia e ao
  /// menos uma foto.
  bool get isReadyToSubmit =>
      categoria != null &&
      localizacao != null &&
      descricao.trim().isNotEmpty &&
      fotos.isNotEmpty;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NovaOcorrenciaDraft &&
          runtimeType == other.runtimeType &&
          categoria == other.categoria &&
          descricao == other.descricao &&
          localizacao == other.localizacao &&
          precisaoGps == other.precisaoGps &&
          origemLocalizacao == other.origemLocalizacao &&
          localizacaoGps == other.localizacaoGps &&
          _mesmasFotos(fotos, other.fotos) &&
          criadoEm == other.criadoEm;

  @override
  int get hashCode => Object.hash(
    categoria,
    descricao,
    localizacao,
    precisaoGps,
    origemLocalizacao,
    localizacaoGps,
    criadoEm,
    fotos.length,
    // Só o tamanho de cada foto entra no hash: barato e consistente com `==`.
    Object.hashAll(fotos.map((f) => f.length)),
  );

  static bool _mesmasFotos(List<Uint8List> a, List<Uint8List> b) {
    if (identical(a, b)) {
      return true;
    }
    if (a.length != b.length) {
      return false;
    }
    for (var i = 0; i < a.length; i++) {
      if (identical(a[i], b[i])) {
        continue;
      }
      if (a[i].length != b[i].length) {
        return false;
      }
      for (var j = 0; j < a[i].length; j++) {
        if (a[i][j] != b[i][j]) {
          return false;
        }
      }
    }
    return true;
  }

  @override
  String toString() =>
      'NovaOcorrenciaDraft('
      'categoria: $categoria, '
      'descricaoVazia: ${descricao.trim().isEmpty}, '
      'temLocalizacao: ${localizacao != null}, '
      'fotos: ${fotos.length}, '
      'isReadyToSubmit: $isReadyToSubmit'
      ')';
}
