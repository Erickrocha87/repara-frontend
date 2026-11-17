import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/application/report_submission_state.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/tracking/application/tracking_providers.dart';

/// Conduz a busca de semelhantes e o envio da ocorrência.
///
/// Só trabalha com o rascunho completo. Não limpa o rascunho: quem limpa é a
/// tela de Protocolo ao voltar ao mapa (T15), e uma falha o preserva.
///
/// Cancelamento: cada operação (busca ou envio) leva um token de geração
/// (`_gen`). [reiniciar] e o início de uma nova operação o incrementam; depois
/// de cada `await`, uma operação cujo token mudou (ou cujo estado já não é o
/// que ela definiu) descarta o resultado e não toca no estado. Assim sair da
/// tela durante a busca não deixa a operação abandonada registrar a ocorrência
/// nem ressuscitar `Enviado`.
///
/// Limitação conhecida: o token só descarta o resultado NA UI. Se o envio já
/// estava em voo quando [reiniciar] foi chamado, o repositório pode ter
/// registrado a ocorrência (o mock registra); o resultado é ignorado e o código
/// de protocolo não é exibido. Com backend real, a defesa contra duplicata é a
/// chave de idempotência por rascunho (ver ADR-004).
class ReportSubmissionController extends Notifier<ReportSubmissionState> {
  /// Último pedido de envio, para "Tentar novamente".
  String? _ultimaDemandaExistenteId;

  /// Geração da operação vigente; ver a documentação da classe.
  int _gen = 0;

  @override
  ReportSubmissionState build() => const EnvioOcioso();

  bool get _ocupado =>
      state is CarregandoSemelhantes || state is Enviando || state is Enviado;

  /// Busca as semelhantes do rascunho atual. Ignorada se já há uma busca ou
  /// envio em andamento, ou se a ocorrência já foi enviada.
  Future<void> carregarSemelhantes() async {
    await _buscar();
  }

  /// Busca as semelhantes e, se não houver nenhuma, registra como nova
  /// (AC-16: a etapa de duplicidade é pulada). Esta é a única regra "0
  /// semelhantes registra como novo"; a UI não a repete.
  Future<void> carregarSemelhantesOuRegistrar() async {
    final token = await _buscar();
    // Cancelada (reiniciar/nova operação) ou ignorada: não registra.
    if (token == null || token != _gen) return;
    final atual = state;
    if (atual is SemelhantesProntos && atual.semelhantes.isEmpty) {
      await registrarComoNovo();
    }
  }

  /// Registra como nova demanda ("Nenhum destes — registrar novo").
  Future<void> registrarComoNovo() => enviar();

  /// Envia a ocorrência; com [demandaExistenteId] soma o relato a essa demanda.
  ///
  /// Guarda anti-reentrada: o estado vira [Enviando] antes de qualquer `await`,
  /// então toques repetidos (ou um envio já concluído) não chamam o repositório
  /// de novo. Também é ignorado durante a busca de semelhantes.
  Future<void> enviar({String? demandaExistenteId}) async {
    if (_ocupado) return;
    final token = ++_gen;
    // Antes da checagem do rascunho: "Tentar novamente" repete este pedido
    // mesmo se a primeira tentativa falhou por rascunho incompleto.
    _ultimaDemandaExistenteId = demandaExistenteId;
    final draft = _montarDraft();
    if (draft == null) {
      state = const FalhaEnvio(_rascunhoIncompleto, EtapaEnvio.enviando);
      return;
    }
    state = const Enviando();
    try {
      final resultado = await ref
          .read(reparaRepositoryProvider)
          .registrarOcorrencia(draft, demandaExistenteId: demandaExistenteId);
      if (token != _gen || state is! Enviando) return;
      // ANTES de `state = Enviado`: se guardar o código lançar, o erro cai no
      // `on Object` abaixo com o estado ainda `Enviando` e vira falha visível;
      // depois de `Enviado` a guarda `state is! Enviando` o engoliria em
      // silêncio. Fora do estado do envio de propósito: a SuccessPage o
      // reinicia ao sair e o código precisa continuar em "Meus protocolos"
      // (A-7, em memória).
      ref
          .read(meusProtocolosProvider.notifier)
          .adicionar(resultado.codigoRastreio);
      state = Enviado(resultado);
    } on ReparaFailure catch (falha) {
      if (token != _gen || state is! Enviando) return;
      state = FalhaEnvio(falha, EtapaEnvio.enviando);
    } on Object {
      if (token != _gen || state is! Enviando) return;
      state = const FalhaEnvio(_falhaDesconhecida, EtapaEnvio.enviando);
    }
  }

