import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/report/data/camera_gateway.dart';
import 'package:repara/features/report/data/camera_session.dart';

/// [CameraSession] real, sobre `camera` (via [CameraGateway]).
///
/// - Libera a câmera quando o app vai para `inactive`/`hidden`/`paused` e a
///   reinicializa no `resumed` (AC-11).
/// - Apaga o arquivo temporário de cada foto depois de ler os bytes, mesmo em
///   erro. Bytes e caminhos nunca são logados.
/// - Um segundo `capturar()` durante uma captura em andamento devolve a mesma
///   captura (duplo toque = uma só foto); a tela deve, ainda assim, desabilitar
///   o obturador enquanto captura.
/// - Ao sair de [CameraPronta] emite o novo estado primeiro e só depois do
///   próximo frame descarta o controller (a captura pendente termina antes),
///   para o `preview()` já ter saído da árvore. Por isso o `preview()` só pode
///   aparecer sob [CameraPronta].
/// - Erros do plugin (inclusive `Error`, como `UnsupportedError` na web) viram
///   estado ou [ReparaFailure], nunca texto cru.
///
/// O dono (o provider) deve chamar [encerrar] ao descartar a sessão.
class CameraPluginSession implements CameraSession {
  CameraPluginSession({
    this._gateway = const PluginCameraGateway(),
    this._esperaMaximaDaCaptura = const Duration(seconds: 5),
  });

  /// Se o frame não vier (app em `paused`/`hidden` não gera frames), a câmera
  /// é liberada mesmo assim depois deste prazo.
  static const Duration _limiteDeEsperaDoFrame = Duration(milliseconds: 100);

  final CameraGateway _gateway;

  /// Prazo para uma captura pendente terminar antes de o controller ser
  /// descartado. Passado o prazo, o descarte ocorre mesmo assim (um
  /// `takePicture` travado não pode manter a câmera ligada em segundo plano).
  final Duration _esperaMaximaDaCaptura;
  final ValueNotifier<CameraState> _estado = ValueNotifier<CameraState>(
    const CameraNaoInicializada(),
  );

  AppLifecycleListener? _ciclo;
  CameraAtiva? _ativa;
  Future<void>? _inicializacao;
  Future<Uint8List>? _captura;

  /// Liberação (dispose) do controller anterior ainda em curso; uma nova
  /// abertura espera por ela para nunca haver dois controllers ao mesmo tempo.
  Future<void>? _liberacaoEmCurso;

  /// Abertura (inclusive o descarte de um controller obsoleto) em andamento;
  /// a próxima abertura espera por ela, para nunca haver dois controllers
  /// vivos ao mesmo tempo. Nunca termina com erro.
  Future<void>? _aberturaEmCurso;
  ModoFlash _flash = ModoFlash.desligado;

  /// A tela quer a câmera (entre `inicializar()` e `liberar()`/`encerrar()`).
  bool _desejada = false;
  bool _primeiroPlano = true;
  bool _liberadaPorCicloDeVida = false;
  bool _encerrada = false;

  /// Invalida inicializações e chamadas antigas quando a câmera é liberada no
  /// meio.
  int _geracao = 0;

  @override
  ValueListenable<CameraState> get estado => _estado;

  @override
  ModoFlash get flashAtual => _flash;

  @override
  Future<void> inicializar() {
    if (_encerrada) {
      return Future<void>.value();
    }
    _desejada = true;
    if (_ciclo == null) {
      // Sem observador (antes da 1ª vez ou depois de `liberar()`) o estado de
      // primeiro plano pode ter ficado velho: relê do binding.
      _sincronizarPrimeiroPlano();
      _ciclo = AppLifecycleListener(onStateChange: aoMudarCicloDeVida);
    }
    final emAndamento = _inicializacao;
    if (emAndamento != null) {
      return emAndamento;
    }
    if (_ativa != null) {
      return Future<void>.value();
    }
    late final Future<void> futuro;
    futuro = _abrir().whenComplete(() {
      // Uma liberação no meio troca `_inicializacao`; só limpa a própria.
      if (identical(_inicializacao, futuro)) {
        _inicializacao = null;
      }
    });
    _inicializacao = futuro;
    return futuro;
  }

  void _sincronizarPrimeiroPlano() {
    final atual = WidgetsBinding.instance.lifecycleState;
    // Primeiro plano é tudo que não for inactive/hidden/paused (inclui
    // `detached` e ainda sem estado).
    _primeiroPlano =
        atual != AppLifecycleState.inactive &&
        atual != AppLifecycleState.hidden &&
        atual != AppLifecycleState.paused;
  }

