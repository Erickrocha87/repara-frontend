import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/application/nearby_demands_controller.dart';
import 'package:repara/features/demands/application/nearby_demands_state.dart';
import 'package:repara/features/demands/data/mock/demo_layout.dart';
import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/data/mock/mock_scenario.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_detalhe.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/demanda_semelhante.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';
import 'package:repara/features/demands/domain/entities/status_ocorrencia.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/demands/domain/repositories/repara_repository.dart';
import 'package:repara/features/map/application/map_origin_controller.dart';
import 'package:repara/features/map/application/map_origin_state.dart';
import 'package:repara/features/map/domain/map_region.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';
import 'package:repara/features/tracking/domain/acompanhamento_demanda.dart';
import 'package:repara/features/tracking/domain/ocorrencia_resumo.dart';

import '../../../helpers/map_overrides.dart';

final _agora = DateTime(2026, 11, 18, 10);

ProviderContainer _makeContainer(MockScenario scenario) {
  return ProviderContainer(
    overrides: [
      // Origem fixa na região de demonstração (sem localização real).
      origemDeTeste(),
      reparaRepositoryProvider.overrideWithValue(
        MockReparaRepository(
          scenario: scenario,
          defaultDelay: Duration.zero,
          agora: () => _agora,
        ),
      ),
    ],
  );
}

