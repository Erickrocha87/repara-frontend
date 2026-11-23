import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/tracking/application/espera_requisicao.dart';
import 'package:repara/features/tracking/domain/ocorrencia_resumo.dart';

/// Falha curada de uma exceção que não é [ReparaFailure].
const ReparaFailure _falhaDesconhecida = ReparaFailure.desconhecida(
  message: 'Algo deu errado. Tente novamente.',
);

/// Dados já carregados de "Meus registros" (loading, erro e vazio são do
/// `AsyncValue` do controller).
///
/// [proximoCursor] é opaco (nulo na última página). [carregandoMais] e
/// [falhaAoCarregarMais] descrevem o rodapé da lista, sem perder os itens já
/// mostrados.
final class MeusRegistros {
  const MeusRegistros({
    required this.itens,
    this.proximoCursor,
    this.carregandoMais = false,
    this.falhaAoCarregarMais,
  });

  final List<OcorrenciaResumo> itens;
  final String? proximoCursor;
  final bool carregandoMais;
  final ReparaFailure? falhaAoCarregarMais;

  bool get vazio => itens.isEmpty;
  bool get temMais => proximoCursor != null;

  MeusRegistros copiarCom({
    List<OcorrenciaResumo>? itens,
    String? proximoCursor,
    bool? carregandoMais,
    ReparaFailure? falhaAoCarregarMais,
    bool limparFalha = false,
    bool limparProximoCursor = false,
  }) => MeusRegistros(
    itens: itens ?? this.itens,
    // [proximoCursor] nulo mantém o atual; [limparProximoCursor] o zera.
    proximoCursor: limparProximoCursor
        ? null
        : (proximoCursor ?? this.proximoCursor),
    carregandoMais: carregandoMais ?? this.carregandoMais,
    falhaAoCarregarMais: limparFalha
        ? null
        : (falhaAoCarregarMais ?? this.falhaAoCarregarMais),
  );

  @override
  String toString() =>
      'MeusRegistros(itens: ${itens.length}, temMais: $temMais, '
      'carregandoMais: $carregandoMais)';
}

/// Lista paginada de "Meus registros" (`GET /me/ocorrencias`).
///
/// - A primeira página carrega em [build] (estado `loading` do `AsyncValue`);
///   falha da primeira página vira `AsyncError` com [ReparaFailure].
/// - [carregarMais] pede a página seguinte com o cursor opaco, sem reentrada;
///   a falha fica em [MeusRegistros.falhaAoCarregarMais] e a lista continua.
///   Um cursor recusado (400) recomeça da primeira página.
/// - [atualizar] (puxar para baixo) recarrega a primeira página.
/// - É invalidado pelo `ReportSubmissionController` quando um envio é
///   concluído, para o registro novo aparecer.
///
/// Os dados vêm só do repositório: no modo real nunca há registros de
/// demonstração.
class MeusRegistrosController extends AsyncNotifier<MeusRegistros> {
  /// Geração da lista: respostas de páginas de uma geração anterior (a lista
  /// foi recarregada no meio do pedido) são descartadas.
  int _geracao = 0;

  @override
  Future<MeusRegistros> build() async {
    _geracao++;
    // Capturado antes do `await`: o provider pode ser invalidado no meio.
    final espera = ref.read(esperaListaProvider.notifier);
    final repo = ref.watch(reparaRepositoryProvider);
    try {
      final pagina = await repo.minhasOcorrencias();
      espera.limpar();
      return MeusRegistros(
        itens: pagina.itens,
        proximoCursor: pagina.proximoCursor,
      );
    } on ReparaFailure catch (falha) {
      espera.registrarSe(falha);
      rethrow;
    }
  }

  /// Pede a página seguinte. Sem mais páginas, sem dados ou com um pedido em
  /// andamento, não faz nada.
  Future<void> carregarMais() async {
    final atual = state.value;
    if (atual == null || !atual.temMais || atual.carregandoMais) return;
    final espera = ref.read(esperaListaProvider.notifier);
    // Durante a espera do 429 não repete o pedido.
    if (espera.ativa) return;
    final geracao = _geracao;
    state = AsyncData(atual.copiarCom(carregandoMais: true, limparFalha: true));
    try {
      final pagina = await ref
          .read(reparaRepositoryProvider)
          .minhasOcorrencias(cursor: atual.proximoCursor);
      if (geracao != _geracao) return;
      espera.limpar();
      final codigos = {for (final i in atual.itens) i.codigo};
      state = AsyncData(
        MeusRegistros(
          itens: [
            ...atual.itens,
            for (final i in pagina.itens)
              if (!codigos.contains(i.codigo)) i,
          ],
          proximoCursor: pagina.proximoCursor,
        ),
      );
    } on ReparaFailure catch (falha) {
      if (geracao != _geracao) return;
      if (falha.ehRequisicaoInvalida) {
        // Cursor recusado: recomeça da primeira página.
        ref.invalidateSelf();
        return;
      }
      espera.registrarSe(falha);
      state = AsyncData(
        atual.copiarCom(carregandoMais: false, falhaAoCarregarMais: falha),
      );
    } on Object {
      if (geracao != _geracao) return;
      state = AsyncData(
        atual.copiarCom(
          carregandoMais: false,
          falhaAoCarregarMais: _falhaDesconhecida,
        ),
      );
    }
  }

  /// Recarrega a primeira página (puxar para baixo, "Tentar novamente").
  Future<void> atualizar() async {
    // Durante a espera do 429 não repete o pedido.
    if (ref.read(esperaListaProvider.notifier).ativa) return;
    ref.invalidateSelf();
    try {
      await future;
    } on Object {
      // O erro já está no estado do provider.
    }
  }
}