  /// "Tentar novamente": repete a etapa que falhou. Sem falha, não faz nada.
  ///
  /// Na busca, repete também a regra de "0 semelhantes registra como novo".
  Future<void> tentarNovamente() async {
    final atual = state;
    if (atual is! FalhaEnvio) return;
    switch (atual.etapa) {
      case EtapaEnvio.carregandoSemelhantes:
        await carregarSemelhantesOuRegistrar();
      case EtapaEnvio.enviando:
        await enviar(demandaExistenteId: _ultimaDemandaExistenteId);
    }
  }

  /// Geração da operação vigente. Uma tela que iniciou uma busca a lê logo
  /// depois de chamá-la (o `++_gen` é síncrono, antes do primeiro `await`) e a
  /// passa a [cancelarBusca] ao sair, para não cancelar a busca de OUTRA
  /// visita (o estado `CarregandoSemelhantes` é const e igual em todas).
  int get geracao => _gen;

  /// Cancela a busca de semelhantes SÓ se ela ainda é a da [geracao] dada e
  /// segue em andamento. Uma busca mais nova (outra visita) ou uma operação
  /// que já terminou não é afetada.
  void cancelarBusca(int geracao) {
    if (geracao != _gen || state is! CarregandoSemelhantes) return;
    reiniciar();
  }

  /// Volta a [EnvioOcioso] (ao concluir, descartar o fluxo ou sair da tela
  /// durante a busca) e cancela a operação em voo: o resultado dela é
  /// descartado.
  void reiniciar() {
    _gen++;
    _ultimaDemandaExistenteId = null;
    state = const EnvioOcioso();
  }

  /// Faz a busca e devolve o token dela, ou nulo se foi ignorada (já ocupado).
  Future<int?> _buscar() async {
    if (_ocupado) return null;
    final token = ++_gen;
    final draft = _montarDraft();
    if (draft == null) {
      state = const FalhaEnvio(
        _rascunhoIncompleto,
        EtapaEnvio.carregandoSemelhantes,
      );
      return token;
    }
    state = const CarregandoSemelhantes();
    try {
      final lista = await ref
          .read(reparaRepositoryProvider)
          .demandasSemelhantes(draft);
      if (token != _gen || state is! CarregandoSemelhantes) return token;
      state = SemelhantesProntos(lista);
    } on ReparaFailure catch (falha) {
      if (token != _gen || state is! CarregandoSemelhantes) return token;
      state = FalhaEnvio(falha, EtapaEnvio.carregandoSemelhantes);
    } on Object {
      if (token != _gen || state is! CarregandoSemelhantes) return token;
      state = const FalhaEnvio(
        _falhaDesconhecida,
        EtapaEnvio.carregandoSemelhantes,
      );
    }
    return token;
  }

  NovaOcorrenciaDraft? _montarDraft() {
    final rascunho = ref.read(reportDraftControllerProvider);
    if (!rascunho.completo) return null;
    return NovaOcorrenciaDraft(
      categoria: rascunho.categoria,
      descricao: rascunho.descricao,
      localizacao: rascunho.coordenada,
      precisaoGps: rascunho.precisaoMetros,
      foto: rascunho.foto,
      criadoEm: ref.read(reportClockProvider)(),
    );
  }

  static const ReparaFailure _rascunhoIncompleto = ReparaFailure.envioFalhou(
    message:
        'Complete a foto, a categoria, a descrição e o local antes de enviar.',
  );

  static const ReparaFailure _falhaDesconhecida = ReparaFailure.desconhecida(
    message: 'Algo deu errado. Tente novamente em alguns instantes.',
  );
}
