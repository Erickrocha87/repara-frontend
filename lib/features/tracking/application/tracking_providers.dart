import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repara/core/formatting/codigo_protocolo.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/tracking/application/espera_requisicao.dart';
import 'package:repara/features/tracking/application/meus_registros_controller.dart';
import 'package:repara/features/tracking/domain/acompanhamento_demanda.dart';

/// Lista paginada de "Meus registros" (`GET /me/ocorrencias`).
///
/// `retry` nulo: o Riverpod 3 repetiria sozinho e a UI ficaria em "carregando"
/// em vez de mostrar o erro com "Tentar novamente".
final meusRegistrosProvider =
    AsyncNotifierProvider<MeusRegistrosController, MeusRegistros>(
      MeusRegistrosController.new,
      retry: (_, _) => null,
    );

/// Acompanhamento de [codigo]. `autoDispose`: cada abertura consulta de novo e
/// "Tentar novamente" basta invalidar o provider. Falhas chegam como
/// `ReparaFailure`.
///
/// `retry` nulo: o Riverpod 3 repetiria sozinho, com espera crescente, e a UI
/// ficaria em "carregando" em vez de mostrar o erro com "Tentar novamente".
///
/// O código (vindo da rota) aceita a forma canônica e a de exibição
/// (`RPR-XXXX-XXXX`); é normalizado ANTES de consultar o repositório, que
/// recebe sempre a forma canônica. Um código malformado devolve a mesma falha
/// curada de "código desconhecido", sem requisição e sem ecoar a entrada.
///
/// PRIVACIDADE: o argumento da family é o código de protocolo, a única
/// credencial de consulta (ADR-004). Qualquer `ProviderObserver`, crash
/// reporter ou log de DevTools futuro que imprima o argumento deve mascará-lo
/// com `mascararCodigo`; nunca o registre inteiro.
///
/// No modo mock os dados são de demonstração (`MockReparaRepository`); no modo
/// real vêm de `POST /ocorrencia/consulta`.
///
/// Cada resposta alimenta `consultaCodigoProvider` (404/400 seguidos, espera do
/// 429) para a tela evitar o bloqueio do servidor. Um código malformado não faz
/// requisição e não conta.
final acompanhamentoProvider = FutureProvider.autoDispose
    .family<AcompanhamentoDemanda, String>((ref, codigo) async {
      final canonico = normalizarCodigo(codigo);
      if (canonico == null) {
        throw kProtocoloNaoEncontrado;
      }
      // Capturado antes do `await`: o provider é autoDispose.
      final consulta = ref.read(consultaCodigoProvider.notifier);
      final repo = ref.watch(reparaRepositoryProvider);
      try {
        final resultado = await repo.acompanhamento(canonico);
        consulta.registrarSucesso();
        return resultado;
      } on ReparaFailure catch (falha) {
        consulta.registrarFalha(falha);
        rethrow;
      }
    }, retry: (_, _) => null);