bool _naoEncerrada(DemandaProxima d) =>
    d.status == StatusDemanda.aberta || d.status == StatusDemanda.emAndamento;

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
    test('load → success: só as 10 demandas não encerradas das 12', () async {
      final container = _makeContainer(MockScenario.success);
      addTearDown(container.dispose);

      final state = await _waitForState(container);
      expect(state, isA<NearbyDemandsSuccess>());
      expect((state! as NearbyDemandsSuccess).demands, hasLength(10));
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
      expect((state as NearbyDemandsSuccess).demands, hasLength(10));
    });

    test(
      'limparSelecao — limpa só a seleção e mantém dados e filtro',
      () async {
        final container = _makeContainer(MockScenario.success);
        addTearDown(container.dispose);
        await _waitForState(container);
        final controller = container.read(
          nearbyDemandsControllerProvider.notifier,
        );
        controller.selecionarCategoria(1);
        controller.selectDemanda('d-001');
        final antes = container.read(nearbyDemandsControllerProvider).value!;

        controller.limparSelecao();

        final depois =
            container.read(nearbyDemandsControllerProvider).value!
                as NearbyDemandsSuccess;
        expect(depois.selectedId, isNull);
        expect(depois.categoriaFiltroId, 1);
        expect(depois.demands, (antes as NearbyDemandsSuccess).demands);
      },
    );

    test('limparSelecao — sem seleção não troca o estado', () async {
      final container = _makeContainer(MockScenario.success);
      addTearDown(container.dispose);
      await _waitForState(container);
      final antes = container.read(nearbyDemandsControllerProvider).value;

      container.read(nearbyDemandsControllerProvider.notifier).limparSelecao();

      expect(
        identical(container.read(nearbyDemandsControllerProvider).value, antes),
        isTrue,
      );
    });

    test('limparSelecao — sem efeito em estado Empty', () async {
      final container = _makeContainer(MockScenario.empty);
      addTearDown(container.dispose);
      await _waitForState(container);

      container.read(nearbyDemandsControllerProvider.notifier).limparSelecao();

      expect(
        container.read(nearbyDemandsControllerProvider).value,
        isA<NearbyDemandsEmpty>(),
      );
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
          agora: _agora,
        ).where(_naoEncerrada).toList();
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

    group('filtros de status e categoria', () {
      final buracos = kFixturesDemandas
          .where((d) => d.categoria.codigo == 'BURACO' && _naoEncerrada(d))
          .toList();

      Future<(ProviderContainer, _ControlledRepository)> carregar(
        List<DemandaProxima> resposta,
      ) async {
        final repository = _ControlledRepository();
        final container = _makeContainerWith(repository);
        addTearDown(container.dispose);
        container.listen(nearbyDemandsControllerProvider, (_, _) {});
        repository.completeNext(resposta);
        await container.read(nearbyDemandsControllerProvider.future);
        return (container, repository);
      }

      NearbyDemandsState? estado(ProviderContainer c) =>
          c.read(nearbyDemandsControllerProvider).value;

      test(
        'AC-4: encerradas (RESOLVIDA, REJEITADA) não são expostas',
        () async {
          final (container, _) = await carregar([
            ...kFixturesDemandas,
            kFixtureDemandaForaDoRaio,
          ]);

          final success = estado(container)! as NearbyDemandsSuccess;
          expect(success.demands, hasLength(10));
          expect(success.demands.every(_naoEncerrada), isTrue);
          expect(success.demands.map((d) => d.status).toSet(), {
            StatusDemanda.aberta,
            StatusDemanda.emAndamento,
          });
        },
      );

      test('só demandas encerradas vira Empty (nenhuma demanda)', () async {
        final encerradas = [...kFixturesDemandas]
            .where((d) => !_naoEncerrada(d))
            .toList();
        expect(encerradas, isNotEmpty);

        final (container, _) = await carregar(encerradas);

        expect(estado(container), isA<NearbyDemandsEmpty>());
      });

      test(
        'AC-8: filtra por categoria sem novo pedido ao repositório',
        () async {
          final (container, repository) = await carregar(kFixturesDemandas);
          final controller = container.read(
            nearbyDemandsControllerProvider.notifier,
          );

          controller.selecionarCategoria(1);

          final success = estado(container)! as NearbyDemandsSuccess;
          expect(success.categoriaFiltroId, 1);
          expect(success.visiveis, buracos);
          expect(success.visiveis.every((d) => d.categoria.id == 1), isTrue);
          expect(success.demands, hasLength(10));
          expect(success.semDemandaNaCategoria, isFalse);
          expect(repository.requests, hasLength(1));

          controller.selecionarCategoria(null);

          final todas = estado(container)! as NearbyDemandsSuccess;
          expect(todas.categoriaFiltroId, isNull);
          expect(todas.visiveis, hasLength(10));
          expect(repository.requests, hasLength(1));
        },
      );

      test('sem filtro, visiveis são todas as demandas', () async {
        final (container, _) = await carregar(kFixturesDemandas);

        final success = estado(container)! as NearbyDemandsSuccess;
        expect(success.categoriaFiltroId, isNull);
        expect(success.visiveis, success.demands);
        expect(success.semDemandaNaCategoria, isFalse);
      });

      test('categoria sem demanda: Success com aviso, não Empty', () async {
        final (container, _) = await carregar(buracos);

        container
            .read(nearbyDemandsControllerProvider.notifier)
            .selecionarCategoria(2);

        final success = estado(container)! as NearbyDemandsSuccess;
        expect(success.demands, hasLength(buracos.length));
        expect(success.visiveis, isEmpty);
        expect(success.semDemandaNaCategoria, isTrue);
      });

      test(
        'selecionar categoria troca a seleção só se sair do filtro',
        () async {
          final (container, _) = await carregar(kFixturesDemandas);
          final controller = container.read(
            nearbyDemandsControllerProvider.notifier,
          );

          controller.selectDemanda('d-001'); // buraco
          controller.selecionarCategoria(1);
          expect(
            (estado(container)! as NearbyDemandsSuccess).selectedId,
            'd-001',
          );

          controller.selecionarCategoria(2); // esgoto: d-001 sai do filtro
          expect(
            (estado(container)! as NearbyDemandsSuccess).selectedId,
            isNull,
          );
        },
      );

      test('selectDemanda preserva o filtro de categoria', () async {
        final (container, _) = await carregar(kFixturesDemandas);
        final controller = container.read(
          nearbyDemandsControllerProvider.notifier,
        );

        controller.selecionarCategoria(1);
        controller.selectDemanda('d-001');

        final success = estado(container)! as NearbyDemandsSuccess;
        expect(success.categoriaFiltroId, 1);
        expect(success.selectedId, 'd-001');
      });

      test('selectDemanda fora do filtro ativo volta o filtro para Todas '
          'e a demanda fica visível', () async {
        final (container, _) = await carregar(kFixturesDemandas);
        final controller = container.read(
          nearbyDemandsControllerProvider.notifier,
        );
        final foraDoFiltro = (estado(container)! as NearbyDemandsSuccess)
            .demands
            .firstWhere((d) => d.categoria.id != 1);

        controller.selecionarCategoria(1);
        controller.selectDemanda(foraDoFiltro.id);

        final success = estado(container)! as NearbyDemandsSuccess;
        expect(success.categoriaFiltroId, isNull);
        expect(success.selectedId, foraDoFiltro.id);
        expect(success.visiveis, contains(foraDoFiltro));
      });

      test(
        'o filtro resetado por selectDemanda também vale no reload',
        () async {
          final (container, repository) = await carregar(kFixturesDemandas);
          final controller = container.read(
            nearbyDemandsControllerProvider.notifier,
          );
          final foraDoFiltro = (estado(container)! as NearbyDemandsSuccess)
              .demands
              .firstWhere((d) => d.categoria.id != 1);
          controller
            ..selecionarCategoria(1)
            ..selectDemanda(foraDoFiltro.id);

          final recarga = controller.reload();
          repository.requests.last.completer.complete(kFixturesDemandas);
          await recarga;

          expect(
            (estado(container)! as NearbyDemandsSuccess).categoriaFiltroId,
            isNull,
          );
        },
      );

      test('selectDemanda com id desconhecido é ignorado', () async {
        final (container, _) = await carregar(kFixturesDemandas);
        final controller = container.read(
          nearbyDemandsControllerProvider.notifier,
        );
        controller.selecionarCategoria(1);
        final antes = estado(container);

        controller.selectDemanda('nao-existe');

        expect(identical(estado(container), antes), isTrue);
        final success = estado(container)! as NearbyDemandsSuccess;
        expect(success.selectedId, isNull);
        expect(success.categoriaFiltroId, 1);
      });

      test('o filtro sobrevive ao reload', () async {
        final (container, repository) = await carregar(kFixturesDemandas);
        final controller = container.read(
          nearbyDemandsControllerProvider.notifier,
        );
        controller.selecionarCategoria(3);

        final recarga = controller.reload();
        repository.requests.last.completer.complete(kFixturesDemandas);
        await recarga;

        final success = estado(container)! as NearbyDemandsSuccess;
        expect(success.categoriaFiltroId, 3);
        expect(success.visiveis.every((d) => d.categoria.id == 3), isTrue);
        expect(repository.requests, hasLength(2));
      });

      test(
        'selecionar durante o carregamento vale quando ele termina',
        () async {
          final repository = _ControlledRepository();
          final container = _makeContainerWith(repository);
          addTearDown(container.dispose);
          container.listen(nearbyDemandsControllerProvider, (_, _) {});
          final controller = container.read(
            nearbyDemandsControllerProvider.notifier,
          );

          controller.selecionarCategoria(
            4,
          ); // ainda carregando: sem efeito visível
          expect(estado(container), isNull);

          repository.completeNext(kFixturesDemandas);
          await container.read(nearbyDemandsControllerProvider.future);

          final success = estado(container)! as NearbyDemandsSuccess;
          expect(success.categoriaFiltroId, 4);
          expect(success.visiveis.every((d) => d.categoria.id == 4), isTrue);
        },
      );

      test('selecionarCategoria sem efeito em Empty e Error', () async {
        final vazio = _makeContainer(MockScenario.empty);
        addTearDown(vazio.dispose);
        await _waitForState(vazio);
        vazio
            .read(nearbyDemandsControllerProvider.notifier)
            .selecionarCategoria(1);
        expect(estado(vazio), isA<NearbyDemandsEmpty>());

        final erro = _makeContainer(MockScenario.error);
        addTearDown(erro.dispose);
        await _waitForState(erro);
        erro
            .read(nearbyDemandsControllerProvider.notifier)
            .selecionarCategoria(1);
        expect(estado(erro), isA<NearbyDemandsError>());
      });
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

    group('mostrarDemanda', () {
      final alvo = kFixturesDemandas.firstWhere(
        (d) => d.status == StatusDemanda.aberta,
      );
      final naoEncerradas = kFixturesDemandas.where(_naoEncerrada).toList();
      const semLocalizacao = MapSemLocalizacao(
        motivo: MapMotivoSemLocalizacao.permissaoNegada,
      );

      late _DetalheRepository repository;
      late List<FlutterErrorDetails> reported;
      FlutterExceptionHandler? previousOnError;

      setUp(() {
        repository = _DetalheRepository();
        previousOnError = FlutterError.onError;
        reported = [];
        FlutterError.onError = reported.add;
      });

      tearDown(() => FlutterError.onError = previousOnError);

      ProviderContainer montar(MapOriginState origem) {
        final container = ProviderContainer(
          overrides: [
            mapOriginControllerProvider.overrideWith(
              () => _OrigemQueEscolheLugar(origem),
            ),
            reparaRepositoryProvider.overrideWithValue(repository),
          ],
        );
        addTearDown(container.dispose);
        container.listen(nearbyDemandsControllerProvider, (_, _) {});
        return container;
      }

      NearbyDemandsState? estado(ProviderContainer c) =>
          c.read(nearbyDemandsControllerProvider).value;

      Future<void> pump() async {
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
      }

      test('demanda já carregada: seleciona sem buscar a demanda', () async {
        final container = montar(
          const MapNoLugar(
            centro: kFixturesCentro,
            motivo: MapMotivoSemLocalizacao.usuarioRecusou,
          ),
        );
        repository.completeNext(naoEncerradas);
        await container.read(nearbyDemandsControllerProvider.future);

        await container
            .read(nearbyDemandsControllerProvider.notifier)
            .mostrarDemanda(alvo.id);

        expect(
          (estado(container)! as NearbyDemandsSuccess).selectedId,
          alvo.id,
        );
        expect(repository.detalhesPedidos, isEmpty);
        expect(repository.requests, hasLength(1));
      });

      test('sem localização: busca a posição, abre o lugar e seleciona quando '
          'as demandas de lá chegam', () async {
        final container = montar(semLocalizacao);
        await pump();
        expect(repository.requests, isEmpty);

        await container
            .read(nearbyDemandsControllerProvider.notifier)
            .mostrarDemanda(alvo.id);
        await pump();

        final origem = container.read(mapOriginControllerProvider);
        expect(origem, isA<MapNoLugar>());
        expect((origem as MapNoLugar).centro, alvo.posicaoMapa);
        expect(repository.detalhesPedidos, [alvo.id]);
        expect(repository.requests.single.centro, alvo.posicaoMapa);

        repository.completeNext(naoEncerradas);
        await pump();

        expect(
          (estado(container)! as NearbyDemandsSuccess).selectedId,
          alvo.id,
        );
      });

      test('mesmo centro com o carregamento em andamento: seleciona quando '
          'ele termina', () async {
        final container = montar(
          MapNoLugar(
            centro: alvo.posicaoMapa,
            motivo: MapMotivoSemLocalizacao.permissaoNegada,
          ),
        );
        await pump();
        expect(repository.requests, hasLength(1));

        await container
            .read(nearbyDemandsControllerProvider.notifier)
            .mostrarDemanda(alvo.id);
        expect(repository.requests, hasLength(1));

        repository.completeNext(naoEncerradas);
        await pump();

        expect(
          (estado(container)! as NearbyDemandsSuccess).selectedId,
          alvo.id,
        );
      });

      test('falha ao buscar a demanda (ReparaFailure): fica sem localização, '
          'sem erro reportado', () async {
        repository.erroDetalhe = const ReparaFailure.desconhecida(
          message: 'falhou',
        );
        final container = montar(semLocalizacao);
        await pump();

        await container
            .read(nearbyDemandsControllerProvider.notifier)
            .mostrarDemanda(alvo.id);
        await pump();

        expect(container.read(mapOriginControllerProvider), semLocalizacao);
        expect(repository.requests, isEmpty);
        expect(estado(container), isA<NearbyDemandsLoading>());
        expect(reported, isEmpty);
      });

      test('erro inesperado ao buscar a demanda: fica sem localização e o '
          'erro é reportado', () async {
        final cause = StateError('inesperado');
        repository.erroDetalhe = cause;
        final container = montar(semLocalizacao);
        await pump();

        await container
            .read(nearbyDemandsControllerProvider.notifier)
            .mostrarDemanda(alvo.id);
        await pump();

        expect(container.read(mapOriginControllerProvider), semLocalizacao);
        expect(repository.requests, isEmpty);
        expect(reported.single.exception, same(cause));
      });
    });

    group('acompanharEnvio (matching assíncrono depois do envio)', () {
      const codigo = '0000003V';
      // Antes do envio o mapa tem 3 demandas; depois que o matching decide,
      // a demanda nova faz parte da resposta.
      final antes = List<DemandaProxima>.unmodifiable(
        kFixturesDemandas.where(_naoEncerrada).take(3),
      );
      final depois = List<DemandaProxima>.unmodifiable(
        kFixturesDemandas.where(_naoEncerrada).take(4),
      );

      late _ProcessamentoRepository repository;
      late int esperas;

      setUp(() {
        repository = _ProcessamentoRepository(antes);
        esperas = 0;
      });

      Future<ProviderContainer> montar({Esperar? esperar}) async {
        final container = ProviderContainer(
          overrides: [
            origemDeTeste(),
            reparaRepositoryProvider.overrideWithValue(repository),
            esperarProvider.overrideWithValue(
              esperar ??
                  (_) async {
                    esperas++;
                  },
            ),
          ],
        );
        addTearDown(container.dispose);
        await container.read(nearbyDemandsControllerProvider.future);
        repository.demandas = depois;
        return container;
      }

      Future<void> acompanhar(
        ProviderContainer container,
        StatusOcorrencia status,
      ) => container
          .read(nearbyDemandsControllerProvider.notifier)
          .acompanharEnvio(codigo: codigo, status: status);

      List<String> ids(ProviderContainer container) =>
          (container.read(nearbyDemandsControllerProvider).value!
                  as NearbyDemandsSuccess)
              .demands
              .map((d) => d.id)
              .toList();

      for (final decidido in [
        StatusOcorrencia.associada,
        StatusOcorrencia.novaDemanda,
        StatusOcorrencia.emRevisao,
      ]) {
        test('status ${decidido.name} no envio: não consulta nem recarrega '
            '(o recarregamento ao sair do Protocolo basta)', () async {
          final container = await montar();

          await acompanhar(container, decidido);

          expect(repository.consultas, isEmpty);
          expect(repository.cargas, 1);
          expect(esperas, 0);
        });
      }

      test('pendente: consulta até o matching decidir e atualiza o mapa sem '
          'passar por loading', () async {
        repository.respostas.addAll([
          StatusOcorrencia.processando,
          StatusOcorrencia.processando,
          StatusOcorrencia.novaDemanda,
        ]);
        final container = await montar();
        final estados = <AsyncValue<NearbyDemandsState>>[];
        container.listen(
          nearbyDemandsControllerProvider,
          (_, next) => estados.add(next),
        );

        await acompanhar(container, StatusOcorrencia.recebida);

        expect(repository.consultas, [codigo, codigo, codigo]);
        expect(esperas, 3);
        expect(repository.cargas, 2);
        expect(ids(container), depois.map((d) => d.id));
        expect(
          estados.where((s) => s.isLoading || s.value is NearbyDemandsLoading),
          isEmpty,
        );
      });

      test('status desconhecido no envio também é acompanhado', () async {
        repository.respostas.add(StatusOcorrencia.associada);
        final container = await montar();

        await acompanhar(container, StatusOcorrencia.desconhecido);

        expect(repository.consultas, hasLength(1));
        expect(repository.cargas, 2);
      });

      test('mantém a demanda selecionada e o filtro', () async {
        repository.respostas.add(StatusOcorrencia.novaDemanda);
        final container = await montar();
        container.read(nearbyDemandsControllerProvider.notifier)
          ..selecionarCategoria(antes.first.categoria.id)
          ..selectDemanda(antes.first.id);

        await acompanhar(container, StatusOcorrencia.recebida);

        final estado =
            container.read(nearbyDemandsControllerProvider).value!
                as NearbyDemandsSuccess;
        expect(estado.demands.map((d) => d.id), depois.map((d) => d.id));
        expect(estado.selectedId, antes.first.id);
        expect(estado.categoriaFiltroId, antes.first.categoria.id);
      });

      test(
        'a demanda selecionada sumiu na atualização: a seleção cai',
        () async {
          repository.respostas.add(StatusOcorrencia.novaDemanda);
          final container = await montar();
          container
              .read(nearbyDemandsControllerProvider.notifier)
              .selectDemanda(antes.first.id);
          repository.demandas = depois.skip(1).toList();

          await acompanhar(container, StatusOcorrencia.recebida);

          final estado =
              container.read(nearbyDemandsControllerProvider).value!
                  as NearbyDemandsSuccess;
          expect(estado.selectedId, isNull);
          expect(
            estado.demands.map((d) => d.id),
            depois.skip(1).map((d) => d.id),
          );
        },
      );

      test(
        'nunca decidido: para ao esgotar os intervalos, sem recarregar',
        () async {
          final total = NearbyDemandsController.intervalosAposEnvio.length;
          repository.respostas.addAll(
            List.filled(total + 3, StatusOcorrencia.processando),
          );
          final container = await montar();

          await acompanhar(container, StatusOcorrencia.recebida);

          expect(repository.consultas, hasLength(total));
          expect(esperas, total);
          expect(repository.cargas, 1);
          expect(ids(container), antes.map((d) => d.id));
        },
      );

      for (final (nome, falha) in [
        ('não encontrado', const ReparaFailure.naoEncontrado(message: 'x')),
        (
          'limite excedido',
          const ReparaFailure.limiteExcedido(
            message: 'x',
            retryAfter: Duration(seconds: 30),
          ),
        ),
        ('acesso negado', const ReparaFailure.acessoNegado(message: 'x')),
        (
          'requisição inválida',
          const ReparaFailure.requisicaoInvalida(message: 'x'),
        ),
      ]) {
        test('recusa definitiva da consulta ($nome): para na hora', () async {
          repository.respostas.addAll([falha, StatusOcorrencia.novaDemanda]);
          final container = await montar();

          await acompanhar(container, StatusOcorrencia.recebida);

          expect(repository.consultas, hasLength(1));
          expect(repository.cargas, 1);
        });
      }

      test(
        'falha passageira da consulta (sem conexão): tenta de novo',
        () async {
          repository.respostas.addAll([
            const ReparaFailure.semConexao(message: 'x'),
            StatusOcorrencia.novaDemanda,
          ]);
          final container = await montar();

          await acompanhar(container, StatusOcorrencia.recebida);

          expect(repository.consultas, hasLength(2));
          expect(repository.cargas, 2);
          expect(ids(container), depois.map((d) => d.id));
        },
      );

      test('erro inesperado da consulta: para e é reportado', () async {
        final previousOnError = FlutterError.onError;
        final reported = <FlutterErrorDetails>[];
        FlutterError.onError = reported.add;
        addTearDown(() => FlutterError.onError = previousOnError);
        final cause = StateError('inesperado');
        repository.respostas.addAll([cause, StatusOcorrencia.novaDemanda]);
        final container = await montar();

        await acompanhar(container, StatusOcorrencia.recebida);

        expect(repository.consultas, hasLength(1));
        expect(repository.cargas, 1);
        expect(reported.single.exception, same(cause));
        // O código de rastreio é credencial: não vai para o contexto.
        expect(reported.single.context.toString(), isNot(contains(codigo)));
      });

      test('um envio novo substitui o acompanhamento anterior (uma só '
          'sequência de consultas)', () async {
        final esperasPendentes = <Completer<void>>[];
        repository.respostas.add(StatusOcorrencia.novaDemanda);
        final container = await montar(
          esperar: (_) {
            final espera = Completer<void>();
            esperasPendentes.add(espera);
            return espera.future;
          },
        );
        final notifier = container.read(
          nearbyDemandsControllerProvider.notifier,
        );

        final primeiro = notifier.acompanharEnvio(
          codigo: 'AAAAAAAA',
          status: StatusOcorrencia.recebida,
        );
        final segundo = notifier.acompanharEnvio(
          codigo: 'BBBBBBBB',
          status: StatusOcorrencia.recebida,
        );
        esperasPendentes[0].complete();
        await primeiro;
        esperasPendentes[1].complete();
        await segundo;

        expect(repository.consultas, ['BBBBBBBB']);
        expect(repository.cargas, 2);
        expect(ids(container), depois.map((d) => d.id));
      });

      test('falha ao atualizar o mapa: mantém as demandas na tela', () async {
        repository.respostas.add(StatusOcorrencia.novaDemanda);
        final container = await montar();
        repository.erroCarga = const ReparaFailure.semConexao(message: 'x');

        await acompanhar(container, StatusOcorrencia.recebida);

        expect(repository.cargas, 2);
        expect(ids(container), antes.map((d) => d.id));
      });

      test('controller descartado durante a espera: não consulta', () async {
        final espera = Completer<void>();
        final container = ProviderContainer(
          overrides: [
            origemDeTeste(),
            reparaRepositoryProvider.overrideWithValue(repository),
            esperarProvider.overrideWithValue((_) => espera.future),
          ],
        );
        await container.read(nearbyDemandsControllerProvider.future);
        final acompanhando = acompanhar(container, StatusOcorrencia.recebida);

        container.dispose();
        espera.complete();
        await acompanhando;

        expect(repository.consultas, isEmpty);
      });
    });
  });

  group('esperarProvider', () {
    test('completa depois da duração', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      var pronto = false;
      unawaited(
        container
            .read(esperarProvider)(const Duration(milliseconds: 20))
            .then((_) => pronto = true),
      );

      await Future<void>.delayed(Duration.zero);
      expect(pronto, isFalse);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(pronto, isTrue);
    });

    test('o descarte do container cancela a espera', () async {
      final container = ProviderContainer();
      var pronto = false;
      unawaited(
        container
            .read(esperarProvider)(const Duration(milliseconds: 20))
            .then((_) => pronto = true),
      );

      container.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(pronto, isFalse);
    });
  });
}

