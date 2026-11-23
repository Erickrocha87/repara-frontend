import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/map/domain/map_projection.dart';
import 'package:repara/features/report/application/report_draft_state.dart';
import 'package:repara/features/report/domain/ajuste_pino.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/report/domain/origem_localizacao.dart';
import 'package:repara/features/report/domain/validacao_foto.dart';

/// Guarda o rascunho da nova ocorrência durante as etapas do fluxo.
///
/// O estado vive no provider, não nas telas: voltar entre etapas não perde
/// nada (AC-15). Nada é persistido nem logado (R-3).
class ReportDraftController extends Notifier<ReportDraftState> {
  @override
  ReportDraftState build() => const ReportDraftState();

  /// Valida e acrescenta uma foto (só em memória). Devolve `null` se foi
  /// aceita, ou o motivo da recusa (6ª foto, formato, 10 MiB, 45 MiB no total);
  /// numa recusa o rascunho não muda.
  FalhaValidacaoFoto? adicionarFoto(Uint8List bytes) {
    final falha = validarFoto(bytes, state.fotos);
    if (falha != null) {
      return falha;
    }
    state = state.copyWith(fotos: [...state.fotos, bytes]);
    return null;
  }

  /// Remove a foto em [indice] (índice fora da lista é ignorado).
  ///
  /// Se era a última, a localização também é limpa, como em [limparFotos]: a
  /// próxima foto pode ser tirada em outro lugar.
  void removerFoto(int indice) {
    if (indice < 0 || indice >= state.fotos.length) {
      return;
    }
    final restantes = [...state.fotos]..removeAt(indice);
    if (restantes.isEmpty) {
      limparFotos();
      return;
    }
    state = state.copyWith(fotos: restantes);
  }

  /// Remove todas as fotos E a localização (coordenada, leitura do GPS,
  /// precisão e origem), mantendo categoria e descrição.
  ///
  /// A foto nova pode ser tirada em outro lugar, então o local antigo não pode
  /// valer para ela: sem coordenada no rascunho, a captura assina o GPS de novo
  /// ao reaparecer e a nova leitura vale (AC-15, achado sec M-1). Já voltar
  /// (back) de Detalhes não chama isto e preserva tudo.
  void limparFotos() {
    state = state.copyWith(
      fotos: const <Uint8List>[],
      removerLocalizacao: true,
    );
  }

  void definirCategoria(Categoria categoria) {
    state = state.copyWith(categoria: categoria);
  }

  void definirDescricao(String descricao) {
    state = state.copyWith(descricao: limitarDescricao(descricao));
  }

  /// Registra a leitura do GPS (origem [OrigemLocalizacao.gps]).
  ///
  /// Contrato: um ajuste manual (origem [OrigemLocalizacao.ajustada]) nunca é
  /// sobrescrito por uma leitura nova; a leitura é ignorada. O ajuste só deixa
  /// de valer quando a localização é limpa ([limparFotos]) ou o rascunho é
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
