import 'package:repara/features/demands/domain/entities/demanda_semelhante.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';

/// Etapa em que uma [FalhaEnvio] aconteceu (define o que "Tentar novamente"
/// repete).
enum EtapaEnvio { carregandoSemelhantes, enviando }

/// Estado do envio da ocorrência (semelhantes e registro).
///
/// Não carrega foto nem coordenadas; o rascunho segue em
/// `reportDraftControllerProvider`.
sealed class ReportSubmissionState {
  const ReportSubmissionState();
}

/// Nada em andamento.
final class EnvioOcioso extends ReportSubmissionState {
  const EnvioOcioso();

  @override
  String toString() => 'EnvioOcioso()';
}

/// Buscando demandas semelhantes.
final class CarregandoSemelhantes extends ReportSubmissionState {
  const CarregandoSemelhantes();

  @override
  String toString() => 'CarregandoSemelhantes()';
}

/// Semelhantes carregadas ([semelhantes] pode ser vazia: a etapa é pulada).
final class SemelhantesProntos extends ReportSubmissionState {
  const SemelhantesProntos(this.semelhantes);

  final List<DemandaSemelhante> semelhantes;

  @override
  String toString() => 'SemelhantesProntos(total: ${semelhantes.length})';
}

/// Registro em andamento: toda ação da UI deve ficar desabilitada.
final class Enviando extends ReportSubmissionState {
  const Enviando();

  @override
  String toString() => 'Enviando()';
}

/// Ocorrência registrada.
final class Enviado extends ReportSubmissionState {
  const Enviado(this.resultado);

  final ResultadoEnvio resultado;

  @override
  String toString() => 'Enviado($resultado)';
}

/// Falha em [etapa]; o rascunho está preservado e dá para tentar de novo.
final class FalhaEnvio extends ReportSubmissionState {
  const FalhaEnvio(this.falha, this.etapa);

  final ReparaFailure falha;
  final EtapaEnvio etapa;

  @override
  String toString() => 'FalhaEnvio(etapa: ${etapa.name}, falha: $falha)';
}
