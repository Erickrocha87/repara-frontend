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
    this.foto,
    this.categoria,
    this.descricao = '',
    this.coordenada,
    this.coordenadaGps,
    this.precisaoMetros,
    this.origemLocalizacao = OrigemLocalizacao.gps,
  });

  final Uint8List? foto;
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
  /// anulável passando `null`: use [removerFoto] para tirar a foto e
  /// [removerLocalizacao] para tirar a localização inteira (coordenada, leitura
  /// do GPS, precisão e origem, que volta ao padrão). A categoria só é limpa
  /// por um [ReportDraftState] novo (descartar).
  ReportDraftState copyWith({
    Uint8List? foto,
    bool removerFoto = false,
    Categoria? categoria,
    String? descricao,
    Coordenada? coordenada,
    Coordenada? coordenadaGps,
    double? precisaoMetros,
    OrigemLocalizacao? origemLocalizacao,
    bool removerLocalizacao = false,
  }) {
    return ReportDraftState(
      foto: removerFoto ? null : (foto ?? this.foto),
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
      foto != null ||
      categoria != null ||
      descricao.isNotEmpty ||
      coordenada != null;

  /// Foto, categoria, descrição não vazia e localização presentes.
  bool get completo =>
      foto != null &&
      categoria != null &&
      descricao.trim().isNotEmpty &&
      coordenada != null;

  @override
  String toString() =>
      'ReportDraftState('
      'temFoto: ${foto != null}, '
      'categoria: ${categoria?.codigo}, '
      'descricaoVazia: ${descricao.trim().isEmpty}, '
      'temLocalizacao: $temLocalizacao, '
      'origemLocalizacao: ${origemLocalizacao.name}, '
      'sujo: $sujo, '
      'completo: $completo'
      ')';
}
