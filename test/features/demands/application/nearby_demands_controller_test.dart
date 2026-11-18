import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/application/nearby_demands_state.dart';
import 'package:repara/features/demands/data/mock/demo_layout.dart';
import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/data/mock/mock_scenario.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/demanda_semelhante.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/demands/domain/repositories/repara_repository.dart';
import 'package:repara/features/map/application/map_origin_controller.dart';
import 'package:repara/features/map/application/map_origin_state.dart';
import 'package:repara/features/map/domain/map_region.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';
import 'package:repara/features/tracking/domain/acompanhamento_demanda.dart';

import '../../../helpers/map_overrides.dart';

ProviderContainer _makeContainer(MockScenario scenario) {
  return ProviderContainer(
    overrides: [
      // Origem fixa na região de demonstração (sem localização real).
      origemDeTeste(),
      reparaRepositoryProvider.overrideWithValue(
        MockReparaRepository(scenario: scenario, defaultDelay: Duration.zero),
      ),
    ],
  );
}

/// Aguarda o controller completar seu estado final após build() + microtask.
Future<NearbyDemandsState?> _waitForState(ProviderContainer container) async {
  // Inicia a leitura do provider (dispara build).
  container.read(nearbyDemandsControllerProvider);
  // Aguarda microtask de _fetchDemands completar.
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
  return container.read(nearbyDemandsControllerProvider).value;
}