/// Repositório do acompanhamento depois do envio: [respostas] são consumidas
/// em ordem pela consulta (um [StatusOcorrencia] ou um erro a lançar).
class _ProcessamentoRepository implements ReparaRepository {
  _ProcessamentoRepository(this.demandas);

  List<DemandaProxima> demandas;
  Object? erroCarga;
  int cargas = 0;

  final List<Object> respostas = [];
  final List<String> consultas = [];

  @override
  Future<List<DemandaProxima>> demandasProximas({
    required Coordenada centro,
    double raioMetros = 2000,
  }) async {
    cargas++;
    final erro = erroCarga;
    if (erro != null) throw erro;
    return demandas;
  }

  @override
  Future<AcompanhamentoDemanda> acompanhamento(String codigo) async {
    consultas.add(codigo);
    final resposta = respostas.removeAt(0);
    if (resposta is! StatusOcorrencia) throw resposta;
    return AcompanhamentoDemanda(
      codigo: codigo,
      statusOcorrencia: resposta,
      categoria: kFixturesCategorias.first,
      criadoEm: _agora,
      atualizadoEm: _agora,
      linhaDoTempo: const [],
      minha: true,
    );
  }

  @override
  Future<List<Categoria>> categorias() async => kFixturesCategorias;

  @override
  Future<DemandaDetalhe> demandaDetalhe(String id) =>
      throw UnimplementedError('não usado neste teste');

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
  Future<PaginaOcorrencias> minhasOcorrencias({String? cursor}) =>
      throw UnimplementedError('não usado neste teste');
}

