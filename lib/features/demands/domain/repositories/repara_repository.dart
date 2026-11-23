import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_detalhe.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/demanda_semelhante.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';
import 'package:repara/features/tracking/domain/acompanhamento_demanda.dart';
import 'package:repara/features/tracking/domain/ocorrencia_resumo.dart';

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

  /// Detalhe da demanda [id]: histórico de status, protocolo da prefeitura,
  /// relatos e posição arredondada (ficha do mapa).
  ///
  /// Demanda inexistente ou indisponível: `ReparaFailure.naoEncontrado`.
  /// Outras falhas: [ReparaFailure].
  Future<DemandaDetalhe> demandaDetalhe(String id);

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
  /// [chaveIdempotencia] identifica esta submissão do usuário: a mesma chave é
  /// reutilizada em toda nova tentativa do mesmo rascunho (o servidor responde
  /// com o resultado já guardado em vez de duplicar). Nunca é logada.
  ///
  /// [demandaExistenteId] só existe no mock (somar a uma demanda); o backend
  /// real não recebe esse dado. Sem ele abre uma nova. Lança [ReparaFailure]
  /// em caso de falha.
  Future<ResultadoEnvio> registrarOcorrencia(
    NovaOcorrenciaDraft draft, {
    required String chaveIdempotencia,
    String? demandaExistenteId,
  });

  /// Acompanhamento da ocorrência de [codigo] (código de rastreio canônico).
  ///
  /// Código desconhecido ou falha: [ReparaFailure] (a resposta para código
  /// inexistente é uniforme, ADR-004).
  Future<AcompanhamentoDemanda> acompanhamento(String codigo);

  /// Uma página das ocorrências do chamador (`GET /me/ocorrencias`), da mais
  /// recente para a mais antiga. [cursor] é o `proximoCursor` da página
  /// anterior, opaco e sem alteração; sem ele devolve a primeira página.
  ///
  /// Um [cursor] inválido é `ReparaFailure.requisicaoInvalida`. Lança
  /// [ReparaFailure] em caso de falha.
  Future<PaginaOcorrencias> minhasOcorrencias({String? cursor});
}