void main() {
  group('NearbyDemandsController', () {
    test('load → success: NearbyDemandsSuccess com 12 demandas', () async {
      final container = _makeContainer(MockScenario.success);
      addTearDown(container.dispose);

      final state = await _waitForState(container);
      expect(state, isA<NearbyDemandsSuccess>());
      expect((state! as NearbyDemandsSuccess).demands, hasLength(12));
      expect((state as NearbyDemandsSuccess).selectedId, isNull);
    });

    test('load → empty: NearbyDemandsEmpty', () async {
      final container = _makeContainer(MockScenario.empty);
      addTearDown(container.dispose);

      final state = await _waitForState(container);
      expect(state, isA<NearbyDemandsEmpty>());
    });

    test('load → error: NearbyDemandsError com ReparaFailure', () async {
      final container = _makeContainer(MockScenario.error);
      addTearDown(container.dispose);

      final state = await _waitForState(container);
      expect(state, isA<NearbyDemandsError>());
      expect((state! as NearbyDemandsError).failure, isA<ReparaFailure>());
    });

    test(
      'ReparaFailure preservada — mensagem não vazia, sem stack trace',
      () async {
        final container = _makeContainer(MockScenario.error);
        addTearDown(container.dispose);

        final state = await _waitForState(container);
        final failure = (state! as NearbyDemandsError).failure;
        expect(failure.message, isNotEmpty);
        expect(failure.message, isNot(contains('#0')));
      },
    );

    test('selectDemanda — atualiza selectedId sem recarregar dados', () async {
      final container = _makeContainer(MockScenario.success);
      addTearDown(container.dispose);

      await _waitForState(container);

      container
          .read(nearbyDemandsControllerProvider.notifier)
          .selectDemanda('d-001');

      final state = container.read(nearbyDemandsControllerProvider).value;
      expect(state, isA<NearbyDemandsSuccess>());
      expect((state! as NearbyDemandsSuccess).selectedId, 'd-001');
      expect((state as NearbyDemandsSuccess).demands, hasLength(12));
    });

    test('selectDemanda — sem efeito em estado Empty', () async {
      final container = _makeContainer(MockScenario.empty);
      addTearDown(container.dispose);

      await _waitForState(container);

      container
          .read(nearbyDemandsControllerProvider.notifier)
          .selectDemanda('d-001');

      final state = container.read(nearbyDemandsControllerProvider).value;
      expect(state, isA<NearbyDemandsEmpty>());
    });

    test('reload — recarrega e retorna para Success', () async {
      final container = _makeContainer(MockScenario.success);
      addTearDown(container.dispose);

      await _waitForState(container);

      await container.read(nearbyDemandsControllerProvider.notifier).reload();

      final state = container.read(nearbyDemandsControllerProvider).value;
      expect(state, isA<NearbyDemandsSuccess>());
    });

    test('selectedId é limpo após reload', () async {
      final container = _makeContainer(MockScenario.success);
      addTearDown(container.dispose);

      await _waitForState(container);

      // Seleciona uma demanda
      container
          .read(nearbyDemandsControllerProvider.notifier)
          .selectDemanda('d-001');

      // Recarrega
      await container.read(nearbyDemandsControllerProvider.notifier).reload();

      final state = container.read(nearbyDemandsControllerProvider).value;
      // Após reload, novo NearbyDemandsSuccess sem selectedId
      expect(state, isA<NearbyDemandsSuccess>());
      expect((state! as NearbyDemandsSuccess).selectedId, isNull);
    });

    test(
      'trocar a origem recarrega com o novo centro, sem reload manual',
      () async {
        final repository = _ControlledRepository();
        final container = _makeContainerWith(repository);
        addTearDown(container.dispose);

        container.listen(nearbyDemandsControllerProvider, (_, _) {});
        repository.completeNext(kFixturesDemandas.take(2).toList());
        await container.read(nearbyDemandsControllerProvider.future);
        expect(repository.requests.map((r) => r.centro), [
          regiaoDemonstracao.centro,
        ]);

        const usuario = Coordenada(latitude: -23.55, longitude: -46.63);
        (container.read(
          mapOriginControllerProvider.notifier,
        ) as OrigemDoMapaDeTeste).definir(
          const MapNoUsuario(
            origem: usuario,
            ultimaLeitura: usuario,
            precisao: 10,
          ),
        );
        // O rebuild do controller é agendado; deixa o provider reagir.
        container.read(nearbyDemandsControllerProvider);
        await Future<void>.delayed(Duration.zero);

        expect(repository.requests.map((r) => r.centro), [
          regiaoDemonstracao.centro,
          usuario,
        ]);
        expect(repository.requests.last.raioMetros, kRaioDemandasMetros);

        repository.requests.last.completer.complete(
          kFixturesDemandas.take(3).toList(),
        );
        final state = await container.read(
          nearbyDemandsControllerProvider.future,
        );
        expect((state as NearbyDemandsSuccess).demands, hasLength(3));
      },
    );

    test('mudar só a leitura (mesma origem) não recarrega', () async {
      final repository = _ControlledRepository();
      final container = _makeContainerWith(repository);
      addTearDown(container.dispose);
      container.listen(nearbyDemandsControllerProvider, (_, _) {});
      const usuario = Coordenada(latitude: -23.55, longitude: -46.63);
      final origem = container.read(
        mapOriginControllerProvider.notifier,
      ) as OrigemDoMapaDeTeste;
      origem.definir(
        const MapNoUsuario(
          origem: usuario,
          ultimaLeitura: usuario,
          precisao: 10,
        ),
      );
      container.read(nearbyDemandsControllerProvider);
      await Future<void>.delayed(Duration.zero);
      // Demonstração (carga inicial) + usuário (origem nova).
      expect(repository.requests, hasLength(2));

      origem.definir(
        const MapNoUsuario(
          origem: usuario,
          ultimaLeitura: Coordenada(latitude: -23.5501, longitude: -46.6301),
          precisao: 5,
        ),
      );
      container.read(nearbyDemandsControllerProvider);
      await Future<void>.delayed(Duration.zero);

      expect(repository.requests, hasLength(2));
    });

    test(
      'aguardando a localização: loading sem chamar o repositório',
      () async {
        final repository = _ControlledRepository();
        final container = ProviderContainer(
          overrides: [
            origemDeTeste(const MapAguardandoLocalizacao()),
            reparaRepositoryProvider.overrideWithValue(repository),
          ],
        );
        addTearDown(container.dispose);

        final state = await container.read(
          nearbyDemandsControllerProvider.future,
        );

        expect(state, isA<NearbyDemandsLoading>());
        expect(repository.requests, isEmpty);
      },
    );

    test(
      'demonstração: as demandas vêm do layout ao redor da região',
      () async {
        final container = _makeContainer(MockScenario.success);
        addTearDown(container.dispose);

        final state = await _waitForState(container);

        final esperadas = demandasDemonstracaoAoRedor(
          regiaoDemonstracao.centro,
          kRaioDemandasMetros,
        );
        expect((state! as NearbyDemandsSuccess).demands, esperadas);
      },
    );

    test('duas recargas seguidas exibem só a última (a mais nova responde '
        'primeiro)', () async {
      final repository = _ControlledRepository();
      final container = _makeContainerWith(repository);
      addTearDown(container.dispose);
      container.listen(nearbyDemandsControllerProvider, (_, _) {});

      repository.completeNext(kFixturesDemandas.take(1).toList());
      await container.read(nearbyDemandsControllerProvider.future);

      final controller = container.read(
        nearbyDemandsControllerProvider.notifier,
      );
      final first = controller.reload();
      final second = controller.reload();
      expect(repository.requests, hasLength(3));

      // A segunda (mais nova) responde com 5; depois a primeira, com 2.
      repository.requests[2].completer.complete(
        kFixturesDemandas.take(5).toList(),
      );
      await second;
      repository.requests[1].completer.complete(
        kFixturesDemandas.take(2).toList(),
      );
      await first;

      final state = container.read(nearbyDemandsControllerProvider).value;
      expect((state! as NearbyDemandsSuccess).demands, hasLength(5));
    });

    test('duas recargas seguidas exibem só a última (a mais antiga responde '
        'primeiro)', () async {
      final repository = _ControlledRepository();
      final container = _makeContainerWith(repository);
      addTearDown(container.dispose);
      container.listen(nearbyDemandsControllerProvider, (_, _) {});

      repository.completeNext(kFixturesDemandas.take(1).toList());
      await container.read(nearbyDemandsControllerProvider.future);

      final controller = container.read(
        nearbyDemandsControllerProvider.notifier,
      );
      final first = controller.reload();
      final second = controller.reload();

      // A primeira (mais antiga) responde com 2, mas ainda não é a última.
      repository.requests[1].completer.complete(
        kFixturesDemandas.take(2).toList(),
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(nearbyDemandsControllerProvider).value,
        isA<NearbyDemandsLoading>(),
        reason: 'a resposta antiga não pode ser exibida',
      );

      repository.requests[2].completer.complete(
        kFixturesDemandas.take(5).toList(),
      );
      await Future.wait([first, second]);

      final state = container.read(nearbyDemandsControllerProvider).value;
      expect((state! as NearbyDemandsSuccess).demands, hasLength(5));
    });

    group('exceção que não é ReparaFailure', () {
      late FlutterExceptionHandler? previousOnError;
      late List<FlutterErrorDetails> reported;

      setUp(() {
        previousOnError = FlutterError.onError;
        reported = [];
        FlutterError.onError = reported.add;
      });

      tearDown(() => FlutterError.onError = previousOnError);

      test('vira ReparaFailure.desconhecida e a causa é reportada', () async {
        final cause = StateError('segredo-interno-do-repositorio');
        final container = _makeContainerWith(_ThrowingRepository(cause));
        addTearDown(container.dispose);

        final state = await container.read(
          nearbyDemandsControllerProvider.future,
        );

        expect(state, isA<NearbyDemandsError>());
        final failure = (state as NearbyDemandsError).failure;
        expect(failure.toString(), startsWith('ReparaFailure.desconhecida'));
        expect(failure.message, 'Ocorreu um erro inesperado. Tente novamente.');
        // A causa nunca chega à mensagem exibível.
        expect(failure.message, isNot(contains('segredo')));
        expect(failure.message, isNot(contains('StateError')));

        expect(reported, hasLength(1));
        expect(reported.single.exception, same(cause));
        expect(reported.single.stack, isNotNull);
      });

      test('também no reload', () async {
        final cause = StateError('falha-no-reload');
        final repository = _ThrowingRepository(cause, failFirst: false);
        final container = _makeContainerWith(repository);
        addTearDown(container.dispose);

        await container.read(nearbyDemandsControllerProvider.future);
        expect(reported, isEmpty);

        repository.shouldThrow = true;
        await container.read(nearbyDemandsControllerProvider.notifier).reload();

        final state = container.read(nearbyDemandsControllerProvider).value;
        expect(state, isA<NearbyDemandsError>());
        expect(
          (state! as NearbyDemandsError).failure.toString(),
          startsWith('ReparaFailure.desconhecida'),
        );
        expect(reported.single.exception, same(cause));
      });

      test('ReparaFailure conhecida não é reportada', () async {
        final container = _makeContainer(MockScenario.error);
        addTearDown(container.dispose);

        await container.read(nearbyDemandsControllerProvider.future);

        expect(reported, isEmpty);
      });
    });
  });
}

