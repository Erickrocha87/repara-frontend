import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/report/data/camera_gateway.dart';
import 'package:repara/features/report/data/camera_plugin_session.dart';
import 'package:repara/features/report/data/camera_session.dart';

import '../../../helpers/fakes/fake_camera_gateway.dart';

void main() {
  late FakeCameraGateway gateway;
  late CameraPluginSession sessao;
  late List<CameraState> estados;

  setUp(() {
    gateway = FakeCameraGateway();
    sessao = CameraPluginSession(gateway: gateway);
    estados = <CameraState>[];
    sessao.estado.addListener(() => estados.add(sessao.estado.value));
    addTearDown(sessao.encerrar);
  });

  void mudarCiclo(WidgetTester tester, AppLifecycleState estado) {
    tester.binding.handleAppLifecycleStateChanged(estado);
  }

  Future<void> inicializar(WidgetTester tester) async {
    unawaited(sessao.inicializar());
    await tester.pump();
  }

  group('inicializar', () {
    testWidgets('passa por inicializando e chega a pronta com os modos', (
      tester,
    ) async {
      gateway.modosFlash = const [ModoFlash.desligado, ModoFlash.ligado];
      await inicializar(tester);

      expect(estados.first, isA<CameraInicializando>());
      final pronta = sessao.estado.value as CameraPronta;
      expect(pronta.modosFlash, [ModoFlash.desligado, ModoFlash.ligado]);
      expect(gateway.aberturas, 1);
    });

    testWidgets(
      'fonte que informa "sem flash" (modosFlash vazio) é repassada',
      (tester) async {
        gateway.modosFlash = const [];
        await inicializar(tester);

        expect((sessao.estado.value as CameraPronta).modosFlash, isEmpty);
      },
    );

    for (final caso in <(FalhaCamera, Type)>[
      (FalhaCamera.permissaoNegada, CameraPermissaoNegada),
      (FalhaCamera.permissaoNegadaPermanente, CameraPermissaoNegadaPermanente),
      (FalhaCamera.indisponivel, CameraIndisponivel),
    ]) {
      testWidgets('falha ${caso.$1.name} vira o estado ${caso.$2}', (
        tester,
      ) async {
        gateway.erroAoAbrir = CameraGatewayException(caso.$1);
        await inicializar(tester);

        expect(sessao.estado.value.runtimeType, caso.$2);
      });
    }

    testWidgets('erro inesperado vira indisponivel, sem propagar', (
      tester,
    ) async {
      gateway.erroAoAbrir = Exception('detalhe interno');
      await inicializar(tester);

      expect(sessao.estado.value, isA<CameraIndisponivel>());
    });

    testWidgets('chamadas simultâneas abrem a câmera uma só vez', (
      tester,
    ) async {
      unawaited(sessao.inicializar());
      unawaited(sessao.inicializar());
      await tester.pump();

      expect(gateway.aberturas, 1);
    });

    testWidgets('chamar de novo com a câmera pronta não reabre', (
      tester,
    ) async {
      await inicializar(tester);
      await inicializar(tester);

      expect(gateway.aberturas, 1);
    });

    testWidgets('tentar de novo depois de permissão negada reabre', (
      tester,
    ) async {
      gateway.erroAoAbrir = const CameraGatewayException(
        FalhaCamera.permissaoNegada,
      );
      await inicializar(tester);
      gateway.erroAoAbrir = null;
      await inicializar(tester);

      expect(sessao.estado.value, isA<CameraPronta>());
      expect(gateway.aberturas, 2);
    });
  });

  group('preview', () {
    testWidgets('vazio antes de inicializar e delegado depois', (tester) async {
      expect(sessao.preview(), isA<SizedBox>());
      expect(sessao.preview().key, isNull);

      await inicializar(tester);

      expect(sessao.preview().key, const Key('fake-gateway-preview'));
    });
  });

  group('capturar', () {
    testWidgets('devolve os bytes e apaga o temporário', (tester) async {
      await inicializar(tester);
      final foto = gateway.ultima.fotoTemporaria;

      final bytes = await _aguardar(tester, sessao.capturar());

      expect(bytes, foto.bytes);
      expect(foto.leituras, 1);
      expect(foto.apagamentos, 1);
    });

    testWidgets('apaga o temporário mesmo se a leitura falhar', (tester) async {
      await inicializar(tester);
      final foto = FakeFotoTemporaria(erroNaLeitura: Exception('disco'));
      gateway.ultima.fotoTemporaria = foto;

      final erro = await _aguardarErro(tester, sessao.capturar());
      expect(erro, isA<ReparaFailure>());

      expect(foto.apagamentos, 1);
    });

    testWidgets('falha do plugin vira capturaFalhou sem texto cru', (
      tester,
    ) async {
      await inicializar(tester);
      gateway.ultima.erroAoTirarFoto = Exception('caminho /data/segredo');

      final erro = await _aguardarErro(tester, sessao.capturar());

      expect(erro, isA<ReparaFailure>());
      expect(erro.toString(), isNot(contains('segredo')));
      expect(erro.toString(), contains('capturaFalhou'));
    });

    testWidgets('sem câmera pronta falha com capturaFalhou', (tester) async {
      final erro = await _aguardarErro(tester, sessao.capturar());

      expect(erro, isA<ReparaFailure>());
      expect(gateway.aberturas, 0);
    });

    testWidgets('duplo toque gera uma só captura', (tester) async {
      await inicializar(tester);
      final bloqueio = Completer<void>();
      gateway.ultima.bloqueioDaCaptura = bloqueio;

      final primeira = sessao.capturar();
      final segunda = sessao.capturar();
      bloqueio.complete();
      final resultados = await _aguardar(
        tester,
        Future.wait<Uint8List>([primeira, segunda]),
      );

      expect(gateway.ultima.fotosTiradas, 1);
      expect(resultados[0], resultados[1]);
      expect(gateway.ultima.fotoTemporaria.apagamentos, 1);
    });

    testWidgets('nova captura depois da primeira terminar é permitida', (
      tester,
    ) async {
      await inicializar(tester);

      await _aguardar(tester, sessao.capturar());
      await _aguardar(tester, sessao.capturar());

      expect(gateway.ultima.fotosTiradas, 2);
    });
  });

  group('flash', () {
    testWidgets('começa desligado e aceita modo suportado', (tester) async {
      await inicializar(tester);
      expect(sessao.flashAtual, ModoFlash.desligado);

      await _aguardar(tester, sessao.definirFlash(ModoFlash.automatico));
      await tester.pump();

      expect(sessao.flashAtual, ModoFlash.automatico);
      expect(gateway.ultima.flashesDefinidos, [ModoFlash.automatico]);
    });

    testWidgets('ignora modo não suportado', (tester) async {
      gateway.modosFlash = const [ModoFlash.desligado, ModoFlash.automatico];
      await inicializar(tester);

      await _aguardar(tester, sessao.definirFlash(ModoFlash.ligado));
      await tester.pump();

      expect(sessao.flashAtual, ModoFlash.desligado);
      expect(gateway.ultima.flashesDefinidos, isEmpty);
    });

    testWidgets('sem flash no aparelho, nenhum modo é aplicado', (
      tester,
    ) async {
      gateway.modosFlash = const [];
      await inicializar(tester);

      await _aguardar(tester, sessao.definirFlash(ModoFlash.ligado));
      await tester.pump();

      expect(gateway.ultima.flashesDefinidos, isEmpty);
    });

    testWidgets('falha do plugin mantém o modo anterior', (tester) async {
      await inicializar(tester);
      gateway.ultima.erroNoFlash = Exception('x');

      await _aguardar(tester, sessao.definirFlash(ModoFlash.ligado));
      await tester.pump();

      expect(sessao.flashAtual, ModoFlash.desligado);
    });

    testWidgets('liberar a câmera pelo ciclo de vida volta o flash para '
        'desligado', (tester) async {
      await inicializar(tester);
      await _aguardar(tester, sessao.definirFlash(ModoFlash.ligado));
      await tester.pump();

      mudarCiclo(tester, AppLifecycleState.inactive);
      await tester.pump();

      expect(sessao.flashAtual, ModoFlash.desligado);
    });
  });

  group('ciclo de vida (AC-11)', () {
    testWidgets('inactive libera a câmera e resumed a reinicializa', (
      tester,
    ) async {
      await inicializar(tester);
      final primeira = gateway.ultima;

      mudarCiclo(tester, AppLifecycleState.inactive);
      await tester.pump();
      // O dispose do controller espera o frame (o preview sai da árvore antes).
      await tester.pump();

      expect(primeira.liberacoes, 1);
      expect(sessao.estado.value, isA<CameraNaoInicializada>());
      expect(sessao.preview().key, isNull);

      mudarCiclo(tester, AppLifecycleState.resumed);
      await tester.pump();

      expect(gateway.aberturas, 2);
      expect(sessao.estado.value, isA<CameraPronta>());
    });

    testWidgets('paused também libera, e só uma vez', (tester) async {
      await inicializar(tester);
      final primeira = gateway.ultima;

      mudarCiclo(tester, AppLifecycleState.inactive);
      mudarCiclo(tester, AppLifecycleState.hidden);
      mudarCiclo(tester, AppLifecycleState.paused);
      // Sem frames em `paused`: a liberação sai pelo prazo de espera.
      await tester.pump(const Duration(milliseconds: 200));

      expect(primeira.liberacoes, 1);
    });

    testWidgets('liberar() explícito não é desfeito pelo resumed', (
      tester,
    ) async {
      await inicializar(tester);
      await _aguardar(tester, sessao.liberar());
      await tester.pump();

      mudarCiclo(tester, AppLifecycleState.inactive);
      mudarCiclo(tester, AppLifecycleState.resumed);
      await tester.pump();

      expect(gateway.aberturas, 1);
      expect(gateway.ultima.liberacoes, 1);
      expect(sessao.estado.value, isA<CameraNaoInicializada>());
    });

    testWidgets('resumed sem inicializar antes não abre a câmera', (
      tester,
    ) async {
      mudarCiclo(tester, AppLifecycleState.inactive);
      mudarCiclo(tester, AppLifecycleState.resumed);
      await tester.pump();

      expect(gateway.aberturas, 0);
    });

    testWidgets('permissão negada não reabre sozinha no resumed (sem loop)', (
      tester,
    ) async {
      gateway.erroAoAbrir = const CameraGatewayException(
        FalhaCamera.permissaoNegada,
      );
      await inicializar(tester);

      mudarCiclo(tester, AppLifecycleState.inactive);
      mudarCiclo(tester, AppLifecycleState.resumed);
      await tester.pump();

      expect(gateway.aberturas, 1);
      expect(sessao.estado.value, isA<CameraPermissaoNegada>());
    });

    testWidgets('permissão negada permanente reabre ao voltar das configs', (
      tester,
    ) async {
      gateway.erroAoAbrir = const CameraGatewayException(
        FalhaCamera.permissaoNegadaPermanente,
      );
      await inicializar(tester);
      gateway.erroAoAbrir = null;

      mudarCiclo(tester, AppLifecycleState.inactive);
      mudarCiclo(tester, AppLifecycleState.resumed);
      await tester.pump();

      expect(gateway.aberturas, 2);
      expect(sessao.estado.value, isA<CameraPronta>());
    });

    testWidgets('inactive e resumed no meio da abertura: conclui a mesma '
        'abertura, sem reabrir', (tester) async {
      final bloqueio = Completer<void>();
      gateway.bloqueioDaAbertura = bloqueio;
      unawaited(sessao.inicializar());
      await tester.pump();

      mudarCiclo(tester, AppLifecycleState.inactive);
      mudarCiclo(tester, AppLifecycleState.resumed);
      gateway.bloqueioDaAbertura = null;
      bloqueio.complete();
      await tester.pump();

      expect(gateway.aberturas, 1);
      expect(sessao.estado.value, isA<CameraPronta>());
    });

    testWidgets('resumed durante a liberação da abertura obsoleta (segundo '
        'plano): reabre e a tela não fica sem câmera', (tester) async {
      final abertura = Completer<void>();
      final liberacao = Completer<void>();
      gateway
        ..bloqueioDaAbertura = abertura
        ..bloqueioNaLiberacao = liberacao;
      unawaited(sessao.inicializar());
      await tester.pump();

      mudarCiclo(tester, AppLifecycleState.inactive);
      abertura.complete();
      await tester.pump();
      expect(gateway.ultima.liberacoes, 1);

      // O `resumed` chega com a liberação ainda em curso.
      mudarCiclo(tester, AppLifecycleState.resumed);
      gateway
        ..bloqueioDaAbertura = null
        ..bloqueioNaLiberacao = null;
      liberacao.complete();
      await tester.pump();
      await tester.pump();

      expect(gateway.aberturas, 2);
      expect(sessao.estado.value, isA<CameraPronta>());
    });

    testWidgets('abertura que termina em segundo plano é solta na hora', (
      tester,
    ) async {
      final bloqueio = Completer<void>();
      gateway.bloqueioDaAbertura = bloqueio;
      unawaited(sessao.inicializar());
      await tester.pump();

      mudarCiclo(tester, AppLifecycleState.inactive);
      bloqueio.complete();
      await tester.pump();

      expect(gateway.ultima.liberacoes, 1);
      expect(sessao.estado.value, isA<CameraNaoInicializada>());

      gateway.bloqueioDaAbertura = null;
      mudarCiclo(tester, AppLifecycleState.resumed);
      await tester.pump();

      expect(gateway.aberturas, 2);
      expect(sessao.estado.value, isA<CameraPronta>());
    });

    testWidgets('liberar durante a abertura descarta a câmera que chegar', (
      tester,
    ) async {
      final bloqueio = Completer<void>();
      gateway.bloqueioDaAbertura = bloqueio;
      unawaited(sessao.inicializar());
      await tester.pump();

      await _aguardar(tester, sessao.liberar());
      bloqueio.complete();
      await tester.pump();

      expect(gateway.ultima.liberacoes, 1);
      expect(sessao.estado.value, isA<CameraNaoInicializada>());
    });
  });

  group('corrida liberar -> inicializar', () {
    testWidgets('liberar e inicializar durante a abertura: reabre e fica '
        'pronta', (tester) async {
      final bloqueio = Completer<void>();
      gateway.bloqueioDaAbertura = bloqueio;
      unawaited(sessao.inicializar());
      await tester.pump();

      await _aguardar(tester, sessao.liberar());
      unawaited(sessao.inicializar());
      await tester.pump();
      bloqueio.complete();
      await tester.pump();
      await tester.pump();

      expect(gateway.aberturas, 2);
      expect(sessao.estado.value, isA<CameraPronta>());
      // A câmera da abertura obsoleta é solta; a nova fica de pé.
      expect(gateway.abertas.first.liberacoes, 1);
      expect(gateway.abertas.last.liberacoes, 0);
    });

    testWidgets('abertura obsoleta pendente: a nova só começa depois de a '
        'anterior terminar e soltar o controller (nunca dois vivos)', (
      tester,
    ) async {
      final bloqueio = Completer<void>();
      gateway.bloqueioDaAbertura = bloqueio;
      unawaited(sessao.inicializar());
      await tester.pump();

      await _aguardar(tester, sessao.liberar());
      unawaited(sessao.inicializar());
      await tester.pump();
      await tester.pump();

      expect(gateway.eventos, [
        'abrir',
      ], reason: 'a segunda abertura não pode começar com a primeira pendente');

      gateway.bloqueioDaAbertura = null;
      bloqueio.complete();
      await tester.pump();
      await tester.pump();
      await tester.pump();

      expect(gateway.eventos, ['abrir', 'liberar', 'abrir']);
      expect(sessao.estado.value, isA<CameraPronta>());
    });

    testWidgets('liberar e inicializar com a câmera pronta: a nova abertura só '
        'começa depois do dispose da anterior', (tester) async {
      await inicializar(tester);
      gateway.eventos.clear();

      unawaited(sessao.liberar());
      unawaited(sessao.inicializar());
      await tester.pump();
      await tester.pump();
      await tester.pump();

      expect(gateway.eventos, ['liberar', 'abrir']);
      expect(sessao.estado.value, isA<CameraPronta>());
    });

    testWidgets('estado detached (nem inactive, hidden ou paused) conta como '
        'primeiro plano ao inicializar', (tester) async {
      mudarCiclo(tester, AppLifecycleState.inactive);
      mudarCiclo(tester, AppLifecycleState.hidden);
      mudarCiclo(tester, AppLifecycleState.paused);
      mudarCiclo(tester, AppLifecycleState.detached);

      await inicializar(tester);

      expect(sessao.estado.value, isA<CameraPronta>());
      expect(gateway.ultima.liberacoes, 0);
    });

    testWidgets('liberar sem observador: o primeiro plano é relido no '
        'inicializar seguinte', (tester) async {
      await inicializar(tester);
      mudarCiclo(tester, AppLifecycleState.inactive);
      await tester.pump();
      await _aguardar(tester, sessao.liberar());
      // Sem observador (removido em `liberar`), este `resumed` não é visto.
      mudarCiclo(tester, AppLifecycleState.resumed);
      await tester.pump();

      await inicializar(tester);

      expect(sessao.estado.value, isA<CameraPronta>());
      expect(gateway.aberturas, 2);
    });
  });

  group('liberação segura', () {
    testWidgets('espera a captura pendente antes do dispose', (tester) async {
      await inicializar(tester);
      final ativa = gateway.ultima;
      final bloqueio = Completer<void>();
      ativa.bloqueioDaCaptura = bloqueio;

      final captura = sessao.capturar();
      unawaited(sessao.liberar());
      await tester.pump(const Duration(milliseconds: 300));

      expect(ativa.liberacoes, 0, reason: 'takePicture ainda em andamento');

      bloqueio.complete();
      final bytes = await _aguardar(tester, captura);
      await tester.pump();
      await tester.pump();

      expect(bytes, ativa.fotoTemporaria.bytes);
      expect(ativa.liberacoes, 1);
    });

    testWidgets('liberar() com o dispose de uma liberação anterior em curso só '
        'conclui depois dele', (tester) async {
      await inicializar(tester);
      final ativa = gateway.ultima;
      final bloqueio = Completer<void>();
      ativa.bloqueioDaCaptura = bloqueio;
      unawaited(sessao.capturar());

      unawaited(sessao.liberar());
      var segundaConcluiu = false;
      unawaited(sessao.liberar().then((_) => segundaConcluiu = true));
      await tester.pump(const Duration(milliseconds: 300));

      expect(ativa.liberacoes, 0);
      expect(segundaConcluiu, isFalse, reason: 'o dispose ainda não ocorreu');

      bloqueio.complete();
      await tester.pump();
      await tester.pump();
      await tester.pump();

      expect(ativa.liberacoes, 1);
      expect(segundaConcluiu, isTrue);
    });

    testWidgets('captura que nunca termina não segura o dispose além do '
        'prazo', (tester) async {
      final local = CameraPluginSession(
        gateway: gateway,
        esperaMaximaDaCaptura: const Duration(seconds: 1),
      );
      addTearDown(local.encerrar);
      unawaited(local.inicializar());
      await tester.pump();
      final ativa = gateway.ultima;
      ativa.bloqueioDaCaptura = Completer<void>(); // nunca completa
      unawaited(local.capturar().then<void>((_) {}, onError: (Object _) {}));

      unawaited(local.liberar());
      await tester.pump(const Duration(milliseconds: 500));
      expect(ativa.liberacoes, 0, reason: 'ainda dentro do prazo');

      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 200));

      expect(ativa.liberacoes, 1);
    });

    testWidgets('captura que falha no meio da liberação não impede o '
        'dispose e chega ao chamador como falha tipada', (tester) async {
      await inicializar(tester);
      final ativa = gateway.ultima;
      final bloqueio = Completer<void>();
      ativa
        ..bloqueioDaCaptura = bloqueio
        ..erroAoTirarFoto = StateError('interno');

      final captura = sessao.capturar();
      Object? erro;
      unawaited(captura.then<void>((_) {}, onError: (Object e) => erro = e));
      unawaited(sessao.liberar());
      await tester.pump(const Duration(milliseconds: 300));
      expect(ativa.liberacoes, 0);

      bloqueio.complete();
      await tester.pump();
      await tester.pump();
      await tester.pump();

      expect(erro, isA<ReparaFailure>());
      expect(ativa.liberacoes, 1);
    });

    testWidgets('emite "não inicializada" primeiro e só depois do frame faz o '
        'dispose do controller', (tester) async {
      await inicializar(tester);
      final ativa = gateway.ultima;
      gateway.eventos.clear();
      sessao.estado.addListener(
        () => gateway.eventos.add('estado:${sessao.estado.value.runtimeType}'),
      );

      unawaited(sessao.liberar());
      // Marca o fim do frame: o dispose só pode vir depois dela.
      SchedulerBinding.instance
        ..addPostFrameCallback((_) => gateway.eventos.add('fim-do-frame'))
        ..scheduleFrame();

      expect(sessao.estado.value, isA<CameraNaoInicializada>());
      expect(
        ativa.liberacoes,
        0,
        reason: 'o preview ainda pode estar na árvore',
      );
      expect(gateway.eventos, ['estado:CameraNaoInicializada']);

      await tester.pump();
      await tester.pump();

      expect(ativa.liberacoes, 1);
      expect(gateway.eventos, [
        'estado:CameraNaoInicializada',
        'fim-do-frame',
        'liberar',
      ]);
    });

    testWidgets('o dispose sai mesmo sem frame (app em segundo plano)', (
      tester,
    ) async {
      await inicializar(tester);
      final ativa = gateway.ultima;

      // `hidden` desliga os frames: o `endOfFrame` não chega e vale o prazo.
      mudarCiclo(tester, AppLifecycleState.inactive);
      mudarCiclo(tester, AppLifecycleState.hidden);
      await tester.pump(const Duration(milliseconds: 200));

      expect(ativa.liberacoes, 1);
      expect(sessao.estado.value, isA<CameraNaoInicializada>());

      mudarCiclo(tester, AppLifecycleState.inactive);
      mudarCiclo(tester, AppLifecycleState.resumed);
      await tester.pump();
      expect(gateway.aberturas, 2);
    });

    testWidgets('paused isolado (sem inactive antes) libera e resumed reabre', (
      tester,
    ) async {
      await inicializar(tester);
      final primeira = gateway.ultima;

      sessao.aoMudarCicloDeVida(AppLifecycleState.paused);
      await tester.pump();
      await tester.pump();
      expect(primeira.liberacoes, 1);
      expect(sessao.estado.value, isA<CameraNaoInicializada>());

      sessao.aoMudarCicloDeVida(AppLifecycleState.resumed);
      await tester.pump();
      expect(sessao.estado.value, isA<CameraPronta>());
      expect(gateway.aberturas, 2);
    });

    testWidgets('hidden isolado (sem inactive antes) libera e resumed reabre', (
      tester,
    ) async {
      await inicializar(tester);
      final primeira = gateway.ultima;

      sessao.aoMudarCicloDeVida(AppLifecycleState.hidden);
      await tester.pump();
      await tester.pump();
      expect(primeira.liberacoes, 1);
      expect(sessao.estado.value, isA<CameraNaoInicializada>());

      sessao.aoMudarCicloDeVida(AppLifecycleState.resumed);
      await tester.pump();
      expect(sessao.estado.value, isA<CameraPronta>());
      expect(gateway.aberturas, 2);
    });
  });

  group('erros e flash na fronteira', () {
    testWidgets('Error (não Exception) ao abrir vira indisponivel', (
      tester,
    ) async {
      gateway.erroAoAbrir = UnsupportedError('web /segredo');
      await inicializar(tester);

      expect(sessao.estado.value, isA<CameraIndisponivel>());
    });

    testWidgets('Error do plugin na captura vira capturaFalhou sem texto cru', (
      tester,
    ) async {
      await inicializar(tester);
      gateway.ultima.erroAoTirarFoto = UnsupportedError('segredo');

      final erro = await _aguardarErro(tester, sessao.capturar());

      expect(erro, isA<ReparaFailure>());
      expect(erro.toString(), isNot(contains('segredo')));
    });

    testWidgets('Error ao ler a foto apaga o temporário e vira falha tipada', (
      tester,
    ) async {
      await inicializar(tester);
      final foto = FakeFotoTemporaria(erroNaLeitura: StateError('x'));
      gateway.ultima.fotoTemporaria = foto;

      final erro = await _aguardarErro(tester, sessao.capturar());

      expect(erro, isA<ReparaFailure>());
      expect(foto.apagamentos, 1);
    });

    testWidgets('Error ao trocar o flash mantém o modo anterior', (
      tester,
    ) async {
      await inicializar(tester);
      gateway.ultima.erroNoFlash = StateError('x');

      await _aguardar(tester, sessao.definirFlash(ModoFlash.ligado));

      expect(sessao.flashAtual, ModoFlash.desligado);
    });

    testWidgets('flash trocado enquanto a câmera é liberada não vale depois', (
      tester,
    ) async {
      await inicializar(tester);
      final bloqueio = Completer<void>();
      gateway.ultima.bloqueioNoFlash = bloqueio;

      final troca = sessao.definirFlash(ModoFlash.ligado);
      unawaited(sessao.liberar());
      await tester.pump();
      bloqueio.complete();
      await _aguardar(tester, troca);

      expect(sessao.flashAtual, ModoFlash.desligado);
    });

    testWidgets('abrirConfiguracoes delega ao gateway', (tester) async {
      await _aguardar(tester, sessao.abrirConfiguracoes());

      expect(gateway.aberturasDeConfiguracoes, 1);
    });
  });

  group('encerrar', () {
    testWidgets('já vale encerrada antes do dispose: inicializar no meio não '
        'reabre', (tester) async {
      await inicializar(tester);

      unawaited(sessao.encerrar());
      unawaited(sessao.inicializar());
      await tester.pump();
      await tester.pump();
      await tester.pump();

      expect(gateway.aberturas, 1);
      expect(gateway.ultima.liberacoes, 1);
      // Nenhuma nova tentativa de abrir chegou a ser sinalizada.
      expect(estados.whereType<CameraInicializando>(), hasLength(1));
      expect(estados.last, isA<CameraNaoInicializada>());
    });

    testWidgets('libera a câmera e descarta o notifier', (tester) async {
      await inicializar(tester);
      final ativa = gateway.ultima;

      await _aguardar(tester, sessao.encerrar());

      expect(ativa.liberacoes, 1);
      expect(
        () => sessao.estado.addListener(() {}),
        throwsA(isA<FlutterError>()),
      );
    });

    testWidgets('é idempotente e inicializar depois não faz nada', (
      tester,
    ) async {
      await _aguardar(tester, sessao.encerrar());
      await _aguardar(tester, sessao.encerrar());
      await _aguardar(tester, sessao.inicializar());

      expect(gateway.aberturas, 0);
    });

    testWidgets('remove o observador de ciclo de vida', (tester) async {
      await inicializar(tester);
      await _aguardar(tester, sessao.encerrar());

      mudarCiclo(tester, AppLifecycleState.inactive);
      mudarCiclo(tester, AppLifecycleState.resumed);
      await tester.pump();

      expect(gateway.aberturas, 1);
    });
  });
}

/// Espera [futuro] dentro do `testWidgets` (tempo falso) sem travar.
Future<T> _aguardar<T>(WidgetTester tester, Future<T> futuro) async {
  T? resultado;
  Object? erro;
  var concluido = false;
  unawaited(
    futuro.then<void>(
      (valor) {
        resultado = valor;
        concluido = true;
      },
      onError: (Object e) {
        erro = e;
        concluido = true;
      },
    ),
  );
  await tester.pump();
  await tester.pump();
  expect(concluido, isTrue, reason: 'a captura não terminou');
  final falha = erro;
  if (falha != null) {
    throw falha;
  }
  return resultado as T;
}

Future<Object> _aguardarErro<T>(WidgetTester tester, Future<T> futuro) async {
  try {
    await _aguardar(tester, futuro);
  } on Object catch (erro) {
    return erro;
  }
  fail('era esperado um erro');
}