  Future<void> _abrir() async {
    // Uma abertura anterior (talvez obsoleta) ainda pode estar com o
    // controller na mão: esta só começa depois que ela terminar e soltá-lo.
    final anterior = _aberturaEmCurso;
    final concluida = Completer<void>();
    final fim = concluida.future;
    _aberturaEmCurso = fim;
    try {
      var repetir = await _tentarAbrir(esperar: anterior);
      while (repetir) {
        repetir = await _tentarAbrir();
      }
    } finally {
      concluida.complete();
      if (identical(_aberturaEmCurso, fim)) {
        _aberturaEmCurso = null;
      }
    }
  }

  /// Uma tentativa de abertura. Devolve `true` se for preciso tentar de novo
  /// (o app voltou ao primeiro plano enquanto o controller obtido em segundo
  /// plano era solto).
  Future<bool> _tentarAbrir({Future<void>? esperar}) async {
    final geracao = ++_geracao;
    _flash = ModoFlash.desligado;
    _emitir(const CameraInicializando());
    try {
      await esperar;
      await _liberacaoEmCurso;
      if (_encerrada || !_desejada || geracao != _geracao) {
        return false;
      }
      final ativa = await _gateway.abrir();
      if (_encerrada || !_desejada || geracao != _geracao) {
        await _liberarSilencioso(ativa);
        return false;
      }
      if (!_primeiroPlano) {
        // Foi para segundo plano durante a abertura (ex.: diálogo de
        // permissão do SO): solta já e reabre no `resumed`.
        await _liberarSilencioso(ativa);
        if (_encerrada || !_desejada || geracao != _geracao) {
          return false;
        }
        if (_primeiroPlano) {
          // O `resumed` chegou durante a liberação e o handler o ignorou
          // (`_inicializacao` ainda vale): reabre aqui.
          return true;
        }
        _liberadaPorCicloDeVida = true;
        _emitir(const CameraNaoInicializada());
        return false;
      }
      _ativa = ativa;
      _liberadaPorCicloDeVida = false;
      _emitir(CameraPronta(modosFlash: ativa.modosFlash));
    } on CameraGatewayException catch (erro) {
      if (geracao == _geracao && !_encerrada) {
        _emitir(_estadoDeFalha(erro.falha));
      }
    } on Object {
      // Erro inesperado (inclusive `Error`): vira estado, sem repassar o
      // texto cru do plugin.
      if (geracao == _geracao && !_encerrada) {
        _emitir(const CameraIndisponivel());
      }
    }
    return false;
  }

  @override
  Widget preview() => _ativa?.preview() ?? const SizedBox.shrink();

  @override
  Future<Uint8List> capturar() {
    final emAndamento = _captura;
    if (emAndamento != null) {
      return emAndamento;
    }
    final futuro = _capturar().whenComplete(() => _captura = null);
    _captura = futuro;
    return futuro;
  }

  Future<Uint8List> _capturar() async {
    final ativa = _ativa;
    if (ativa == null || _estado.value is! CameraPronta) {
      throw const ReparaFailure.capturaFalhou(
        message: 'A câmera não está pronta. Tente novamente.',
      );
    }
    try {
      final foto = await ativa.tirarFoto();
      return await foto.consumir();
    } on Object {
      // Inclui `Error`; o texto do plugin nunca chega à UI.
      throw const ReparaFailure.capturaFalhou(
        message: 'Não foi possível tirar a foto. Tente novamente.',
      );
    }
  }

  @override
  Future<void> definirFlash(ModoFlash modo) async {
    final ativa = _ativa;
    final atual = _estado.value;
    if (ativa == null ||
        atual is! CameraPronta ||
        !atual.modosFlash.contains(modo)) {
      return;
    }
    final geracao = _geracao;
    try {
      await ativa.definirFlash(modo);
      // Se a câmera foi liberada/reaberta no meio, o modo não vale mais.
      if (geracao == _geracao) {
        _flash = modo;
      }
    } on Object {
      // Falha ao trocar o flash não derruba a câmera: o modo anterior fica
      // valendo e `flashAtual` continua refletindo o que o hardware usa.
    }
  }

  @override
  Future<void> abrirConfiguracoes() => _gateway.abrirConfiguracoes();

  @override
  Future<void> liberar() async {
    _desejada = false;
    _liberadaPorCicloDeVida = false;
    // Sem tela interessada, sem observador (o `inicializar` o recria).
    _removerObservador();
    await _soltar();
  }

