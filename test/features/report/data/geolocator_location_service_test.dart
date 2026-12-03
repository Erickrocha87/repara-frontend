import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/report/data/geolocator_gateway.dart';
import 'package:repara/features/report/data/geolocator_location_service.dart';
import 'package:repara/features/report/data/location_service.dart';

import '../../../helpers/fakes/fake_geolocator_gateway.dart';

const _posicao = PosicaoBruta(
  latitude: -30.03,
  longitude: -51.22,
  precisaoMetros: 12.6,
);

void main() {
  late FakeGeolocatorGateway gateway;
  late GeolocatorLocationService servico;
  late List<LocationState> estados;
  StreamSubscription<LocationState>? assinatura;

  setUp(() {
    gateway = FakeGeolocatorGateway();
    servico = GeolocatorLocationService(
      gateway: gateway,
      timeoutPrimeiraLeitura: const Duration(seconds: 10),
    );
    estados = <LocationState>[];
  });

  void observar() {
    assinatura = servico.observar().listen(estados.add);
  }

  /// `testWidgets` que, ao fim, cancela a assinatura (e o timer do timeout)
  /// antes da checagem de timers pendentes do framework.
  void caso(String nome, Future<void> Function(WidgetTester tester) corpo) {
    testWidgets(nome, (tester) async {
      await corpo(tester);
      unawaited(assinatura?.cancel());
      await tester.pump();
    });
  }

  void mudarCiclo(WidgetTester tester, AppLifecycleState estado) {
    tester.binding.handleAppLifecycleStateChanged(estado);
  }

  caso('serviço desligado emite servicoDesligado sem pedir permissão', (
    tester,
  ) async {
    gateway.ligado = false;
    observar();
    await tester.pump();

    expect(estados, [
      isA<LocationAdquirindo>(),
      isA<LocationServicoDesligado>(),
    ]);
    expect(gateway.pedidosDePermissao, 0);
    expect(gateway.escutas, 0);
  });

  caso('permissão negada: pede uma vez e emite permissaoNegada', (
    tester,
  ) async {
    gateway.permissao = PermissaoLocalizacao.negada;
    observar();
    await tester.pump();

    expect(estados, [
      isA<LocationAdquirindo>(),
      isA<LocationPermissaoNegada>(),
    ]);
    expect(gateway.pedidosDePermissao, 1);
    expect(gateway.escutas, 0);
  });

  caso('permissão negada e depois concedida no pedido: lê posição', (
    tester,
  ) async {
    gateway.permissao = PermissaoLocalizacao.negada;
    gateway.permissaoAposPedido = PermissaoLocalizacao.concedida;
    observar();
    await tester.pump();

    expect(gateway.pedidosDePermissao, 1);
    expect(gateway.escutas, 1);
    expect(estados, [isA<LocationAdquirindo>()]);
  });

  caso('pedirPermissao false: nunca pede e emite permissaoNegada', (
    tester,
  ) async {
    gateway.permissao = PermissaoLocalizacao.negada;
    gateway.permissaoAposPedido = PermissaoLocalizacao.concedida;
    assinatura = servico.observar(pedirPermissao: false).listen(estados.add);
    await tester.pump();

    expect(estados, [
      isA<LocationAdquirindo>(),
      isA<LocationPermissaoNegada>(),
    ]);
    expect(gateway.pedidosDePermissao, 0);
    expect(gateway.escutas, 0);
  });

  caso('pedirPermissao false com permissão concedida: lê posição', (
    tester,
  ) async {
    gateway.permissao = PermissaoLocalizacao.concedida;
    assinatura = servico.observar(pedirPermissao: false).listen(estados.add);
    await tester.pump();

    expect(gateway.pedidosDePermissao, 0);
    expect(gateway.escutas, 1);
    expect(estados, [isA<LocationAdquirindo>()]);
  });

  caso('pedirPermissao true explícito pede a permissão', (tester) async {
    gateway.permissao = PermissaoLocalizacao.negada;
    assinatura = servico.observar(pedirPermissao: true).listen(estados.add);
    await tester.pump();

    expect(gateway.pedidosDePermissao, 1);
  });

  caso('o padrão de observar pede a permissão', (tester) async {
    gateway.permissao = PermissaoLocalizacao.negada;
    assinatura = servico.observar().listen(estados.add);
    await tester.pump();

    expect(gateway.pedidosDePermissao, 1);
  });

  caso('pedirPermissao false com negada permanente: emite o estado sem pedir', (
    tester,
  ) async {
    gateway.permissao = PermissaoLocalizacao.negadaPermanente;
    assinatura = servico.observar(pedirPermissao: false).listen(estados.add);
    await tester.pump();

    expect(estados, [
      isA<LocationAdquirindo>(),
      isA<LocationPermissaoNegadaPermanente>(),
    ]);
    expect(gateway.pedidosDePermissao, 0);
    expect(gateway.escutas, 0);
  });

  caso('pedirPermissao false com serviço desligado: emite o estado sem pedir', (
    tester,
  ) async {
    gateway.ligado = false;
    assinatura = servico.observar(pedirPermissao: false).listen(estados.add);
    await tester.pump();

    expect(estados, [
      isA<LocationAdquirindo>(),
      isA<LocationServicoDesligado>(),
    ]);
    expect(gateway.pedidosDePermissao, 0);
    expect(gateway.escutas, 0);
  });

  caso('pedirPermissao false: negada, resumed e depois concedida emite posição '
      'sem diálogo', (tester) async {
    gateway.permissao = PermissaoLocalizacao.negada;
    assinatura = servico.observar(pedirPermissao: false).listen(estados.add);
    await tester.pump();
    expect(estados.last, isA<LocationPermissaoNegada>());

    mudarCiclo(tester, AppLifecycleState.inactive);
    mudarCiclo(tester, AppLifecycleState.resumed);
    await tester.pump();
    expect(estados.last, isA<LocationPermissaoNegada>());
    expect(gateway.pedidosDePermissao, 0);

    gateway.permissao = PermissaoLocalizacao.concedida;
    mudarCiclo(tester, AppLifecycleState.inactive);
    mudarCiclo(tester, AppLifecycleState.resumed);
    await tester.pump();
    expect(gateway.escutas, 1);
    gateway.emitir(_posicao);
    await tester.pump();

    expect(estados.last, isA<LocationPronto>());
    expect(gateway.pedidosDePermissao, 0);
  });

  caso('negada permanentemente: não pede e emite o estado', (tester) async {
    gateway.permissao = PermissaoLocalizacao.negadaPermanente;
    observar();
    await tester.pump();

    expect(estados, [
      isA<LocationAdquirindo>(),
      isA<LocationPermissaoNegadaPermanente>(),
    ]);
    expect(gateway.pedidosDePermissao, 0);
    expect(gateway.escutas, 0);
  });

  caso('erro no pedido de permissão vira indisponivel', (tester) async {
    gateway.permissao = PermissaoLocalizacao.negada;
    gateway.erroNoPedido = Exception('detalhe interno do plugin');
    observar();
    await tester.pump();

    expect(estados.last, isA<LocationIndisponivel>());
  });

  caso('erro tipado no pedido é traduzido pela falha', (tester) async {
    gateway.permissao = PermissaoLocalizacao.negada;
    gateway.erroNoPedido = const LocalizacaoGatewayException(
      FalhaLocalizacao.permissaoNegada,
    );
    observar();
    await tester.pump();

    expect(estados.last, isA<LocationPermissaoNegada>());
  });

  caso('posição vira pronto com precisão arredondada', (tester) async {
    observar();
    await tester.pump();
    gateway.emitir(_posicao);
    await tester.pump();

    final pronto = estados.last as LocationPronto;
    expect(pronto.precisaoMetros, 13);
    expect(
      pronto.coordenada,
      const Coordenada(latitude: -30.03, longitude: -51.22),
    );
  });

  caso('novas posições seguem atualizando o pronto', (tester) async {
    observar();
    await tester.pump();
    gateway.emitir(_posicao);
    gateway.emitir(
      const PosicaoBruta(latitude: 1, longitude: 2, precisaoMetros: 4.2),
    );
    await tester.pump();

    expect((estados.last as LocationPronto).precisaoMetros, 4);
    expect(estados.whereType<LocationPronto>(), hasLength(2));
  });

  caso('sem primeira posição no prazo: indisponivel, mas a leitura continua', (
    tester,
  ) async {
    observar();
    await tester.pump();
    await tester.pump(const Duration(seconds: 11));

    expect(estados.last, isA<LocationIndisponivel>());
    expect(gateway.cancelamentos, 0);
  });

  caso('posição que chega depois do timeout volta a pronto', (tester) async {
    observar();
    await tester.pump();
    await tester.pump(const Duration(seconds: 11));
    expect(estados.last, isA<LocationIndisponivel>());

    gateway.emitir(_posicao);
    await tester.pump();

    expect(estados.last, isA<LocationPronto>());
    expect(estados.whereType<LocationIndisponivel>(), hasLength(1));
  });

  caso('timeout emite indisponivel uma só vez', (tester) async {
    observar();
    await tester.pump();
    await tester.pump(const Duration(seconds: 60));

    expect(estados.whereType<LocationIndisponivel>(), hasLength(1));
  });

  caso('Error (não Exception) no pedido de permissão vira indisponivel', (
    tester,
  ) async {
    gateway.permissao = PermissaoLocalizacao.negada;
    gateway.erroNoPedido = UnsupportedError('web');
    observar();
    await tester.pump();

    expect(estados.last, isA<LocationIndisponivel>());
  });

  caso('falha ao criar o stream de posições (sem suporte) vira indisponivel', (
    tester,
  ) async {
    gateway.erroAoCriarStream = UnsupportedError('web');
    observar();
    await tester.pump();

    expect(estados.last, isA<LocationIndisponivel>());
    expect(gateway.escutas, 0);
  });

  caso('abrirConfiguracoes sem estado anterior abre a do app', (tester) async {
    unawaited(servico.abrirConfiguracoes());
    await tester.pump();

    expect(gateway.aberturasDoApp, 1);
  });

  caso('depois de serviço desligado, um estado pronto volta a abrir a do app', (
    tester,
  ) async {
    gateway.ligado = false;
    observar();
    await tester.pump();
    gateway.ligado = true;
    mudarCiclo(tester, AppLifecycleState.inactive);
    mudarCiclo(tester, AppLifecycleState.resumed);
    await tester.pump();
    gateway.emitir(_posicao);
    await tester.pump();
    expect(estados.last, isA<LocationPronto>());

    unawaited(servico.abrirConfiguracoes());
    await tester.pump();

    expect(gateway.aberturasDoApp, 1);
    expect(gateway.aberturasDeLocalizacao, 0);
  });

  caso('posição antes do prazo cancela o timeout', (tester) async {
    observar();
    await tester.pump();
    gateway.emitir(_posicao);
    await tester.pump(const Duration(seconds: 30));

    expect(estados.last, isA<LocationPronto>());
    expect(estados.whereType<LocationIndisponivel>(), isEmpty);
  });

  caso('erro de serviço desligado no stream vira servicoDesligado', (
    tester,
  ) async {
    observar();
    await tester.pump();
    gateway.emitirErro(
      const LocalizacaoGatewayException(FalhaLocalizacao.servicoDesligado),
    );
    await tester.pump();

    expect(estados.last, isA<LocationServicoDesligado>());
    expect(gateway.cancelamentos, 1);
  });

  caso('erro desconhecido no stream vira indisponivel', (tester) async {
    observar();
    await tester.pump();
    gateway.emitirErro(Exception('x'));
    await tester.pump();

    expect(estados.last, isA<LocationIndisponivel>());
  });

  caso('cancelar a assinatura cancela a leitura do plugin', (tester) async {
    observar();
    await tester.pump();
    expect(gateway.escutas, 1);

    unawaited(assinatura?.cancel());
    await tester.pump();

    expect(gateway.cancelamentos, 1);
  });

  caso('inactive cancela a leitura; resumed retoma e checa de novo', (
    tester,
  ) async {
    observar();
    await tester.pump();
    gateway.emitir(_posicao);
    await tester.pump();

    mudarCiclo(tester, AppLifecycleState.inactive);
    await tester.pump();
    expect(gateway.cancelamentos, 1);

    mudarCiclo(tester, AppLifecycleState.resumed);
    await tester.pump();
    expect(gateway.escutas, 2);
    expect(gateway.verificacoesDePermissao, 2);
    expect(estados.last, isA<LocationAdquirindo>());
  });

  // O `AppLifecycleListener` valida as transições, então só dá para isolar
  // `hidden`/`paused` com o app já fora do primeiro plano ao assinar. Nesse
  // caso a assinatura sincroniza o estado do binding e não lê o GPS.
  caso('assinar com o app em inactive não lê o GPS; resumed retoma', (
    tester,
  ) async {
    mudarCiclo(tester, AppLifecycleState.inactive);
    observar();
    await tester.pump();
    expect(gateway.escutas, 0);

    mudarCiclo(tester, AppLifecycleState.resumed);
    await tester.pump();
    expect(gateway.escutas, 1);
  });

  caso('assinar com o app em hidden não lê o GPS; resumed retoma', (
    tester,
  ) async {
    mudarCiclo(tester, AppLifecycleState.inactive);
    mudarCiclo(tester, AppLifecycleState.hidden);
    observar();
    await tester.pump();
    expect(gateway.escutas, 0);

    mudarCiclo(tester, AppLifecycleState.inactive);
    mudarCiclo(tester, AppLifecycleState.resumed);
    await tester.pump();
    expect(gateway.escutas, 1);
  });

  caso('assinar com o app em paused não lê o GPS; resumed retoma', (
    tester,
  ) async {
    mudarCiclo(tester, AppLifecycleState.inactive);
    mudarCiclo(tester, AppLifecycleState.hidden);
    mudarCiclo(tester, AppLifecycleState.paused);
    observar();
    await tester.pump();
    expect(gateway.escutas, 0);

    mudarCiclo(tester, AppLifecycleState.hidden);
    mudarCiclo(tester, AppLifecycleState.inactive);
    mudarCiclo(tester, AppLifecycleState.resumed);
    await tester.pump();
    expect(gateway.escutas, 1);
  });

  caso('assinar com o app em detached conta como primeiro plano', (
    tester,
  ) async {
    mudarCiclo(tester, AppLifecycleState.inactive);
    mudarCiclo(tester, AppLifecycleState.hidden);
    mudarCiclo(tester, AppLifecycleState.paused);
    mudarCiclo(tester, AppLifecycleState.detached);
    observar();
    await tester.pump();

    expect(gateway.escutas, 1);
  });

  caso('paused também cancela a leitura', (tester) async {
    observar();
    await tester.pump();

    mudarCiclo(tester, AppLifecycleState.inactive);
    mudarCiclo(tester, AppLifecycleState.hidden);
    mudarCiclo(tester, AppLifecycleState.paused);
    await tester.pump();

    expect(gateway.cancelamentos, 1);
    expect(gateway.escutas, 1);
  });

  caso('resumed após negação não reabre o pedido de permissão', (tester) async {
    gateway.permissao = PermissaoLocalizacao.negada;
    observar();
    await tester.pump();
    expect(gateway.pedidosDePermissao, 1);

    mudarCiclo(tester, AppLifecycleState.inactive);
    mudarCiclo(tester, AppLifecycleState.resumed);
    await tester.pump();

    expect(gateway.pedidosDePermissao, 1);
    expect(estados.last, isA<LocationPermissaoNegada>());
  });

  caso('resumed depois de ligar a permissão nas configurações lê GPS', (
    tester,
  ) async {
    gateway.permissao = PermissaoLocalizacao.negadaPermanente;
    observar();
    await tester.pump();
    expect(estados.last, isA<LocationPermissaoNegadaPermanente>());

    gateway.permissao = PermissaoLocalizacao.concedida;
    mudarCiclo(tester, AppLifecycleState.inactive);
    mudarCiclo(tester, AppLifecycleState.resumed);
    await tester.pump();

    expect(gateway.escutas, 1);
  });

  caso('diálogo de permissão (inactive/resumed no meio) não reinicia', (
    tester,
  ) async {
    gateway.permissao = PermissaoLocalizacao.negada;
    gateway.permissaoAposPedido = PermissaoLocalizacao.concedida;
    observar();
    // Antes de a checagem terminar, o app passa por inactive e resumed.
    mudarCiclo(tester, AppLifecycleState.inactive);
    mudarCiclo(tester, AppLifecycleState.resumed);
    await tester.pump();

    expect(gateway.pedidosDePermissao, 1);
    expect(gateway.escutas, 1);
  });

  caso('fim da checagem em segundo plano não abre a leitura', (tester) async {
    observar();
    mudarCiclo(tester, AppLifecycleState.inactive);
    await tester.pump();
    expect(gateway.escutas, 0);

    mudarCiclo(tester, AppLifecycleState.resumed);
    await tester.pump();
    expect(gateway.escutas, 1);
  });

  caso('abrirConfiguracoes: serviço desligado abre a de localização', (
    tester,
  ) async {
    gateway.ligado = false;
    observar();
    await tester.pump();

    unawaited(servico.abrirConfiguracoes());
    await tester.pump();

    expect(gateway.aberturasDeLocalizacao, 1);
    expect(gateway.aberturasDoApp, 0);
  });

  caso('abrirConfiguracoes: permissão negada abre a do app', (tester) async {
    gateway.permissao = PermissaoLocalizacao.negadaPermanente;
    observar();
    await tester.pump();

    unawaited(servico.abrirConfiguracoes());
    await tester.pump();

    expect(gateway.aberturasDoApp, 1);
    expect(gateway.aberturasDeLocalizacao, 0);
  });

  test('permissao consulta sem abrir o diálogo do sistema', () async {
    gateway.permissao = PermissaoLocalizacao.negada;

    expect(await servico.permissao(), PermissaoLocalizacao.negada);
    expect(gateway.verificacoesDePermissao, 1);
    expect(gateway.pedidosDePermissao, 0);
  });

  test('permissao devolve concedida e negada permanente', () async {
    gateway.permissao = PermissaoLocalizacao.concedida;
    expect(await servico.permissao(), PermissaoLocalizacao.concedida);

    gateway.permissao = PermissaoLocalizacao.negadaPermanente;
    expect(await servico.permissao(), PermissaoLocalizacao.negadaPermanente);
    expect(gateway.pedidosDePermissao, 0);
  });

  test(
    'pedirPermissao abre o diálogo e devolve a resposta concedida',
    () async {
      gateway.permissao = PermissaoLocalizacao.negada;
      gateway.permissaoAposPedido = PermissaoLocalizacao.concedida;

      expect(await servico.pedirPermissao(), PermissaoLocalizacao.concedida);
      expect(gateway.pedidosDePermissao, 1);
    },
  );

  test(
    'pedirPermissao devolve negada permanente quando o usuário nega',
    () async {
      gateway.permissao = PermissaoLocalizacao.negada;
      gateway.permissaoAposPedido = PermissaoLocalizacao.negadaPermanente;

      expect(
        await servico.pedirPermissao(),
        PermissaoLocalizacao.negadaPermanente,
      );
      expect(gateway.pedidosDePermissao, 1);
    },
  );

  test(
    'pedirPermissao devolve negada quando o usuário recusa de novo',
    () async {
      gateway.permissao = PermissaoLocalizacao.negada;

      expect(await servico.pedirPermissao(), PermissaoLocalizacao.negada);
      expect(gateway.pedidosDePermissao, 1);
    },
  );

  test('toString dos estados não expõe coordenada nem precisão', () {
    const pronto = LocationPronto(
      coordenada: Coordenada(latitude: -30.031234, longitude: -51.229876),
      precisaoMetros: 13,
    );
    final textos = <String>[
      pronto.toString(),
      _posicao.toString(),
      const LocalizacaoGatewayException(FalhaLocalizacao.indisponivel)
          .toString(),
    ];
    for (final texto in textos) {
      expect(texto, isNot(contains('30.03')));
      expect(texto, isNot(contains('51.22')));
      expect(texto, isNot(contains('12.6')));
      expect(texto, isNot(contains('13')));
    }
  });
}