ProviderContainer _makeContainerWith(ReparaRepository repository) {
  return ProviderContainer(
    overrides: [
      origemDeTeste(),
      reparaRepositoryProvider.overrideWithValue(repository),
    ],
  );
}

/// Pedido pendente de [ReparaRepository.demandasProximas], resolvido pelo
/// teste.
class _Request {
  _Request(this.centro, this.raioMetros);

  final Coordenada centro;
  final double raioMetros;
  final Completer<List<DemandaProxima>> completer = Completer();
}

/// Repositório cujas respostas são controladas por `Completer`s, para testar
/// a ordem de chegada sem atrasos reais.
class _ControlledRepository implements ReparaRepository {
  final List<_Request> requests = [];

  /// Resolve o primeiro pedido ainda pendente com [demands].
  void completeNext(List<DemandaProxima> demands) {
    requests
        .firstWhere((r) => !r.completer.isCompleted)
        .completer
        .complete(demands);
  }

  @override
  Future<List<DemandaProxima>> demandasProximas({
    required Coordenada centro,
    double raioMetros = 2000,
  }) {
    final request = _Request(centro, raioMetros);
    requests.add(request);
    return request.completer.future;
  }

  @override
  Future<List<Categoria>> categorias() async => kFixturesCategorias;

  @override
  Future<List<DemandaSemelhante>> demandasSemelhantes(
    NovaOcorrenciaDraft draft,
  ) => throw UnimplementedError('não usado neste teste');

