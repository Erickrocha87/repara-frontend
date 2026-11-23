import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/map/domain/map_projection.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/application/report_submission_state.dart';
import 'package:repara/features/report/domain/ajuste_pino.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/report/domain/origem_localizacao.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';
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
/// de protocolo não é exibido. A defesa contra duplicata é a chave de
/// idempotência: [reiniciar] NÃO a zera, então reenviar o mesmo rascunho
/// reutiliza a chave e o servidor devolve o resultado já guardado. Só um
/// sucesso, uma mudança no rascunho ou uma nova identidade de sessão a trocam.
class ReportSubmissionController extends Notifier<ReportSubmissionState> {
  /// Último pedido de envio, para "Tentar novamente".
  String? _ultimaDemandaExistenteId;

  /// Geração da operação vigente; ver a documentação da classe.
  int _gen = 0;

  @override
  ReportSubmissionState build() {
    // Rascunho descartado: o estado da chave não serve a mais nada.
    ref.listen(reportDraftControllerProvider, (_, next) {
      if (!next.temFoto &&
          next.categoria == null &&
          next.descricao.isEmpty &&
          next.coordenada == null) {
        _limparChave();
      }
    });
    return const EnvioOcioso();
  }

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
    if (_pinLongeDoGps()) {
      state = const FalhaEnvio(_pinLongeDemais, EtapaEnvio.enviando);
      return;
    }
    state = const Enviando();
    try {
      // Um envio anterior cancelado por `reiniciar` ainda pode estar em voo com
      // a mesma chave: espera ele terminar, para nunca haver dois uploads
      // simultâneos com a mesma chave.
      final anterior = _voo;
      if (anterior != null) {
        await anterior.future;
        if (token != _gen || state is! Enviando) return;
      }
      // A sessão é garantida ANTES de ler a identidade: uma primeira sessão
      // criada no meio do envio subiria a identidade e giraria a chave na
      // primeira nova tentativa.
      final garantirSessao = ref.read(garantirSessaoEnvioProvider);
      if (garantirSessao != null) {
        await garantirSessao();
        if (token != _gen || state is! Enviando) return;
      }
      final chave = _chaveParaEnviar(draft);
      final emVoo = Completer<void>();
      _voo = emVoo;
      final ResultadoEnvio resultado;
      try {
        resultado = await ref
            .read(reparaRepositoryProvider)
            .registrarOcorrencia(
              draft,
              chaveIdempotencia: chave,
              demandaExistenteId: demandaExistenteId,
            );
      } finally {
        if (identical(_voo, emVoo)) _voo = null;
        emVoo.complete();
      }
      if (token != _gen || state is! Enviando) return;
      // Sucesso: a próxima submissão (mesmo com o mesmo conteúdo) é outra
      // ocorrência e precisa de chave nova.
      _limparChave();
      // "Meus registros" recarrega a primeira página para mostrar o novo.
      ref.invalidate(meusRegistrosProvider);
      state = Enviado(resultado);
    } on ReparaFailure catch (falha) {
      if (token != _gen || state is! Enviando) return;
      // Recusa definitiva: a ocorrência não foi registrada, a chave não serve
      // mais. Nas falhas de resultado incerto ela é mantida para a nova
      // tentativa.
      if (falha.recusaDefinitiva) _limparChave();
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

  /// Chave de idempotência da submissão em curso: gerada uma vez e reutilizada
  /// em "Tentar novamente" enquanto o rascunho e a identidade da sessão são os
  /// mesmos; qualquer mudança (ou um sucesso, que a zera) gera outra. Vive só
  /// em memória e nunca é logada.
  String? _chave;
  // Só um hash da impressão (nunca texto ou coordenadas em claro).
  int? _impressaoDaChave;
  int? _identidadeDaChave;

  /// Envio em voo no repositório; completa quando ele termina, mesmo que o
  /// resultado já tenha sido descartado por `reiniciar`.
  Completer<void>? _voo;

  void _limparChave() {
    _chave = null;
    _impressaoDaChave = null;
    _identidadeDaChave = null;
  }

  String _chaveParaEnviar(NovaOcorrenciaDraft draft) {
    final impressao = _impressao(draft);
    final identidade = ref.read(identidadeEnvioProvider)();
    final atual = _chave;
    if (atual != null &&
        _impressaoDaChave == impressao &&
        _identidadeDaChave == identidade) {
      return atual;
    }
    final nova = ref.read(chaveIdempotenciaGeradorProvider)();
    _chave = nova;
    _impressaoDaChave = impressao;
    _identidadeDaChave = identidade;
    return nova;
  }

  /// Hash dos campos da impressão digital do servidor (`categoriaId`, latitude,
  /// longitude, número de fotos, descrição) mais um resumo do conteúdo de cada
  /// foto (o servidor não cobre os bytes, mas trocar a foto é outro envio):
  /// quando muda, é outro envio. Só em memória, fora de qualquer `toString`.
  static int _impressao(NovaOcorrenciaDraft draft) => Object.hash(
    draft.categoria?.id,
    draft.localizacao?.latitude,
    draft.localizacao?.longitude,
    draft.fotos.length,
    draft.descricao,
    Object.hashAll(
      draft.fotos.map((f) => Object.hash(f.length, Object.hashAll(f))),
    ),
  );

  /// Pino ajustado a mais de [limiteAjustePinoMetros] da leitura do GPS. A tela
  /// e o `ReportDraftController` já limitam; esta é a última guarda antes de o
  /// servidor recusar (`LOCALIZACAO_DESLOCADA`).
  bool _pinLongeDoGps() {
    final rascunho = ref.read(reportDraftControllerProvider);
    final gps = rascunho.coordenadaGps;
    final pino = rascunho.coordenada;
    if (rascunho.origemLocalizacao != OrigemLocalizacao.ajustada ||
        gps == null ||
        pino == null) {
      return false;
    }
    return distanceMeters(gps, pino) >
        limiteAjustePinoMetros + _folgaPinoMetros;
  }

  static const double _folgaPinoMetros = 0.05;

  static const ReparaFailure _pinLongeDemais =
      ReparaFailure.localizacaoDeslocada(
        message:
            'O local marcado está longe demais da sua posição. '
            'Ajuste o pino para mais perto.',
      );

  NovaOcorrenciaDraft? _montarDraft() {
    final rascunho = ref.read(reportDraftControllerProvider);
    if (!rascunho.completo) return null;
    final ajustada = rascunho.origemLocalizacao == OrigemLocalizacao.ajustada;
    return NovaOcorrenciaDraft(
      categoria: rascunho.categoria,
      descricao: rascunho.descricao,
      localizacao: rascunho.coordenada,
      precisaoGps: rascunho.precisaoMetros,
      origemLocalizacao: rascunho.origemLocalizacao,
      // O par do GPS só vai com o pino ajustado (a origem GPS não o exige).
      localizacaoGps: ajustada ? rascunho.referenciaGps : null,
      fotos: rascunho.fotos,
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
