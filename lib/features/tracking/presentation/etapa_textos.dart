import 'package:repara/features/demands/domain/entities/status_demanda.dart';
import 'package:repara/features/demands/domain/entities/status_ocorrencia.dart';
import 'package:repara/features/tracking/domain/etapas_acompanhamento.dart';

/// Rótulo pt-BR de [etapa]. Texto do app (nunca do servidor). Não existe
/// "Encaminhada": o backend não tem esse status.
String rotuloEtapa(TipoEtapa etapa) => switch (etapa) {
  TipoEtapa.recebido => 'Recebido',
  TipoEtapa.emAnalise => 'Em análise',
  TipoEtapa.demandaAberta => 'Demanda aberta',
  TipoEtapa.somadoADemanda => 'Somado a uma demanda',
  TipoEtapa.emAndamento => 'Em andamento',
  TipoEtapa.resolvida => 'Resolvida',
  TipoEtapa.rejeitada => 'Rejeitada',
};

/// Frase que explica a situação do registro, escolhida pelos status. Texto do
/// app; `RESOLVIDA` e `REJEITADA` da demanda prevalecem sobre a ocorrência.
String fraseDaSituacao(
  StatusOcorrencia statusOcorrencia,
  StatusDemanda? statusDemanda,
) {
  switch (statusDemanda) {
    case StatusDemanda.resolvida:
      return 'A demanda deste registro foi resolvida.';
    case StatusDemanda.rejeitada:
      return 'A demanda deste registro foi rejeitada.';
    case StatusDemanda.emAndamento:
      return 'A demanda deste registro está em andamento.';
    case StatusDemanda.aberta || null:
      return switch (statusOcorrencia) {
        StatusOcorrencia.recebida || StatusOcorrencia.processando =>
          'Recebemos seu registro. Vamos verificar se já existe uma demanda '
              'igual.',
        StatusOcorrencia.associada => 'Somado a uma demanda existente.',
        StatusOcorrencia.novaDemanda => 'Nova demanda aberta.',
        StatusOcorrencia.emRevisao => 'Em análise pela equipe.',
        StatusOcorrencia.desconhecido =>
          'Estamos atualizando a situação deste registro.',
      };
  }
}
