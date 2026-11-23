import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';

/// Relógio do acompanhamento (injetável nos testes; a UI nunca chama
/// `DateTime.now` direto).
final trackingClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// Espera usada quando o servidor não informa `Retry-After` num 429.
const Duration kEsperaPadraoLimite = Duration(minutes: 1);

/// Instante até o qual a UI não deve repetir um pedido, depois de um 429
/// (`Retry-After`). `null` quando não há espera.
///
/// Só guarda o instante: quem mostra a contagem e reabilita os botões é a UI,
/// comparando com [trackingClockProvider].
class EsperaRequisicaoController extends Notifier<DateTime?> {
  @override
  DateTime? build() => null;

  /// Há uma espera em curso agora.
  bool get ativa {
    final ate = state;
    return ate != null && ate.isAfter(ref.read(trackingClockProvider)());
  }

  /// Inicia a espera de [falha] se ela for um 429; ignora as demais.
  void registrarSe(ReparaFailure falha) {
    if (!falha.ehLimiteExcedido) return;
    state = ref
        .read(trackingClockProvider)()
        .add(falha.retryAfter ?? kEsperaPadraoLimite);
  }

  void limpar() {
    if (state != null) state = null;
  }
}

/// Espera (429) da lista "Meus registros": primeira página, "Carregar mais" e
/// atualizar.
final esperaListaProvider =
    NotifierProvider<EsperaRequisicaoController, DateTime?>(
      EsperaRequisicaoController.new,
    );

/// Quantos códigos seguidos "não encontrados" disparam o aviso (o servidor
/// bloqueia o aparelho depois de 5 falhas em 15 min: `docs/API_CONTRACT.md`).
const int kAvisoNaoEncontrados = 3;

/// Estado da consulta de código: falhas seguidas e espera do 429.
final class ConsultaCodigoEstado {
  const ConsultaCodigoEstado({
    this.naoEncontradosSeguidos = 0,
    this.bloqueadoAte,
  });

  /// Consultas seguidas que terminaram em 404 ou 400 (código desconhecido ou
  /// recusado). Zera numa consulta bem-sucedida.
  final int naoEncontradosSeguidos;

  /// Fim da espera pedida pelo servidor (429), se houver.
  final DateTime? bloqueadoAte;

  bool get deveAvisar => naoEncontradosSeguidos >= kAvisoNaoEncontrados;

  @override
  String toString() =>
      'ConsultaCodigoEstado(naoEncontradosSeguidos: $naoEncontradosSeguidos)';
}

/// Conta os resultados das consultas de código (rota de acompanhamento) para
/// evitar o bloqueio do servidor: 5 falhas bloqueiam o aparelho por até 15 min.
///
/// Só 404 e 400 contam (códigos errados); falhas de rede e 5xx não. Um 429
/// guarda a espera em [ConsultaCodigoEstado.bloqueadoAte]. Sucesso zera tudo.
class ConsultaCodigoController extends Notifier<ConsultaCodigoEstado> {
  @override
  ConsultaCodigoEstado build() => const ConsultaCodigoEstado();

  void registrarSucesso() => state = const ConsultaCodigoEstado();

  void registrarFalha(ReparaFailure falha) {
    if (falha.ehLimiteExcedido) {
      state = ConsultaCodigoEstado(
        naoEncontradosSeguidos: state.naoEncontradosSeguidos,
        bloqueadoAte: ref
            .read(trackingClockProvider)()
            .add(falha.retryAfter ?? kEsperaPadraoLimite),
      );
    } else if (falha.ehNaoEncontrado || falha.ehRequisicaoInvalida) {
      state = ConsultaCodigoEstado(
        naoEncontradosSeguidos: state.naoEncontradosSeguidos + 1,
        bloqueadoAte: state.bloqueadoAte,
      );
    }
  }
}

final consultaCodigoProvider =
    NotifierProvider<ConsultaCodigoController, ConsultaCodigoEstado>(
      ConsultaCodigoController.new,
    );
