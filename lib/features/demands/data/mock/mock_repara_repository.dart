import 'package:repara/features/demands/data/mock/demo_layout.dart';
import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/data/mock/mock_scenario.dart';
import 'package:repara/features/demands/data/mock/registro_mock.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/demanda_semelhante.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/demands/domain/repositories/repara_repository.dart';
import 'package:repara/features/map/domain/map_projection.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';
import 'package:repara/features/tracking/domain/acompanhamento_demanda.dart';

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
  /// [slowDelay], [agora] e [primeiroNumero] existem para testes
  /// determinísticos: atraso do cenário `slow` nos métodos de semelhantes e
  /// envio, relógio e número do primeiro código `REP-DEMO-NNNNNN`.
  MockReparaRepository({
    this.scenario = MockScenario.success,
    this.defaultDelay = const Duration(milliseconds: 350),
    this.slowDelay = const Duration(seconds: 2),
    DateTime Function()? agora,
    int primeiroNumero = 1,
  }) : _now = agora ?? DateTime.now,
       _proximoNumero = primeiroNumero;

  final MockScenario scenario;
  final Duration defaultDelay;
  final Duration slowDelay;
  final DateTime Function() _now;

  int _proximoNumero;
  final Map<String, RegistroMock> _registros = {};
  final Map<String, _Conhecida> _conhecidas = {};
  final Map<String, int> _relatosExtras = {};

  @override
  Future<List<DemandaProxima>> demandasProximas({
    required Coordenada centro,
    double raioMetros = 2000,
  }) async {
    switch (scenario) {
      case MockScenario.success:
        if (defaultDelay == Duration.zero) {
          return demandasDemonstracaoAoRedor(centro, raioMetros, agora: _now());
        }
        await Future<void>.delayed(defaultDelay);
        return demandasDemonstracaoAoRedor(centro, raioMetros, agora: _now());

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
        return demandasDemonstracaoAoRedor(centro, raioMetros, agora: _now());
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

  /// Semelhantes de demonstração (UNKNOWN do backend, ver A-2 da spec).
  ///
  /// Regra: mesma categoria, demanda ativa (aberta ou em andamento), dentro de
  /// `categoria.raioMatchingMetros` do local do rascunho, da mais próxima para
  /// a mais distante. No cenário `success`/`slow` o mock gera 2 demandas
  /// relativas ao local do rascunho (≈12 m e ≈38 m), para funcionar com o GPS
  /// real; a regra do raio vale para elas também (um poste, de 30 m, só recebe
  /// a primeira). As fixtures de Porto Alegre entram no mesmo filtro.
  @override
  Future<List<DemandaSemelhante>> demandasSemelhantes(
    NovaOcorrenciaDraft draft,
  ) async {
    final categoria = draft.categoria;
    final local = draft.localizacao;
    if (categoria == null || local == null) {
      throw const ReparaFailure.dadosIndisponiveis(
        message:
            'Informe a categoria e o local da ocorrência para buscar '
            'demandas parecidas.',
      );
    }
    switch (scenario) {
      case MockScenario.error:
        await _aguardar(defaultDelay);
        throw const ReparaFailure.dadosIndisponiveis(
          message:
              'Não foi possível buscar demandas parecidas. '
              'Verifique sua conexão e tente novamente.',
        );
      case MockScenario.empty:
        await _aguardar(defaultDelay);
        return const <DemandaSemelhante>[];
      case MockScenario.slow:
        await _aguardar(slowDelay);
      case MockScenario.success:
        await _aguardar(defaultDelay);
    }

    final candidatas = <_Candidata>[
      ..._geradasRelativasA(categoria, local),
      for (final d in [...kFixturesDemandas, kFixtureDemandaForaDoRaio])
        _Candidata(d, _kIdadeFixtureDias),
    ];
    final encontradas =
        <({_Candidata candidata, double distancia})>[
            for (final c in candidatas)
              if (c.demanda.categoria.id == categoria.id &&
                  _ativa(c.demanda.status))
                (
                  candidata: c,
                  distancia: distanceMeters(local, c.demanda.posicaoMapa),
                ),
          ].where((e) => e.distancia <= categoria.raioMatchingMetros).toList()
          ..sort((a, b) => a.distancia.compareTo(b.distancia));

    for (final e in encontradas) {
      // Só o necessário para somar o relato: nada de posição (dado pessoal).
      _conhecidas[e.candidata.demanda.id] = _Conhecida(
        relatos: e.candidata.demanda.relatos,
        criadaHaDias: e.candidata.criadaHaDias,
      );
    }
    return List.unmodifiable([
      for (var i = 0; i < encontradas.length; i++)
        DemandaSemelhante(
          id: encontradas[i].candidata.demanda.id,
          distanciaMetros: encontradas[i].distancia,
          relatos:
              encontradas[i].candidata.demanda.relatos +
              (_relatosExtras[encontradas[i].candidata.demanda.id] ?? 0),
          criadaHaDias: encontradas[i].candidata.criadaHaDias,
          semelhanca: encontradas[i].distancia <= _kLimiteSemelhancaAltaMetros
              ? Semelhanca.alta
              : Semelhanca.media,
          maisProximo: i == 0,
        ),
    ]);
  }

  /// Registra a ocorrência (simulado) e a guarda em memória em [registros].
  ///
  /// Código `REP-DEMO-NNNNNN`, claramente fictício e único por ocorrência.
  /// Com [demandaExistenteId], soma 1 relato à demanda (que precisa ter sido
  /// devolvida antes por [demandasSemelhantes]); sem ele, abre uma nova com 1
  /// relato.
  @override
  Future<ResultadoEnvio> registrarOcorrencia(
    NovaOcorrenciaDraft draft, {
    String? demandaExistenteId,
  }) async {
    final categoria = draft.categoria;
    final local = draft.localizacao;
    if (categoria == null || local == null) {
      throw const ReparaFailure.envioFalhou(
        message: 'Complete categoria e local da ocorrência antes de enviar.',
      );
    }
    switch (scenario) {
      case MockScenario.error:
        await _aguardar(defaultDelay);
        throw const ReparaFailure.envioFalhou(
          message:
              'Não foi possível enviar sua ocorrência. '
              'Tente novamente em alguns instantes.',
        );
      case MockScenario.slow:
        await _aguardar(slowDelay);
      case MockScenario.success || MockScenario.empty:
        await _aguardar(defaultDelay);
    }

    final agora = _now();
    final numero = _proximoNumero++;
    final codigo = 'REP-DEMO-${numero.toString().padLeft(6, '0')}';

    final String demandaId;
    final int relatosTotais;
    final DateTime criadaEm;
    final somar = demandaExistenteId != null;
    if (somar) {
      final conhecida = _conhecidas[demandaExistenteId];
      if (conhecida == null) {
        throw const ReparaFailure.envioFalhou(
          message:
              'Não encontramos a demanda selecionada. '
              'Volte e tente novamente.',
        );
      }
      demandaId = demandaExistenteId;
      final extras = (_relatosExtras[demandaId] ?? 0) + 1;
      _relatosExtras[demandaId] = extras;
      relatosTotais = conhecida.relatos + extras;
      // Simulada: demanda criada `criadaHaDias` antes do relato (ver
      // `RegistroMock.criadaEm`).
      criadaEm = agora.subtract(Duration(days: conhecida.criadaHaDias));
    } else {
      demandaId = 'demo-dem-${numero.toString().padLeft(6, '0')}';
      relatosTotais = 1;
      criadaEm = agora;
    }

    _registros[codigo] = RegistroMock(
      codigoRastreio: codigo,
      demandaId: demandaId,
      categoria: categoria,
      coordenadaAproximada: Coordenada(
        latitude: _arredondar(local.latitude),
        longitude: _arredondar(local.longitude),
      ),
      criadaEm: criadaEm,
      registradoEm: agora,
      relatos: relatosTotais,
      somadoAExistente: somar,
    );
    return ResultadoEnvio(
      codigoRastreio: codigo,
      registradoEm: agora,
      demandaId: demandaId,
      relatosTotais: relatosTotais,
      somadoAExistente: somar,
    );
  }

  /// Acompanhamento de demonstração, derivado do [RegistroMock] de [codigo].
  ///
  /// Regra determinística pelos dias em aberto da demanda (relógio do mock):
  /// 0 = aberta, 1 a 6 = confirmada, 7 a 29 = encaminhada
  /// ([StatusDemanda.emAndamento]), 30 ou mais = resolvida. A fila é
  /// `(número do código % 9) + 1`. Se o relato foi somado a uma demanda
  /// existente, mostra essa demanda (A-3). Código desconhecido tem a mesma
  /// falha e o mesmo atraso de um conhecido (ADR-004).
  @override
  Future<AcompanhamentoDemanda> acompanhamento(String codigo) async {
    switch (scenario) {
      case MockScenario.error:
        await _aguardar(defaultDelay);
        throw const ReparaFailure.dadosIndisponiveis(
          message:
              'Não foi possível carregar o acompanhamento. '
              'Verifique sua conexão e tente novamente.',
        );
      case MockScenario.slow:
        await _aguardar(slowDelay);
      case MockScenario.success || MockScenario.empty:
        await _aguardar(defaultDelay);
    }

    final registro = _registros[codigo];
    if (registro == null) {
      throw kProtocoloNaoEncontrado;
    }

    final dias = AcompanhamentoDemanda.calcularDiasEmAberto(
      criadaEm: registro.criadaEm,
      agora: _now(),
    );
    final etapa = _etapaParaDias(dias);
    return AcompanhamentoDemanda(
      codigo: registro.codigoRastreio,
      demandaId: registro.demandaId,
      categoria: registro.categoria,
      status: switch (etapa) {
        EtapaAcompanhamento.aberta ||
        EtapaAcompanhamento.confirmada => StatusDemanda.aberta,
        EtapaAcompanhamento.encaminhada => StatusDemanda.emAndamento,
        EtapaAcompanhamento.resolvida => StatusDemanda.resolvida,
      },
      relatos: registro.relatos,
      criadaEm: registro.criadaEm,
      diasEmAberto: dias,
      posicaoNaFila: _posicaoNaFila(registro.codigoRastreio),
      etapaAtual: etapa,
      timeline: _montarTimeline(registro.criadaEm, etapa),
    );
  }

  /// Ocorrências registradas nesta sessão, por código (para a T16).
  Map<String, RegistroMock> get registros => Map.unmodifiable(_registros);

  /// Registro de [codigo], ou nulo se desconhecido.
  RegistroMock? registroPorCodigo(String codigo) => _registros[codigo];

  Future<void> _aguardar(Duration duracao) async {
    if (duracao == Duration.zero) return;
    await Future<void>.delayed(duracao);
  }

  /// As 2 demandas de demonstração relativas ao local do rascunho.
  List<_Candidata> _geradasRelativasA(Categoria categoria, Coordenada local) {
    if (scenario != MockScenario.success && scenario != MockScenario.slow) {
      return const <_Candidata>[];
    }
    final agora = _now();
    DemandaProxima gerar(
      String id,
      double leste,
      double norte,
      int relatos,
      int criadaHaDias,
    ) {
      final criadoEm = agora.subtract(Duration(days: criadaHaDias));
      return DemandaProxima(
        id: id,
        categoria: categoria,
        tituloExibicao: categoria.nome,
        enderecoFormatado: 'Local próximo (demonstração)',
        relatos: relatos,
        distanciaMetros: 0,
        status: StatusDemanda.aberta,
        posicaoMapa: coordinateAtOffset(
          origin: local,
          eastMeters: leste,
          northMeters: norte,
        ),
        criadoEm: criadoEm,
        historico: historicoDemonstracao(StatusDemanda.aberta, criadoEm),
      );
    }

    return [
      _Candidata(gerar('demo-sim-001', 0, 12, 3, 2), 2),
      _Candidata(gerar('demo-sim-002', 38, 0, 2, 6), 6),
    ];
  }

  static bool _ativa(StatusDemanda status) =>
      status == StatusDemanda.aberta || status == StatusDemanda.emAndamento;

  static double _arredondar(double v) => (v * 1000).roundToDouble() / 1000;

  static EtapaAcompanhamento _etapaParaDias(int dias) {
    if (dias >= _kDiasResolvida) return EtapaAcompanhamento.resolvida;
    if (dias >= _kDiasEncaminhada) return EtapaAcompanhamento.encaminhada;
    if (dias >= _kDiasConfirmada) return EtapaAcompanhamento.confirmada;
    return EtapaAcompanhamento.aberta;
  }

  /// Fila de demonstração: 1 a 9, derivada dos dígitos finais do código.
  static int _posicaoNaFila(String codigo) {
    final digitos = RegExp(r'\d+$').stringMatch(codigo);
    final numero = digitos == null ? 0 : int.tryParse(digitos) ?? 0;
    return (numero % 9) + 1;
  }

  /// Datas e órgãos inventados: cada etapa alcançada fica N dias depois de
  /// [criadaEm]. Etapas futuras ficam sem data nem órgão.
  static List<PassoAcompanhamento> _montarTimeline(
    DateTime criadaEm,
    EtapaAcompanhamento atual,
  ) {
    const diasPorEtapa = {
      EtapaAcompanhamento.aberta: 0,
      EtapaAcompanhamento.confirmada: _kDiasConfirmada,
      EtapaAcompanhamento.encaminhada: _kDiasEncaminhada,
      EtapaAcompanhamento.resolvida: _kDiasResolvida,
    };
    const orgaos = {
      EtapaAcompanhamento.confirmada: 'Central de triagem (demonstração)',
      EtapaAcompanhamento.encaminhada:
          'Secretaria de Zeladoria Urbana (demonstração)',
      EtapaAcompanhamento.resolvida:
          'Secretaria de Zeladoria Urbana (demonstração)',
    };
    return [
      for (final etapa in EtapaAcompanhamento.values)
        if (etapa.index <= atual.index)
          PassoAcompanhamento(
            etapa: etapa,
            alcancada: true,
            data: criadaEm.add(Duration(days: diasPorEtapa[etapa] ?? 0)),
            orgao: orgaos[etapa],
          )
        else
          PassoAcompanhamento(etapa: etapa, alcancada: false),
    ];
  }
}

/// Limiares (dias em aberto) de demonstração para cada etapa.
const int _kDiasConfirmada = 1;
const int _kDiasEncaminhada = 7;
const int _kDiasResolvida = 30;

/// Idade de demonstração das demandas das fixtures ("há N dias").
const int _kIdadeFixtureDias = 14;

/// Até esta distância (demonstração) a semelhança é "alta".
const double _kLimiteSemelhancaAltaMetros = 25;

final class _Candidata {
  const _Candidata(this.demanda, this.criadaHaDias);

  final DemandaProxima demanda;
  final int criadaHaDias;
}

/// O que o mock lembra de uma demanda já oferecida como semelhante. Sem
/// coordenada de propósito: a posição do local do rascunho (dado pessoal) não
/// fica retida depois da busca.
final class _Conhecida {
  const _Conhecida({required this.relatos, required this.criadaHaDias});

  final int relatos;
  final int criadaHaDias;
}