  @override
  Future<ResultadoEnvio> registrarOcorrencia(
    NovaOcorrenciaDraft draft, {
    String? demandaExistenteId,
  }) => throw UnimplementedError('não usado neste teste');

  @override
  Future<AcompanhamentoDemanda> acompanhamento(String codigo) =>
      throw UnimplementedError('não usado neste teste');
}

/// Repositório que lança uma exceção que não é [ReparaFailure].
class _ThrowingRepository implements ReparaRepository {
  _ThrowingRepository(this.cause, {bool failFirst = true})
    : shouldThrow = failFirst;

  final Object cause;
  bool shouldThrow;

  @override
  Future<List<DemandaProxima>> demandasProximas({
    required Coordenada centro,
    double raioMetros = 2000,
  }) async {
    if (shouldThrow) throw cause;
    return kFixturesDemandas;
  }

  @override
  Future<List<Categoria>> categorias() async => kFixturesCategorias;

  @override
  Future<List<DemandaSemelhante>> demandasSemelhantes(
    NovaOcorrenciaDraft draft,
  ) => throw UnimplementedError('não usado neste teste');

  @override
  Future<ResultadoEnvio> registrarOcorrencia(
    NovaOcorrenciaDraft draft, {
    String? demandaExistenteId,
  }) => throw UnimplementedError('não usado neste teste');

  @override
  Future<AcompanhamentoDemanda> acompanhamento(String codigo) =>
      throw UnimplementedError('não usado neste teste');
}
