import 'dart:typed_data';

import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/report/domain/origem_localizacao.dart';

/// Estado imutável do rascunho de nova ocorrência, só em memória.
///
/// Foto e coordenadas são dado pessoal: nunca são logadas nem persistidas, e
/// [toString] não as expõe.
final class ReportDraftState {
  const ReportDraftState({
    this.fotos = const <Uint8List>[],
    this.categoria,
    this.descricao = '',
    this.coordenada,
    this.coordenadaGps,
    this.precisaoMetros,
    this.origemLocalizacao = OrigemLocalizacao.gps,
  });

  /// De 0 a 5 fotos (`maxFotosPorOcorrencia`) já validadas, na ordem de captura.
  /// Quem troca a lista deve passar por `ReportDraftController`, que valida.
  final List<Uint8List> fotos;
  final Categoria? categoria;
  final String descricao;
  final Coordenada? coordenada;

  /// Leitura original do GPS, preservada quando o pino é ajustado: o limite de
  /// 100 m do ajuste é sempre relativo a ela. Nula em rascunhos montados só
  /// com [coordenada]; use [referenciaGps].
  final Coordenada? coordenadaGps;

  /// Precisão da leitura de GPS, em metros.
  final double? precisaoMetros;
  final OrigemLocalizacao origemLocalizacao;

  /// Cópia com os campos informados trocados; os demais são mantidos.
  ///
  /// Parâmetros nulos significam "manter", então não dá para limpar um campo
  /// anulável passando `null`: use [removerLocalizacao] para tirar a
  /// localização inteira (coordenada, leitura do GPS, precisão e origem, que
  /// volta ao padrão). A lista [fotos] é trocada inteira (uma lista vazia a
  /// esvazia). A categoria só é limpa por um [ReportDraftState] novo
  /// (descartar).
  ReportDraftState copyWith({
    List<Uint8List>? fotos,
    Categoria? categoria,
    String? descricao,
    Coordenada? coordenada,
    Coordenada? coordenadaGps,
    double? precisaoMetros,
    OrigemLocalizacao? origemLocalizacao,
    bool removerLocalizacao = false,
  }) {
    return ReportDraftState(
      fotos: fotos == null ? this.fotos : List<Uint8List>.unmodifiable(fotos),
      categoria: categoria ?? this.categoria,
      descricao: descricao ?? this.descricao,
      coordenada: removerLocalizacao ? null : (coordenada ?? this.coordenada),
      coordenadaGps: removerLocalizacao
          ? null
          : (coordenadaGps ?? this.coordenadaGps),
      precisaoMetros: removerLocalizacao
          ? null
          : (precisaoMetros ?? this.precisaoMetros),
      origemLocalizacao: removerLocalizacao
          ? OrigemLocalizacao.gps
          : (origemLocalizacao ?? this.origemLocalizacao),
    );
  }

  bool get temLocalizacao => coordenada != null;

  /// Leitura do GPS que serve de referência ao ajuste do pino: a original, ou
  /// a coordenada atual se nenhuma leitura foi guardada à parte.
  Coordenada? get referenciaGps => coordenadaGps ?? coordenada;

  /// Verdadeiro se qualquer dado foi preenchido (AC-12: pede confirmação
  /// antes de descartar).
  bool get sujo =>
      fotos.isNotEmpty ||
      categoria != null ||
      descricao.isNotEmpty ||
      coordenada != null;

  bool get temFoto => fotos.isNotEmpty;

  /// Ao menos uma foto, categoria, descrição não vazia e localização
  /// presentes.
  bool get completo =>
      fotos.isNotEmpty &&
      categoria != null &&
      descricao.trim().isNotEmpty &&
      coordenada != null;

  @override
  String toString() =>
      'ReportDraftState('
      'fotos: ${fotos.length}, '
      'categoria: ${categoria?.codigo}, '
      'descricaoVazia: ${descricao.trim().isEmpty}, '
      'temLocalizacao: $temLocalizacao, '
      'origemLocalizacao: ${origemLocalizacao.name}, '
      'sujo: $sujo, '
      'completo: $completo'
      ')';
}
