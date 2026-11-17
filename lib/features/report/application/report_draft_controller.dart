import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/report/application/report_draft_state.dart';
import 'package:repara/features/report/domain/origem_localizacao.dart';

/// Guarda o rascunho da nova ocorrência durante as etapas do fluxo.
///
/// O estado vive no provider, não nas telas: voltar entre etapas não perde
/// nada (AC-15). Nada é persistido nem logado (R-3).
class ReportDraftController extends Notifier<ReportDraftState> {
  @override
  ReportDraftState build() => const ReportDraftState();

  /// Define (ou substitui) a foto, mantida só em memória.
  void definirFoto(Uint8List bytes) {
    state = state.copyWith(foto: bytes);
  }

  /// Remove só a foto ("Refazer foto"); o restante do rascunho é mantido.
  void limparFoto() {
    state = state.copyWith(removerFoto: true);
  }

  void definirCategoria(Categoria categoria) {
    state = state.copyWith(categoria: categoria);
  }

  void definirDescricao(String descricao) {
    state = state.copyWith(descricao: descricao);
  }

  /// Registra a leitura do GPS (origem [OrigemLocalizacao.gps]).
  void definirLocalizacao(Coordenada coordenada, double precisaoMetros) {
    state = state.copyWith(
      coordenada: coordenada,
      precisaoMetros: precisaoMetros,
      origemLocalizacao: OrigemLocalizacao.gps,
    );
  }

  /// Registra um ajuste manual do pino (origem
  /// [OrigemLocalizacao.ajustada]); a precisão do GPS é preservada.
  void ajustarLocalizacao(Coordenada coordenada) {
    state = state.copyWith(
      coordenada: coordenada,
      origemLocalizacao: OrigemLocalizacao.ajustada,
    );
  }

  /// Limpa todo o rascunho (descartar ou concluir o fluxo).
  void descartar() {
    state = const ReportDraftState();
  }
}
