import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/data/mock/mock_scenario.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/demands/domain/repositories/repara_repository.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';

/// Implementação mock em memória de [ReparaRepository].
///
/// O comportamento é determinado pelo [scenario] passado no construtor.
///
/// Latência: o parâmetro [defaultDelay] (padrão 350 ms) simula a latência
/// de rede para os cenários success, empty e error. Em testes, passe
/// `defaultDelay: Duration.zero` para evitar timeouts. O cenário [slow]
/// sempre usa um delay fixo de 2 s, independentemente do [defaultDelay].
///
/// **Esta implementação nunca lança [Exception] genérica.**
/// Todas as falhas são [ReparaFailure].
final class MockReparaRepository implements ReparaRepository {
  MockReparaRepository({
    this.scenario = MockScenario.success,
    this.defaultDelay = const Duration(milliseconds: 350),
  });

  final MockScenario scenario;
  final Duration defaultDelay;

  int _nextId = 1;

  @override
  Future<List<DemandaProxima>> demandasProximas({
    required Coordenada centro,
    double raioMetros = 2000,
  }) async {
    switch (scenario) {
      case MockScenario.success:
        if (defaultDelay == Duration.zero) {
          return List.unmodifiable(kFixturesDemandas);
        }
        await Future<void>.delayed(defaultDelay);
        return List.unmodifiable(kFixturesDemandas);

      case MockScenario.empty:
        if (defaultDelay == Duration.zero) {
          return const <DemandaProxima>[];
        }
        await Future<void>.delayed(defaultDelay);
        return const <DemandaProxima>[];

      case MockScenario.error:
        if (defaultDelay == Duration.zero) {
          throw const ReparaFailure.dadosIndisponiveis(
            message:
                'Não foi possível carregar as demandas próximas. '
                'Verifique sua conexão e tente novamente.',
          );
        }
        await Future<void>.delayed(defaultDelay);
        throw const ReparaFailure.dadosIndisponiveis(
          message:
              'Não foi possível carregar as demandas próximas. '
              'Verifique sua conexão e tente novamente.',
        );

      case MockScenario.slow:
        await Future<void>.delayed(const Duration(seconds: 2));
        return List.unmodifiable(kFixturesDemandas);
    }
  }

  @override
  Future<List<Categoria>> categorias() async {
    switch (scenario) {
      case MockScenario.success || MockScenario.slow:
        await Future<void>.delayed(defaultDelay);
        return List.unmodifiable(kFixturesCategorias);

      case MockScenario.empty:
        await Future<void>.delayed(defaultDelay);
        return const <Categoria>[];

      case MockScenario.error:
        await Future<void>.delayed(defaultDelay);
        throw const ReparaFailure.dadosIndisponiveis(
          message:
              'Não foi possível carregar as categorias. '
              'Verifique sua conexão e tente novamente.',
        );
    }
  }

  @override
  Future<ResultadoEnvio> registrarOcorrencia(NovaOcorrenciaDraft draft) async {
    switch (scenario) {
      case MockScenario.success || MockScenario.empty:
        await Future<void>.delayed(defaultDelay);
        final id = _nextId++;
        return ResultadoEnvio(
          codigoRastreio: 'REP-DEMO-${id.toString().padLeft(6, '0')}',
          registradoEm: DateTime.now(),
        );

      case MockScenario.slow:
        await Future<void>.delayed(const Duration(seconds: 2));
        final id = _nextId++;
        return ResultadoEnvio(
          codigoRastreio: 'REP-DEMO-${id.toString().padLeft(6, '0')}',
          registradoEm: DateTime.now(),
        );

      case MockScenario.error:
        await Future<void>.delayed(defaultDelay);
        throw const ReparaFailure.envioFalhou(
          message:
              'Não foi possível enviar sua ocorrência. '
              'Tente novamente em alguns instantes.',
        );
    }
  }
}
