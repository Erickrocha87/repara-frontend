import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/map/domain/map_projection.dart';
import 'package:repara/features/report/application/report_draft_state.dart';
import 'package:repara/features/report/domain/ajuste_pino.dart';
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

  /// "Refazer foto": remove a foto E a localização (coordenada, leitura do GPS,
  /// precisão e origem), mantendo categoria e descrição.
  ///
  /// A foto nova pode ser tirada em outro lugar, então o local antigo não pode
  /// valer para ela: sem coordenada no rascunho, a captura assina o GPS de novo
  /// ao reaparecer e a nova leitura vale (AC-15, achado sec M-1). Já voltar
  /// (back) de Detalhes não chama isto e preserva tudo.
  void limparFoto() {
    state = state.copyWith(removerFoto: true, removerLocalizacao: true);
  }

  void definirCategoria(Categoria categoria) {
    state = state.copyWith(categoria: categoria);
  }

  void definirDescricao(String descricao) {
    state = state.copyWith(descricao: descricao);
  }

  /// Registra a leitura do GPS (origem [OrigemLocalizacao.gps]).
  ///
  /// Contrato: um ajuste manual (origem [OrigemLocalizacao.ajustada]) nunca é
  /// sobrescrito por uma leitura nova; a leitura é ignorada. O ajuste só deixa
  /// de valer quando a localização é limpa ([limparFoto]) ou o rascunho é
  /// descartado.
  ///
  /// Coordenada não finita (NaN, infinito) ou fora de -90..90 / -180..180 é
  /// ignorada.
  void definirLocalizacao(Coordenada coordenada, double precisaoMetros) {
    if (!_valida(coordenada) ||
        state.origemLocalizacao == OrigemLocalizacao.ajustada) {
      return;
    }
    state = state.copyWith(
      coordenada: coordenada,
      coordenadaGps: coordenada,
      precisaoMetros: precisaoMetros,
      origemLocalizacao: OrigemLocalizacao.gps,
    );
  }

  /// Registra um ajuste manual do pino (origem
  /// [OrigemLocalizacao.ajustada]); a precisão do GPS é preservada, assim como
  /// a leitura original do GPS (referência do limite de 100 m).
  ///
  /// Defesa em profundidade: o deslocamento em relação à leitura do GPS é
  /// limitado a [limiteAjustePinoMetros] aqui também (a tela já limita), com
  /// o mesmo clamp radial. Sem leitura de referência não há o que ajustar e a
  /// chamada é ignorada, assim como uma coordenada não finita ou fora de
  /// -90..90 / -180..180.
  void ajustarLocalizacao(Coordenada coordenada) {
    final referencia = state.referenciaGps;
    if (referencia == null || !_valida(coordenada)) {
      return;
    }
    state = state.copyWith(
      coordenada: _limitada(referencia, coordenada),
      coordenadaGps: referencia,
      origemLocalizacao: OrigemLocalizacao.ajustada,
    );
  }

  /// Coordenada finita e dentro dos limites geográficos.
  static bool _valida(Coordenada c) =>
      c.latitude.isFinite &&
      c.longitude.isFinite &&
      c.latitude >= -90 &&
      c.latitude <= 90 &&
      c.longitude >= -180 &&
      c.longitude <= 180;

  /// [alvo] se está a até [limiteAjustePinoMetros] (com folga numérica) de
  /// [referencia]; senão o ponto no limite, na mesma direção.
  static Coordenada _limitada(Coordenada referencia, Coordenada alvo) {
    final deslocamento = offsetMeters(origin: referencia, target: alvo);
    final distancia = distanceMeters(referencia, alvo);
    if (distancia <= limiteAjustePinoMetros + _folgaNumericaMetros) {
      return alvo;
    }
    final limitado = limitarDeslocamento(deslocamento.east, deslocamento.north);
    return coordinateAtOffset(
      origin: referencia,
      eastMeters: limitado.leste,
      northMeters: limitado.norte,
    );
  }

  /// Tolerância para o ponto exatamente no limite não ser recalculado por erro
  /// de ponto flutuante.
  static const double _folgaNumericaMetros = 0.01;

  /// Limpa todo o rascunho (descartar ou concluir o fluxo).
  void descartar() {
    state = const ReportDraftState();
  }
}
