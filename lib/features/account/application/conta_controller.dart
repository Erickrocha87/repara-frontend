import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repara/core/api/api_client.dart';
import 'package:repara/core/api/falha_de_api.dart';
import 'package:repara/core/session/session_manager.dart';
import 'package:repara/features/account/application/conta_providers.dart';
import 'package:repara/features/account/domain/conta_repository.dart';
import 'package:repara/features/account/domain/conta_usuario.dart';
import 'package:repara/features/account/domain/google_id_token_gateway.dart';
import 'package:repara/features/account/domain/vinculo_google.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/tracking/application/espera_requisicao.dart';
import 'package:repara/features/tracking/application/tracking_providers.dart';

/// Quem está na sessão atual (modo real; no mock é sempre [ContaAnonima]).
sealed class ContaEstado {
  const ContaEstado();
}

/// Sessão anônima: sem conta vinculada.
final class ContaAnonima extends ContaEstado {
  const ContaAnonima();

  @override
  String toString() => 'ContaAnonima()';
}

/// Sessão vinculada a uma conta. Dado pessoal fora de `toString`.
final class ContaVinculada extends ContaEstado {
  const ContaVinculada(this.usuario);

  final ContaUsuario usuario;

  @override
  String toString() => 'ContaVinculada(...)';
}

/// Conta da sessão. `loading`, erro (com [ReparaFailure]) e dados são do
/// `AsyncValue`. No modo mock nenhuma chamada é feita.
class ContaController extends AsyncNotifier<ContaEstado> {
  @override
  Future<ContaEstado> build() async {
    final repositorio = ref.watch(contaRepositoryProvider);
    if (repositorio == null) return const ContaAnonima();
    final usuario = await repositorio.perfil();
    return usuario == null ? const ContaAnonima() : ContaVinculada(usuario);
  }

  /// Carrega de novo ("Tentar novamente").
  Future<void> recarregar() async {
    ref.invalidateSelf();
    try {
      await future;
    } on Object {
      // O erro já está no estado do provider.
    }
  }
}

/// Progresso do logout.
sealed class SaidaEstado {
  const SaidaEstado();
}

final class SaidaOciosa extends SaidaEstado {
  const SaidaOciosa();
}

final class SaidaEmAndamento extends SaidaEstado {
  const SaidaEmAndamento();
}

/// Nada mudou: a chamada falhou antes de limpar a sessão (ex.: trava ocupada).
final class SaidaFalhou extends SaidaEstado {
  const SaidaFalhou(this.falha);

  final ReparaFailure falha;
}

/// A sessão local acabou, mas o servidor não confirmou a revogação.
final class SaidaSemConfirmacaoDoServidor extends SaidaEstado {
  const SaidaSemConfirmacaoDoServidor();
}

/// A sessão local acabou, mas o armazenamento não apagou o refresh: repetir.
final class SaidaIncompleta extends SaidaEstado {
  const SaidaIncompleta();
}

/// Logout. Em qualquer resultado em que a sessão local terminou, a conta, a
/// lista de registros e os códigos da sessão são invalidados (o app volta ao
/// estado anônimo e cria a sessão nova sob demanda).
class SaidaController extends Notifier<SaidaEstado> {
  static const SaidaEstado _ociosa = SaidaOciosa();

  @override
  SaidaEstado build() => _ociosa;

  Future<void> sair() async {
    if (state is SaidaEmAndamento) return;
    final repositorio = ref.read(contaRepositoryProvider);
    if (repositorio == null) return;
    state = const SaidaEmAndamento();
    final ResultadoSaida resultado;
    try {
      resultado = await repositorio.sair();
    } on ReparaFailure catch (falha) {
      state = SaidaFalhou(falha);
      return;
    } on Object {
      state = const SaidaFalhou(kFalhaInesperada);
      return;
    }
    _invalidarEstadoDaSessao();
    state = switch (resultado) {
      ResultadoSaida.concluida => _ociosa,
      ResultadoSaida.servidorNaoConfirmou =>
        const SaidaSemConfirmacaoDoServidor(),
      ResultadoSaida.limpezaIncompleta => const SaidaIncompleta(),
    };
  }

  void _invalidarEstadoDaSessao() {
    ref
      ..invalidate(contaControllerProvider)
      ..invalidate(contaVinculadaNoAparelhoProvider)
      ..invalidate(meusRegistrosProvider);
  }
}

/// Progresso do vínculo com a conta Google.
sealed class VinculoGoogleEstado {
  const VinculoGoogleEstado();
}

final class VinculoGoogleOcioso extends VinculoGoogleEstado {
  const VinculoGoogleOcioso();
}

final class VinculoGoogleEmAndamento extends VinculoGoogleEstado {
  const VinculoGoogleEmAndamento();
}

/// A sessão ficou vinculada (a conta e "Meus registros" já foram invalidados).
final class VinculoGoogleSucesso extends VinculoGoogleEstado {
  const VinculoGoogleSucesso();
}

