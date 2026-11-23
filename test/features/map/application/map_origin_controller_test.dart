import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/application/nearby_demands_state.dart';
import 'package:repara/features/demands/data/mock/demo_layout.dart';
import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_detalhe.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/demanda_semelhante.dart';
import 'package:repara/features/demands/domain/repositories/repara_repository.dart';
import 'package:repara/features/map/application/map_origin_controller.dart';
import 'package:repara/features/map/application/map_origin_state.dart';
import 'package:repara/features/map/domain/map_region.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/data/location_service.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';
import 'package:repara/features/tracking/domain/acompanhamento_demanda.dart';
import 'package:repara/features/tracking/domain/ocorrencia_resumo.dart';

import '../../../helpers/fakes/fake_location_service.dart';

const _usuario = Coordenada(latitude: -23.5500, longitude: -46.6300);

/// ~500 m ao norte de [_usuario].
const _perto = Coordenada(latitude: -23.5455, longitude: -46.6300);

/// ~1330 m ao norte de [_usuario].
const _longe = Coordenada(latitude: -23.5380, longitude: -46.6300);

LocationPronto _pronto(Coordenada c, {double precisao = 12}) =>
    LocationPronto(coordenada: c, precisaoMetros: precisao);

Future<void> _pump() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

({ProviderContainer container, FakeLocationService fake}) _setup({
  ReparaRepository? repository,
}) {
  final fake = FakeLocationService();
  final container = ProviderContainer(
    overrides: [
      locationServiceProvider.overrideWithValue(fake),
      if (repository != null)
        reparaRepositoryProvider.overrideWithValue(repository),
    ],
  );
  addTearDown(() async {
    container.dispose();
    await fake.fechar();
  });
  return (container: container, fake: fake);
}

