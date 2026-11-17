import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repara/core/formatting/codigo_protocolo.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/tracking/application/meus_protocolos_controller.dart';
import 'package:repara/features/tracking/domain/acompanhamento_demanda.dart';

/// Códigos enviados na sessão (só em memória, A-7).
final meusProtocolosProvider =
    NotifierProvider<MeusProtocolosController, List<String>>(
      MeusProtocolosController.new,
    );

/// Acompanhamento de [codigo]. `autoDispose`: cada abertura consulta de novo e
/// "Tentar novamente" basta invalidar o provider. Falhas chegam como
/// `ReparaFailure`.
///
/// `retry` nulo: o Riverpod 3 repetiria sozinho, com espera crescente, e a UI
/// ficaria em "carregando" em vez de mostrar o erro com "Tentar novamente".
///
/// O relógio dos "dias em aberto" é o do repositório (`MockReparaRepository`
/// recebe `agora` no construtor); testes fazem override de
/// `reparaRepositoryProvider`, então não há um provider de relógio separado.
///
/// O formato do código (vindo da rota) é validado ANTES de consultar o
/// repositório; um código malformado devolve a mesma falha curada de "código
/// desconhecido", sem ecoar a entrada.
///
/// PRIVACIDADE: o argumento da family é o código de protocolo, a única
/// credencial de consulta (ADR-004). Qualquer `ProviderObserver`, crash
/// reporter ou log de DevTools futuro que imprima o argumento deve mascará-lo
/// com `mascararCodigo`; nunca o registre inteiro.
///
/// O status e a etapa do acompanhamento são de demonstração (derivados dos
/// dias em aberto), e os relatos são a foto do envio (`RegistroMock`); ver
/// `ProtocolSummaryCard` e o ADR-004.
final acompanhamentoProvider = FutureProvider.autoDispose
    .family<AcompanhamentoDemanda, String>((ref, codigo) {
      if (!codigoProtocoloValido(codigo)) {
        throw kProtocoloNaoEncontrado;
      }
      return ref.watch(reparaRepositoryProvider).acompanhamento(codigo);
    }, retry: (_, _) => null);