/// Falhou; nada mudou na sessão. [falha] tem texto do app. Quem repete deve
/// iniciar uma tentativa nova (nonce novo): o controlador nunca repete sozinho.
final class VinculoGoogleFalhou extends VinculoGoogleEstado {
  const VinculoGoogleFalhou(this.falha);

  final ReparaFailure falha;
}

/// Esperas locais (segundos) depois de falhas seguidas do Google que o servidor
/// conta para o bloqueio (5 falhas em 15 min por aparelho, 40 por hora por IP):
/// 30, 60, 120 e daí em diante 120.
const List<Duration> kEsperasVinculoGoogle = [
  Duration(seconds: 30),
  Duration(seconds: 60),
  Duration(seconds: 120),
];

/// Espera antes de nova tentativa de vínculo Google. Só o instante (`null`: sem
/// espera); a UI compara com `trackingClockProvider`. Vive além da tela (o
/// controlador do vínculo é descartado ao sair dela, a espera não).
///
/// Vem do `Retry-After` de 429/503 ou de um recuo local depois de falha de
/// `TOKEN_GOOGLE_INVALIDO`/`NAO_AUTENTICADO`. Sucesso e cancelar zeram.
class VinculoGoogleEsperaController extends Notifier<DateTime?> {
  int _falhasSeguidas = 0;

  @override
  DateTime? build() => null;

  bool get ativa {
    final ate = state;
    return ate != null && ate.isAfter(ref.read(trackingClockProvider)());
  }

  void registrarFalha(ReparaFailure falha) {
    final agora = ref.read(trackingClockProvider)();
    final retryAfter = falha.retryAfter;
    if (retryAfter != null) {
      state = agora.add(retryAfter);
    } else if (identical(falha, kFalhaLoginGoogleFalhou) ||
        identical(falha, kFalhaSessaoInvalida) ||
        identical(falha, kFalhaVinculoTalvezConcluido)) {
      final indice = _falhasSeguidas < kEsperasVinculoGoogle.length
          ? _falhasSeguidas
          : kEsperasVinculoGoogle.length - 1;
      _falhasSeguidas++;
      state = agora.add(kEsperasVinculoGoogle[indice]);
    }
  }

  void zerar() {
    _falhasSeguidas = 0;
    if (state != null) state = null;
  }
}

final vinculoGoogleEsperaProvider =
    NotifierProvider<VinculoGoogleEsperaController, DateTime?>(
      VinculoGoogleEsperaController.new,
    );

/// Vínculo da sessão à conta Google. Cancelar a tela do Google volta a
/// [VinculoGoogleOcioso] sem mensagem. Descartado ao sair da tela (mantido vivo
/// enquanto um vínculo está em voo); a espera fica em
/// [vinculoGoogleEsperaProvider].
class VinculoGoogleController extends Notifier<VinculoGoogleEstado> {
  static const VinculoGoogleEstado _ocioso = VinculoGoogleOcioso();

  @override
  VinculoGoogleEstado build() => _ocioso;

  Future<void> vincular() async {
    if (state is VinculoGoogleEmAndamento) return;
    final espera = ref.read(vinculoGoogleEsperaProvider.notifier);
    if (espera.ativa) return;
    final repositorio = ref.read(contaRepositoryProvider);
    final gateway = ref.read(googleIdTokenGatewayProvider);
    if (repositorio == null || gateway == null) return;
    state = const VinculoGoogleEmAndamento();
    // O vínculo em voo não pode perder o notificador se a tela for fechada.
    final vivo = ref.keepAlive();
    try {
      await _executar(repositorio, gateway, espera);
    } finally {
      vivo.close();
    }
  }

  Future<void> _executar(
    ContaRepository repositorio,
    GoogleIdTokenGateway gateway,
    VinculoGoogleEsperaController espera,
  ) async {
    final ResultadoVinculoGoogle resultado;
    try {
      resultado = await repositorio.vincularGoogle(gateway);
    } on ReparaFailure catch (falha) {
      espera.registrarFalha(falha);
      state = VinculoGoogleFalhou(falha);
      return;
    } on Object {
      state = const VinculoGoogleFalhou(kFalhaInesperada);
      return;
    }
    switch (resultado) {
      case VinculoGoogleCancelado():
        espera.zerar();
        state = _ocioso;
      case VinculoGoogleConcluido():
        espera.zerar();
        ref
          ..invalidate(contaControllerProvider)
          ..invalidate(contaVinculadaNoAparelhoProvider)
          ..invalidate(meusRegistrosProvider);
        state = const VinculoGoogleSucesso();
    }
  }
}

final vinculoGoogleControllerProvider =
    NotifierProvider.autoDispose<VinculoGoogleController, VinculoGoogleEstado>(
      VinculoGoogleController.new,
    );

/// Conta da sessão atual. `retry` nulo: a UI mostra o erro com "Tentar
/// novamente" em vez de ficar em "carregando".
final contaControllerProvider =
    AsyncNotifierProvider<ContaController, ContaEstado>(
      ContaController.new,
      retry: (_, _) => null,
    );

/// Logout da sessão atual.
final saidaControllerProvider = NotifierProvider<SaidaController, SaidaEstado>(
  SaidaController.new,
);