void main() {
  group('MapOriginController: estados', () {
    test('começa aguardando a localização', () {
      final (:container, :fake) = _setup();
      expect(
        container.read(mapOriginControllerProvider),
        isA<MapAguardandoLocalizacao>(),
      );
      expect(fake.pedidosDePermissaoRecebidos, isEmpty);
    });

    test('LocationAdquirindo mantém aguardando', () async {
      final (:container, :fake) = _setup();
      container.listen(mapOriginControllerProvider, (_, _) {});
      container.read(mapOriginControllerProvider.notifier).iniciar();
      await _pump();
      expect(
        container.read(mapOriginControllerProvider),
        isA<MapAguardandoLocalizacao>(),
      );
    });

    test('LocationPronto vira MapNoUsuario com origem e precisão', () async {
      final (:container, :fake) = _setup();
      container.listen(mapOriginControllerProvider, (_, _) {});
      container.read(mapOriginControllerProvider.notifier).iniciar();
      await _pump();

      fake.emitir(_pronto(_usuario, precisao: 8));
      await _pump();

      final state = container.read(mapOriginControllerProvider);
      expect(state, isA<MapNoUsuario>());
      final usuario = state as MapNoUsuario;
      expect(usuario.origem, _usuario);
      expect(usuario.ultimaLeitura, _usuario);
      expect(usuario.precisao, 8);
    });

    // (estado, motivo, assinatura segue aberta?). Indisponível (inclui o estouro
    // de prazo) cancela: sem GPS contínuo; os demais só ouvem o ciclo de vida.
    final motivos = <String, (LocationState, MapMotivoDemonstracao, bool)>{
      'negada': (
        const LocationPermissaoNegada(),
        MapMotivoDemonstracao.permissaoNegada,
        true,
      ),
      'negada permanente': (
        const LocationPermissaoNegadaPermanente(),
        MapMotivoDemonstracao.permissaoNegadaPermanente,
        true,
      ),
      'serviço desligado': (
        const LocationServicoDesligado(),
        MapMotivoDemonstracao.servicoDesligado,
        true,
      ),
      'indisponível / estouro de prazo': (
        const LocationIndisponivel(),
        MapMotivoDemonstracao.indisponivel,
        false,
      ),
    };
    for (final MapEntry(key: nome, value: (estado, motivo, segueAberta))
        in motivos.entries) {
      test('$nome vira MapEmDemonstracao($motivo)', () async {
        final (:container, :fake) = _setup();
        container.listen(mapOriginControllerProvider, (_, _) {});
        container.read(mapOriginControllerProvider.notifier).iniciar();
        await _pump();

        fake.emitir(estado);
        await _pump();

        expect(
          container.read(mapOriginControllerProvider),
          isA<MapEmDemonstracao>().having((s) => s.motivo, 'motivo', motivo),
        );
        expect(fake.temOuvinte, segueAberta);
      });
    }

    test('erro no stream vira demonstração por indisponível', () async {
      final erro = _ErroService();
      final container = ProviderContainer(
        overrides: [locationServiceProvider.overrideWithValue(erro)],
      );
      addTearDown(container.dispose);
      container.listen(mapOriginControllerProvider, (_, _) {});
      container.read(mapOriginControllerProvider.notifier).iniciar();
      await _pump();

      expect(
        container.read(mapOriginControllerProvider),
        isA<MapEmDemonstracao>().having(
          (s) => s.motivo,
          'motivo',
          MapMotivoDemonstracao.indisponivel,
        ),
      );
    });

    test('recusar: aguardando vira demonstração e cancela a leitura', () async {
      final (:container, :fake) = _setup();
      final controller = container.read(mapOriginControllerProvider.notifier);
      container.listen(mapOriginControllerProvider, (_, _) {});
      controller.iniciar();
      await _pump();
      fake.emitir(const LocationPermissaoNegada());
      await _pump();

      controller.recusar();
      await _pump();

      expect(
        container.read(mapOriginControllerProvider),
        isA<MapEmDemonstracao>().having(
          (s) => s.motivo,
          'motivo',
          MapMotivoDemonstracao.usuarioRecusou,
        ),
      );
      expect(fake.temOuvinte, isFalse);
    });

    test('recusar a partir da demonstração troca o motivo e cancela', () async {
      final (:container, :fake) = _setup();
      final controller = container.read(mapOriginControllerProvider.notifier);
      container.listen(mapOriginControllerProvider, (_, _) {});
      controller.iniciar();
      await _pump();
      fake.emitir(const LocationServicoDesligado());
      await _pump();
      expect(fake.temOuvinte, isTrue);

      controller.recusar();
      await _pump();

      expect(
        container.read(mapOriginControllerProvider),
        const MapEmDemonstracao(motivo: MapMotivoDemonstracao.usuarioRecusou),
      );
      expect(fake.temOuvinte, isFalse);
    });

    test('recusar com o usuário já posicionado não muda o estado', () async {
      final (:container, :fake) = _setup();
      final controller = container.read(mapOriginControllerProvider.notifier);
      container.listen(mapOriginControllerProvider, (_, _) {});
      controller.iniciar();
      await _pump();
      fake.emitir(_pronto(_usuario));
      await _pump();

      controller.recusar();

      expect(container.read(mapOriginControllerProvider), isA<MapNoUsuario>());
    });

    test(
      'falha ao centralizar não rebaixa o usuário para demonstração',
      () async {
        final (:container, :fake) = _setup();
        final controller = container.read(mapOriginControllerProvider.notifier);
        container.listen(mapOriginControllerProvider, (_, _) {});
        controller.iniciar();
        await _pump();
        fake.emitir(_pronto(_usuario));
        await _pump();

        controller.centralizar();
        await _pump();
        fake.emitir(const LocationServicoDesligado());
        await _pump();

        final state = container.read(mapOriginControllerProvider);
        expect(state, isA<MapNoUsuario>());
        expect((state as MapNoUsuario).origem, _usuario);
      },
    );
  });

  group('MapOriginController: permissão e configurações', () {
    test('iniciar usa pedirPermissao:false', () async {
      final (:container, :fake) = _setup();
      container.read(mapOriginControllerProvider.notifier).iniciar();
      await _pump();
      expect(fake.pedidosDePermissaoRecebidos, [false]);
    });

    test('permitir usa pedirPermissao:true', () async {
      final (:container, :fake) = _setup();
      container.read(mapOriginControllerProvider.notifier).permitir();
      await _pump();
      expect(fake.pedidosDePermissaoRecebidos, [true]);
    });

    test('abrirConfiguracoes delega ao LocationService', () async {
      final (:container, :fake) = _setup();
      await container
          .read(mapOriginControllerProvider.notifier)
          .abrirConfiguracoes();
      expect(fake.aberturasDeConfiguracoes, 1);
    });

    test('abrirConfiguracoes que falha não propaga e reporta o erro', () async {
      final container = ProviderContainer(
        overrides: [locationServiceProvider.overrideWithValue(_ErroService())],
      );
      addTearDown(container.dispose);
      final previous = FlutterError.onError;
      final reported = <FlutterErrorDetails>[];
      FlutterError.onError = reported.add;
      addTearDown(() => FlutterError.onError = previous);

      await container
          .read(mapOriginControllerProvider.notifier)
          .abrirConfiguracoes();

      expect(reported, hasLength(1));
    });

    test('tentarDeNovo cancela a leitura anterior e assina de novo', () async {
      final (:container, :fake) = _setup();
      final controller = container.read(mapOriginControllerProvider.notifier);
      container.listen(mapOriginControllerProvider, (_, _) {});
      controller.iniciar();
      await _pump();
      fake.emitir(const LocationIndisponivel());
      await _pump();

      controller.tentarDeNovo();
      await _pump();

      expect(fake.pedidosDePermissaoRecebidos, [false, false]);
      fake.emitir(_pronto(_usuario));
      await _pump();
      expect(container.read(mapOriginControllerProvider), isA<MapNoUsuario>());
      expect(fake.temOuvinte, isFalse);
    });

    test(
      'posição que chega depois da demonstração troca para o usuário',
      () async {
        final (:container, :fake) = _setup();
        container.listen(mapOriginControllerProvider, (_, _) {});
        container.read(mapOriginControllerProvider.notifier).iniciar();
        await _pump();
        fake.emitir(const LocationServicoDesligado());
        await _pump();
        expect(
          container.read(mapOriginControllerProvider),
          isA<MapEmDemonstracao>(),
        );

        fake.emitir(_pronto(_usuario));
        await _pump();

        final state = container.read(mapOriginControllerProvider);
        expect(state, isA<MapNoUsuario>());
        expect((state as MapNoUsuario).origem, _usuario);
      },
    );
  });

  group('MapOriginController: leitura única', () {
    test('cancela a assinatura na primeira LocationPronto', () async {
      final (:container, :fake) = _setup();
      container.listen(mapOriginControllerProvider, (_, _) {});
      container.read(mapOriginControllerProvider.notifier).iniciar();
      await _pump();
      expect(fake.temOuvinte, isTrue);

      fake.emitir(_pronto(_usuario));
      await _pump();
      expect(fake.temOuvinte, isFalse);

      // Uma segunda leitura emitida depois não é escutada.
      fake.emitir(_pronto(_longe));
      await _pump();
      final state = container.read(mapOriginControllerProvider) as MapNoUsuario;
      expect(state.ultimaLeitura, _usuario);
    });

    test('parar cancela a assinatura', () async {
      final (:container, :fake) = _setup();
      final controller = container.read(mapOriginControllerProvider.notifier);
      container.listen(mapOriginControllerProvider, (_, _) {});
      controller.iniciar();
      await _pump();
      expect(fake.temOuvinte, isTrue);

      controller.parar();
      await _pump();

      expect(fake.temOuvinte, isFalse);
    });

    test('parar e suspenderParaRegistro avisam em leituraEncerrada', () async {
      final (:container, :fake) = _setup();
      final controller = container.read(mapOriginControllerProvider.notifier);
      container.listen(mapOriginControllerProvider, (_, _) {});
      expect(controller.leituraEncerrada.value, 0);

      controller.parar();
      expect(controller.leituraEncerrada.value, 1);

      controller.suspenderParaRegistro();
      expect(controller.leituraEncerrada.value, 2);
      expect(fake.temOuvinte, isFalse);
    });

    group('retomar', () {
      test('aguardando: assina de novo sem pedir permissão', () async {
        final (:container, :fake) = _setup();
        final controller = container.read(mapOriginControllerProvider.notifier);
        container.listen(mapOriginControllerProvider, (_, _) {});
        controller.iniciar();
        await _pump();
        controller.parar();
        await _pump();
        expect(fake.temOuvinte, isFalse);

        controller.retomar();
        await _pump();

        expect(fake.temOuvinte, isTrue);
        expect(fake.pedidosDePermissaoRecebidos, [false, false]);
      });

      test('demonstração sem "Agora não": assina de novo', () async {
        final (:container, :fake) = _setup();
        final controller = container.read(mapOriginControllerProvider.notifier);
        container.listen(mapOriginControllerProvider, (_, _) {});
        controller.iniciar();
        await _pump();
        fake.emitir(const LocationPermissaoNegadaPermanente());
        await _pump();
        controller.parar();
        await _pump();
        expect(fake.temOuvinte, isFalse);

        controller.retomar();
        await _pump();

        expect(fake.temOuvinte, isTrue);
      });

      test('"Agora não" não é desfeito', () async {
        final (:container, :fake) = _setup();
        final controller = container.read(mapOriginControllerProvider.notifier);
        container.listen(mapOriginControllerProvider, (_, _) {});
        controller.recusar();

        controller.retomar();
        await _pump();

        expect(fake.temOuvinte, isFalse);
        expect(fake.pedidosDePermissaoRecebidos, isEmpty);
      });

      test('é idempotente: com a leitura ativa não assina de novo', () async {
        final (:container, :fake) = _setup();
        final controller = container.read(mapOriginControllerProvider.notifier);
        container.listen(mapOriginControllerProvider, (_, _) {});
        controller.iniciar();
        await _pump();

        controller.retomar();
        controller.retomar();
        await _pump();

        expect(fake.temOuvinte, isTrue);
        expect(fake.pedidosDePermissaoRecebidos, [false]);
      });

      test('"indisponível" não é retomado: só "Tentar de novo"', () async {
        final (:container, :fake) = _setup();
        final controller = container.read(mapOriginControllerProvider.notifier);
        container.listen(mapOriginControllerProvider, (_, _) {});
        controller.iniciar();
        await _pump();
        fake.emitir(const LocationIndisponivel());
        await _pump();
        final estado = container.read(mapOriginControllerProvider);
        expect(estado, isA<MapEmDemonstracao>());
        expect(
          (estado as MapEmDemonstracao).motivo,
          MapMotivoDemonstracao.indisponivel,
        );

        controller.retomar();
        await _pump();

        expect(fake.temOuvinte, isFalse);
        expect(fake.pedidosDePermissaoRecebidos, [false]);

        controller.tentarDeNovo();
        await _pump();
        expect(fake.temOuvinte, isTrue);
      });

      test('com o registro em andamento não faz nada até ele acabar', () async {
        final (:container, :fake) = _setup();
        final controller = container.read(mapOriginControllerProvider.notifier);
        container.listen(mapOriginControllerProvider, (_, _) {});
        controller.iniciar();
        await _pump();

        controller.suspenderParaRegistro();
        await _pump();
        expect(controller.emRegistro, isTrue);
        expect(fake.temOuvinte, isFalse);

        controller.retomar();
        await _pump();
        expect(fake.temOuvinte, isFalse);

        controller.encerrarRegistro();
        controller.retomar();
        await _pump();
        expect(controller.emRegistro, isFalse);
        expect(fake.temOuvinte, isTrue);
      });

      test('com o usuário posicionado não faz nada', () async {
        final (:container, :fake) = _setup();
        final controller = container.read(mapOriginControllerProvider.notifier);
        container.listen(mapOriginControllerProvider, (_, _) {});
        controller.iniciar();
        await _pump();
        fake.emitir(_pronto(_usuario));
        await _pump();

        controller.retomar();
        await _pump();

        expect(fake.temOuvinte, isFalse);
        expect(fake.pedidosDePermissaoRecebidos, [false]);
      });
    });

    test('dispose cancela a assinatura', () async {
      final fake = FakeLocationService();
      final container = ProviderContainer(
        overrides: [locationServiceProvider.overrideWithValue(fake)],
      );
      container.read(mapOriginControllerProvider.notifier).iniciar();
      await _pump();
      expect(fake.temOuvinte, isTrue);

      container.dispose();
      await _pump();

      expect(fake.temOuvinte, isFalse);
      await fake.fechar();
    });

    test(
      'nova ação cancela a leitura anterior (uma assinatura por vez)',
      () async {
        final (:container, :fake) = _setup();
        final controller = container.read(mapOriginControllerProvider.notifier);
        container.listen(mapOriginControllerProvider, (_, _) {});
        controller.iniciar();
        controller.permitir();
        await _pump();

        // Duas assinaturas pedidas, mas só uma viva (a anterior foi cancelada).
        expect(fake.pedidosDePermissaoRecebidos, [false, true]);
        expect(fake.temOuvinte, isTrue);

        fake.emitir(_pronto(_usuario));
        await _pump();
        // Uma só resposta basta para fechar tudo: nenhuma assinatura sobra.
        expect(fake.temOuvinte, isFalse);
      },
    );
  });

  group('MapOriginController: origem e centralizar', () {
    Future<
      ({
        ProviderContainer container,
        FakeLocationService fake,
        MapOriginController controller,
      })
    >
    posicionado() async {
      final (:container, :fake) = _setup();
      final controller = container.read(mapOriginControllerProvider.notifier);
      container.listen(mapOriginControllerProvider, (_, _) {});
      controller.iniciar();
      await _pump();
      fake.emitir(_pronto(_usuario, precisao: 10));
      await _pump();
      return (container: container, fake: fake, controller: controller);
    }

    test(
      'centralizar a até 1000 m mantém a origem e atualiza a leitura',
      () async {
        final (:container, :fake, :controller) = await posicionado();

        controller.centralizar();
        await _pump();
        fake.emitir(_pronto(_perto, precisao: 5));
        await _pump();

        final state =
            container.read(mapOriginControllerProvider) as MapNoUsuario;
        expect(state.origem, _usuario);
        expect(state.ultimaLeitura, _perto);
        expect(state.precisao, 5);
        expect(fake.pedidosDePermissaoRecebidos.last, isFalse);
      },
    );

    test('centralizar partindo de Aguardando assina sem diálogo e '
        'define a origem', () async {
      final (:container, :fake) = _setup();
      final controller = container.read(mapOriginControllerProvider.notifier);
      container.listen(mapOriginControllerProvider, (_, _) {});

      controller.centralizar();
      await _pump();
      expect(fake.pedidosDePermissaoRecebidos, [false]);
      expect(
        container.read(mapOriginControllerProvider),
        isA<MapAguardandoLocalizacao>(),
      );

      fake.emitir(_pronto(_usuario, precisao: 9));
      await _pump();

      final state = container.read(mapOriginControllerProvider) as MapNoUsuario;
      expect(state.origem, _usuario);
      expect(state.precisao, 9);
    });

    test('centralizar partindo da demonstração leva ao usuário, mesmo '
        'longe da região', () async {
      final (:container, :fake) = _setup();
      final controller = container.read(mapOriginControllerProvider.notifier);
      container.listen(mapOriginControllerProvider, (_, _) {});
      controller.iniciar();
      await _pump();
      fake.emitir(const LocationPermissaoNegada());
      await _pump();
      expect(
        container.read(mapOriginControllerProvider),
        isA<MapEmDemonstracao>(),
      );

      controller.centralizar();
      await _pump();
      expect(fake.pedidosDePermissaoRecebidos, [false, false]);
      fake.emitir(_pronto(_longe));
      await _pump();

      final state = container.read(mapOriginControllerProvider) as MapNoUsuario;
      expect(state.origem, _longe);
      expect(state.ultimaLeitura, _longe);
      expect(fake.temOuvinte, isFalse);
    });

    test('centralizar a mais de 1000 m muda a origem', () async {
      final (:container, :fake, :controller) = await posicionado();

      controller.centralizar();
      await _pump();
      fake.emitir(_pronto(_longe));
      await _pump();

      final state = container.read(mapOriginControllerProvider) as MapNoUsuario;
      expect(state.origem, _longe);
      expect(state.ultimaLeitura, _longe);
    });

    test(
      'iniciar de novo (reabrir) a mais de 1000 m não muda a origem',
      () async {
        final (:container, :fake, :controller) = await posicionado();

        controller.iniciar();
        await _pump();
        fake.emitir(_pronto(_longe));
        await _pump();

        final state =
            container.read(mapOriginControllerProvider) as MapNoUsuario;
        expect(state.origem, _usuario);
        expect(state.ultimaLeitura, _longe);
      },
    );
  });

  group('MapOriginController: toString sem coordenada (AC-13)', () {
    test('estados e controller omitem coordenadas', () async {
      final (:container, :fake) = _setup();
      const noUsuario = MapNoUsuario(
        origem: _usuario,
        ultimaLeitura: _perto,
        precisao: 7.5,
      );
      const demo = MapEmDemonstracao(
        motivo: MapMotivoDemonstracao.indisponivel,
      );
      final textos = [
        noUsuario.toString(),
        demo.toString(),
        const MapAguardandoLocalizacao().toString(),
        container.read(mapOriginControllerProvider.notifier).toString(),
      ];
      for (final texto in textos) {
        expect(texto, isNot(contains('-23')));
        expect(texto, isNot(contains('-46')));
        expect(texto, isNot(contains('7.5')));
      }
      expect(fake, isNotNull);
    });
  });

  group('NearbyDemandsController pela origem do mapa', () {
    test('aguardando: Loading e o repositório não é chamado', () async {
      final repository = _RecordingRepository();
      final (:container, :fake) = _setup(repository: repository);
      container.read(mapOriginControllerProvider.notifier).iniciar();
      container.listen(nearbyDemandsControllerProvider, (_, _) {});
      await _pump();

      final state = await container.read(
        nearbyDemandsControllerProvider.future,
      );

      expect(state, isA<NearbyDemandsLoading>());
      expect(repository.centros, isEmpty);
      expect(fake.temOuvinte, isTrue);
    });

    test('usuário: usa a origem do usuário e raio 2000 m', () async {
      final repository = _RecordingRepository();
      final (:container, :fake) = _setup(repository: repository);
      container.read(mapOriginControllerProvider.notifier).iniciar();
      container.listen(nearbyDemandsControllerProvider, (_, _) {});
      await _pump();

      fake.emitir(_pronto(_usuario));
      await _pump();

      expect(repository.centros, [_usuario]);
      expect(repository.raios, [kRaioDemandasMetros]);
    });

    test('demonstração: usa regiaoDemonstracao', () async {
      final repository = _RecordingRepository();
      final (:container, :fake) = _setup(repository: repository);
      container.read(mapOriginControllerProvider.notifier).iniciar();
      container.listen(nearbyDemandsControllerProvider, (_, _) {});
      await _pump();

      fake.emitir(const LocationPermissaoNegada());
      await _pump();

      expect(repository.centros, [regiaoDemonstracao.centro]);
      expect(repository.raios, [kRaioDemandasMetros]);
    });

    test('demonstração → usuário recarrega as demandas uma vez', () async {
      final repository = _RecordingRepository();
      final (:container, :fake) = _setup(repository: repository);
      container.read(mapOriginControllerProvider.notifier).iniciar();
      container.listen(nearbyDemandsControllerProvider, (_, _) {});
      await _pump();
      fake.emitir(const LocationServicoDesligado());
      await _pump();
      expect(repository.centros, [kFixturesCentro]);

      fake.emitir(_pronto(_usuario));
      await _pump();

      expect(repository.centros, [kFixturesCentro, _usuario]);
    });

    test(
      'centralizar a até 1000 m não recarrega; a mais de 1000 m recarrega',
      () async {
        final repository = _RecordingRepository();
        final (:container, :fake) = _setup(repository: repository);
        final controller = container.read(mapOriginControllerProvider.notifier);
        controller.iniciar();
        container.listen(nearbyDemandsControllerProvider, (_, _) {});
        await _pump();
        fake.emitir(_pronto(_usuario));
        await _pump();
        expect(repository.centros, [_usuario]);

        controller.centralizar();
        await _pump();
        fake.emitir(_pronto(_perto));
        await _pump();
        expect(repository.centros, [_usuario], reason: '500 m: sem recarregar');

        controller.centralizar();
        await _pump();
        fake.emitir(_pronto(_longe));
        await _pump();
        expect(repository.centros, [_usuario, _longe]);
      },
    );
  });
}

