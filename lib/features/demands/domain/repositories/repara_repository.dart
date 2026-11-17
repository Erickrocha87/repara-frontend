import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/demanda_semelhante.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';
import 'package:repara/features/tracking/domain/acompanhamento_demanda.dart';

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

  /// Demandas ativas que podem ser o mesmo problema do [draft], ordenadas da
  /// mais próxima para a mais distante.
  ///
  /// Exige [draft] com categoria e localização. UNKNOWN do backend: regra de
  /// semelhança, relatos e prazos; o mock devolve valores de demonstração.
  ///
  /// Lança [ReparaFailure] em caso de falha.
  Future<List<DemandaSemelhante>> demandasSemelhantes(
    NovaOcorrenciaDraft draft,
  );

  /// Registra uma ocorrência a partir do [draft].
  ///
  /// Com [demandaExistenteId], o relato é somado a essa demanda; sem ele,
  /// abre uma nova. Lança [ReparaFailure] em caso de falha.
  Future<ResultadoEnvio> registrarOcorrencia(
    NovaOcorrenciaDraft draft, {
    String? demandaExistenteId,
  });

  /// Acompanhamento da ocorrência de [codigo] (código de protocolo).
  ///
  /// UNKNOWN do backend: etapas, fila e órgão; o mock devolve valores de
  /// demonstração. Código desconhecido ou falha: [ReparaFailure] (a resposta
  /// para código inexistente é uniforme, ADR-004).
  Future<AcompanhamentoDemanda> acompanhamento(String codigo);
}
