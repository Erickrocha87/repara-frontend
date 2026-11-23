import 'package:repara/core/formatting/codigo_protocolo.dart';
import 'package:repara/features/demands/data/mock/demo_layout.dart';
import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/data/mock/mock_scenario.dart';
import 'package:repara/features/demands/data/mock/registro_mock.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_detalhe.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/demanda_semelhante.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';
import 'package:repara/features/demands/domain/entities/status_ocorrencia.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/demands/domain/repositories/repara_repository.dart';
import 'package:repara/features/map/domain/map_projection.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';
import 'package:repara/features/tracking/domain/acompanhamento_demanda.dart';
import 'package:repara/features/tracking/domain/linha_do_tempo.dart';
import 'package:repara/features/tracking/domain/ocorrencia_resumo.dart';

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
  /// envio, relógio e número do primeiro código (base32 Crockford de 8
  /// caracteres, ex.: 1 vira `00000001`).
  MockReparaRepository({
    this.scenario = MockScenario.success,
    this.defaultDelay = const Duration(milliseconds: 350),
    this.slowDelay = const Duration(seconds: 2),
    DateTime Function()? agora,
    int primeiroNumero = 1,
    this.tamanhoPagina = 20,
  }) : _now = agora ?? DateTime.now,
       _proximoNumero = primeiroNumero;

  /// Itens por página de [minhasOcorrencias] (o real usa `limite` 20).
  final int tamanhoPagina;

  final MockScenario scenario;
  final Duration defaultDelay;
  final Duration slowDelay;
  final DateTime Function() _now;

  int _proximoNumero;
  final Map<String, RegistroMock> _registros = {};
  final Map<String, _Conhecida> _conhecidas = {};
  final Map<String, int> _relatosExtras = {};
  final Map<String, ResultadoEnvio> _resultadosPorChave = {};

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

  /// Detalhe de demonstração das demandas do mapa (ids das fixtures).
  ///
  /// Datas reancoradas no relógio do mock. A posição é a da região de
  /// demonstração, arredondada na grade de ~55 m (o mock não guarda a posição
  /// do usuário). Id desconhecido (inclusive as demandas geradas só para o
  /// fluxo de semelhantes) e cenário `empty`: `naoEncontrado`.
  @override
  Future<DemandaDetalhe> demandaDetalhe(String id) async {
    switch (scenario) {
      case MockScenario.error:
        await _aguardar(defaultDelay);
        throw const ReparaFailure.dadosIndisponiveis(
          message:
              'Não foi possível carregar os detalhes da demanda. '
              'Verifique sua conexão e tente novamente.',
        );
      case MockScenario.slow:
        await _aguardar(slowDelay);
      case MockScenario.success || MockScenario.empty:
        await _aguardar(defaultDelay);
    }
    const naoEncontrado = ReparaFailure.naoEncontrado(
      message: 'Esta demanda não está mais disponível.',
    );
    if (scenario == MockScenario.empty) throw naoEncontrado;
    final demandas = demandasDemonstracaoAoRedor(
      regiaoDemonstracao.centro,
      double.infinity,
      agora: _now(),
    );
    for (final d in demandas) {
      if (d.id != id) continue;
      return DemandaDetalhe(
        id: d.id,
        categoria: d.categoria,
        status: d.status,
        relatos: d.relatos + (_relatosExtras[d.id] ?? 0),
        posicao: Coordenada(
          latitude: _arredondarNaGrade(d.posicaoMapa.latitude),
          longitude: _arredondarNaGrade(d.posicaoMapa.longitude),
        ),
        criadoEm: d.criadoEm,
        numeroProtocolo: d.numeroProtocolo,
        historico: d.historico,
      );
    }
    throw naoEncontrado;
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
            ]
            .where((e) => e.distancia <= (categoria.raioMatchingMetros ?? 0))
            .toList()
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
  /// Código canônico de 8 caracteres Crockford (base32 do contador, preenchido
  /// com zeros: determinístico e único por ocorrência; o real é aleatório).
  /// Com [demandaExistenteId], soma 1 relato à demanda (que precisa ter sido
  /// devolvida antes por [demandasSemelhantes]); sem ele, abre uma nova com 1
  /// relato.
  @override
  Future<ResultadoEnvio> registrarOcorrencia(
    NovaOcorrenciaDraft draft, {
    required String chaveIdempotencia,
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

    // Replay idempotente (como o servidor): a mesma chave devolve o resultado
    // já guardado, sem registrar de novo.
    final anterior = _resultadosPorChave[chaveIdempotencia];
    if (anterior != null) return anterior;

    final agora = _now();
    final numero = _proximoNumero++;
    final codigo = _codigoCrockford(numero);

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
    final resultado = ResultadoEnvio(
      codigoRastreio: codigo,
      statusOcorrencia: somar
          ? StatusOcorrencia.associada
          : StatusOcorrencia.novaDemanda,
      registradoEm: agora,
      demandaId: demandaId,
      relatosTotais: relatosTotais,
      somadoAExistente: somar,
    );
    _resultadosPorChave[chaveIdempotencia] = resultado;
    return resultado;
  }

  /// Acompanhamento de demonstração, derivado do [RegistroMock] de [codigo].
  ///
  /// Regra determinística pelos dias em aberto da demanda (relógio do mock):
  /// menos de 7 = `ABERTA`, 7 a 29 = `EM_ANDAMENTO`, 30 ou mais = `RESOLVIDA`.
  /// O status da ocorrência é `ASSOCIADA` se o relato foi somado a uma demanda
  /// existente (A-3) e `NOVA_DEMANDA` se não. Sem fila nem órgão (o backend
  /// real não os tem). Código desconhecido tem a mesma falha e o mesmo atraso
  /// de um conhecido (ADR-004).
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

    final agora = _now();
    final dias = _diasEmAberto(registro.criadaEm, agora);
    return AcompanhamentoDemanda(
      codigo: registro.codigoRastreio,
      demandaId: registro.demandaId,
      categoria: registro.categoria,
      statusOcorrencia: _statusOcorrencia(registro),
      statusDemanda: _statusDemandaParaDias(dias),
      criadoEm: registro.registradoEm,
      atualizadoEm: agora,
      linhaDoTempo: _eventos(registro, dias),
      minha: true,
    );
  }

  /// Ocorrências registradas nesta sessão, da mais recente para a mais antiga,
  /// em páginas de [tamanhoPagina] com cursor opaco (mesmo contrato do
  /// `GET /me/ocorrencias`). Cursor inválido: `requisicaoInvalida`.
  @override
  Future<PaginaOcorrencias> minhasOcorrencias({String? cursor}) async {
    switch (scenario) {
      case MockScenario.error:
        await _aguardar(defaultDelay);
        throw const ReparaFailure.dadosIndisponiveis(
          message:
              'Não foi possível carregar seus registros. '
              'Verifique sua conexão e tente novamente.',
        );
      case MockScenario.slow:
        await _aguardar(slowDelay);
      case MockScenario.success || MockScenario.empty:
        await _aguardar(defaultDelay);
    }

    final inicio = _inicioDoCursor(cursor);
    final todos = _registros.values.toList().reversed.toList();
    final fim = inicio + tamanhoPagina > todos.length
        ? todos.length
        : inicio + tamanhoPagina;
    final agora = _now();
    return PaginaOcorrencias(
      itens: [
        for (final r in todos.sublist(
          inicio > todos.length ? todos.length : inicio,
          fim,
        ))
          OcorrenciaResumo(
            codigo: r.codigoRastreio,
            statusOcorrencia: _statusOcorrencia(r),
            statusDemanda: _statusDemandaParaDias(
              _diasEmAberto(r.criadaEm, agora),
            ),
            categoria: r.categoria,
            criadoEm: r.registradoEm,
            atualizadoEm: agora,
          ),
      ],
      proximoCursor: fim < todos.length ? '$_prefixoCursor$fim' : null,
    );
  }

  static const String _prefixoCursor = 'mock-';

  static int _inicioDoCursor(String? cursor) {
    if (cursor == null) return 0;
    final numero = cursor.startsWith(_prefixoCursor)
        ? int.tryParse(cursor.substring(_prefixoCursor.length))
        : null;
    if (numero == null || numero < 0) {
      throw const ReparaFailure.requisicaoInvalida(
        message: 'Algum dado não foi aceito. Revise e tente novamente.',
      );
    }
    return numero;
  }

  static StatusOcorrencia _statusOcorrencia(RegistroMock r) =>
      r.somadoAExistente
      ? StatusOcorrencia.associada
      : StatusOcorrencia.novaDemanda;

  static int _diasEmAberto(DateTime criadaEm, DateTime agora) {
    final dias = agora.difference(criadaEm).inDays;
    return dias < 0 ? 0 : dias;
  }

  static StatusDemanda _statusDemandaParaDias(int dias) {
    if (dias >= _kDiasResolvida) return StatusDemanda.resolvida;
    if (dias >= _kDiasEmAndamento) return StatusDemanda.emAndamento;
    return StatusDemanda.aberta;
  }

  /// Eventos de demonstração: o relato, a abertura da demanda e as mudanças de
  /// status já alcançadas.
  static List<EventoLinhaDoTempo> _eventos(RegistroMock r, int dias) {
    return [
      EventoLinhaDoTempo(
        tipo: TipoEventoLinhaDoTempo.recebida,
        em: r.registradoEm,
      ),
      EventoLinhaDoTempo(tipo: TipoEventoLinhaDoTempo.aberta, em: r.criadaEm),
      if (dias >= _kDiasEmAndamento)
        EventoLinhaDoTempo(
          tipo: TipoEventoLinhaDoTempo.emAndamento,
          em: r.criadaEm.add(const Duration(days: _kDiasEmAndamento)),
        ),
      if (dias >= _kDiasResolvida)
        EventoLinhaDoTempo(
          tipo: TipoEventoLinhaDoTempo.resolvida,
          em: r.criadaEm.add(const Duration(days: _kDiasResolvida)),
        ),
    ];
  }

  /// Ocorrências registradas nesta sessão, por código.
  Map<String, RegistroMock> get registros => Map.unmodifiable(_registros);

  /// Registro de [codigo], ou nulo se desconhecido.
  RegistroMock? registroPorCodigo(String codigo) => _registros[codigo];

  static String _codigoCrockford(int numero) {
    final chars = List<String>.filled(tamanhoCodigoRastreio, '0');
    var resto = numero;
    for (var i = tamanhoCodigoRastreio - 1; i >= 0 && resto > 0; i--) {
      chars[i] = alfabetoCodigoRastreio[resto % 32];
      resto ~/= 32;
    }
    return chars.join();
  }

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

  /// Grade de 0,0005 grau (~55 m), a mesma da API real.
  static double _arredondarNaGrade(double v) =>
      (v * 2000).roundToDouble() / 2000;
}

/// Limiares (dias em aberto) de demonstração para cada status da demanda.
const int _kDiasEmAndamento = 7;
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
