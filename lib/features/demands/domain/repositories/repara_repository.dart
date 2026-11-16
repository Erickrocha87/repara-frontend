import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';

/// Contrato do repositório principal do Repara.
///
/// Implementação mock: [lib/features/demands/data/mock/mock_repara_repository.dart]
/// Implementação HTTP: a ser adicionada em fase futura quando o backend existir.
abstract interface class ReparaRepository {
  /// Retorna demandas próximas ao [centro] dentro do raio [raioMetros].
  ///
  /// Lança [ReparaFailure] em caso de falha.
  Future<List<DemandaProxima>> demandasProximas({
    required Coordenada centro,
    double raioMetros = 2000,
  });

  /// Retorna todas as categorias de ocorrência disponíveis.
  ///
  /// Lança [ReparaFailure] em caso de falha.
  Future<List<Categoria>> categorias();

  /// Registra uma nova ocorrência a partir do [draft].
  ///
  /// Lança [ReparaFailure] em caso de falha.
  Future<ResultadoEnvio> registrarOcorrencia(NovaOcorrenciaDraft draft);
}