/// Serviço cujo stream e cuja abertura de configurações falham.
class _ErroService implements LocationService {
  @override
  Stream<LocationState> observar({bool pedirPermissao = true}) =>
      Stream<LocationState>.error(StateError('falha-do-plugin'));

  @override
  Future<void> abrirConfiguracoes() async => throw StateError('falha-ao-abrir');
}

/// Repositório que só registra centro e raio dos pedidos.
class _RecordingRepository implements ReparaRepository {
  final List<Coordenada> centros = [];
  final List<double> raios = [];

  @override
  Future<List<DemandaProxima>> demandasProximas({
    required Coordenada centro,
    double raioMetros = 2000,
  }) async {
    centros.add(centro);
    raios.add(raioMetros);
    return kFixturesDemandas;
  }

  @override
  Future<List<Categoria>> categorias() async => kFixturesCategorias;

  @override
  Future<DemandaDetalhe> demandaDetalhe(String id) =>
      throw UnimplementedError();

  @override
  Future<List<DemandaSemelhante>> demandasSemelhantes(
    NovaOcorrenciaDraft draft,
  ) => throw UnimplementedError('não usado neste teste');

  @override
  Future<ResultadoEnvio> registrarOcorrencia(
    NovaOcorrenciaDraft draft, {
    required String chaveIdempotencia,
    String? demandaExistenteId,
  }) => throw UnimplementedError('não usado neste teste');

  @override
  Future<AcompanhamentoDemanda> acompanhamento(String codigo) =>
      throw UnimplementedError('não usado neste teste');

  @override
  Future<PaginaOcorrencias> minhasOcorrencias({String? cursor}) =>
      throw UnimplementedError('não usado neste teste');
}