/// Origem de teste em que `escolherLugar` age como no controller real (sem
/// localização ou num lugar → [MapNoLugar] no centro dado).
class _OrigemQueEscolheLugar extends OrigemDoMapaDeTeste {
  _OrigemQueEscolheLugar(super.inicial);

  @override
  void escolherLugar(Coordenada centro) {
    switch (state) {
      case MapSemLocalizacao(:final motivo) || MapNoLugar(:final motivo):
        state = MapNoLugar(centro: centro, motivo: motivo);
      case MapAguardandoLocalizacao() || MapNoUsuario():
        break;
    }
  }
}

/// [_ControlledRepository] cujo `demandaDetalhe` devolve a demanda das
/// fixtures (ou lança [erroDetalhe]) e registra os ids pedidos.
class _DetalheRepository extends _ControlledRepository {
  final List<String> detalhesPedidos = [];
  Object? erroDetalhe;

  @override
  Future<DemandaDetalhe> demandaDetalhe(String id) async {
    detalhesPedidos.add(id);
    final erro = erroDetalhe;
    if (erro != null) throw erro;
    final d = kFixturesDemandas.firstWhere((d) => d.id == id);
    return DemandaDetalhe(
      id: d.id,
      categoria: d.categoria,
      status: d.status,
      relatos: d.relatos,
      posicao: d.posicaoMapa,
      criadoEm: d.criadoEm,
      numeroProtocolo: d.numeroProtocolo,
      historico: d.historico,
    );
  }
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