  /// Encerra a sessão de vez: libera a câmera, remove o observador de ciclo
  /// de vida e descarta o notifier. Chamado pelo provider em `onDispose`.
  Future<void> encerrar() async {
    if (_encerrada) {
      return;
    }
    _desejada = false;
    _removerObservador();
    // A parte síncrona de `_soltar` emite "não inicializada" e pega a câmera;
    // `_encerrada` já vale antes de qualquer `await`.
    final liberacao = _soltar();
    _encerrada = true;
    await liberacao;
    _estado.dispose();
  }

  void _removerObservador() {
    _ciclo?.dispose();
    _ciclo = null;
  }

  /// Solta a câmera atual e volta ao estado "não inicializada". O estado novo
  /// é emitido já; o `dispose` do controller espera a captura pendente e o
  /// próximo frame (o preview sai da árvore antes).
  Future<void> _soltar() async {
    _geracao++;
    _inicializacao = null;
    final ativa = _ativa;
    _ativa = null;
    _flash = ModoFlash.desligado;
    _emitir(const CameraNaoInicializada());
    final pendente = _liberacaoEmCurso;
    if (ativa == null) {
      // Sem controller na mão, mas um dispose anterior pode estar em curso:
      // `liberar()`/`encerrar()` só concluem depois dele.
      await pendente;
      return;
    }
    final liberacao = _liberarDepoisDeAguardar(ativa);
    _liberacaoEmCurso = liberacao;
    await liberacao;
    if (identical(_liberacaoEmCurso, liberacao)) {
      _liberacaoEmCurso = null;
    }
  }

  Future<void> _liberarDepoisDeAguardar(CameraAtiva ativa) async {
    await _aguardarCapturaPendente();
    await _aguardarFrame();
    await _liberarSilencioso(ativa);
  }

  /// Não descarta o controller com um `takePicture` em andamento. O erro da
  /// captura (se houver) já chega a quem chamou `capturar()`.
  Future<void> _aguardarCapturaPendente() async {
    final captura = _captura;
    if (captura == null) {
      return;
    }
    try {
      await captura.timeout(_esperaMaximaDaCaptura);
    } on Object {
      // Erro: tratado por quem chamou `capturar()`. Prazo estourado
      // (`TimeoutException`): descarta o controller mesmo assim.
    }
  }

  Future<void> _aguardarFrame() {
    final concluido = Completer<void>();
    final limite = Timer(_limiteDeEsperaDoFrame, () {
      if (!concluido.isCompleted) {
        concluido.complete();
      }
    });
    unawaited(
      SchedulerBinding.instance.endOfFrame.then((_) {
        limite.cancel();
        if (!concluido.isCompleted) {
          concluido.complete();
        }
      }),
    );
    return concluido.future;
  }

  /// Reage à mudança do ciclo de vida. Público só para teste: o
  /// `AppLifecycleListener` valida as transições (`resumed` -> `inactive` ->
  /// `hidden` -> `paused`), então só a chamada direta isola `hidden`/`paused`.
  @visibleForTesting
  void aoMudarCicloDeVida(AppLifecycleState estado) {
    switch (estado) {
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        _primeiroPlano = false;
        if (_ativa != null) {
          _liberadaPorCicloDeVida = true;
          unawaited(_soltar());
        }
      // Abertura em andamento: termina sozinha e se solta em `_abrir`.
      case AppLifecycleState.resumed:
        _primeiroPlano = true;
        if (!_desejada || _inicializacao != null) {
          return;
        }
        // Só reabre o que o ciclo de vida soltou, ou uma permissão negada
        // permanentemente (o usuário pode ter ajustado nas configurações). A
        // negação simples NÃO reabre sozinha: evita reabrir o diálogo de
        // permissão em loop (o diálogo do SO dispara `resumed`).
        if (_liberadaPorCicloDeVida ||
            _estado.value is CameraPermissaoNegadaPermanente) {
          unawaited(inicializar());
        }
      case AppLifecycleState.detached:
        break;
    }
  }

  void _emitir(CameraState estado) {
    if (_encerrada) {
      return;
    }
    _estado.value = estado;
  }

  Future<void> _liberarSilencioso(CameraAtiva ativa) async {
    try {
      await ativa.liberar();
    } on Object {
      // Liberar é melhor esforço: o controller já foi descartado do nosso lado.
    }
  }

  CameraState _estadoDeFalha(FalhaCamera falha) {
    switch (falha) {
      case FalhaCamera.permissaoNegada:
        return const CameraPermissaoNegada();
      case FalhaCamera.permissaoNegadaPermanente:
        return const CameraPermissaoNegadaPermanente();
      case FalhaCamera.indisponivel:
        return const CameraIndisponivel();
    }
  }
}
