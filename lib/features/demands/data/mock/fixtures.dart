import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/mudanca_status.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';

/// Centro de referência para as fixtures: Porto Alegre Centro Histórico.
const kFixturesCentro = Coordenada(latitude: -30.0277, longitude: -51.2287);

// ── Categorias ────────────────────────────────────────────────────────────────

const _buraco = Categoria(
  id: 1,
  codigo: 'BURACO',
  nome: 'Buraco na Via',
  raioMatchingMetros: 50,
);

const _esgoto = Categoria(
  id: 2,
  codigo: 'ESGOTO',
  nome: 'Esgoto a Céu Aberto',
  raioMatchingMetros: 100,
);

const _poste = Categoria(
  id: 3,
  codigo: 'POSTE_CAIDO',
  nome: 'Poste caído',
  raioMatchingMetros: 30,
);

const _dejeto = Categoria(
  id: 4,
  codigo: 'DEJETO',
  nome: 'Dejeto Animal',
  raioMatchingMetros: 80,
);

/// As 4 categorias de ocorrência mockadas (spec §7.2).
const kFixturesCategorias = <Categoria>[_buraco, _esgoto, _poste, _dejeto];

// ── Tempo de demonstração ─────────────────────────────────────────────────────

/// Instante de referência das fixtures. Todas as datas (`criadoEm` e o
/// histórico) são deslocamentos fixos a partir dele, então as fixtures são
/// determinísticas. `demandasDemonstracaoAoRedor` as reancora num relógio
/// informado (o relógio do mock).
final DateTime kFixturesReferencia = DateTime.utc(2026, 11, 18, 12);

/// Dias entre a criação e a passagem para EM_ANDAMENTO (demonstração).
const int kDiasAteAndamentoDemo = 2;

/// Dias entre a criação e a resolução (demonstração).
const int kDiasAteResolucaoDemo = 9;

/// Dias entre a criação e a rejeição (demonstração).
const int kDiasAteRejeicaoDemo = 4;

/// Histórico de status coerente com [status], a partir de [criadoEm].
///
/// Fonte: contrato (`historico_status_demanda`); dados do mock.
/// - ABERTA: `null → ABERTA`.
/// - EM_ANDAMENTO: `null → ABERTA`, `ABERTA → EM_ANDAMENTO`.
/// - RESOLVIDA: como EM_ANDAMENTO, mais `EM_ANDAMENTO → RESOLVIDA`.
/// - REJEITADA: `null → ABERTA`, `ABERTA → REJEITADA`.
List<MudancaStatus> historicoDemonstracao(
  StatusDemanda status,
  DateTime criadoEm,
) {
  DateTime depois(int dias) => criadoEm.add(Duration(days: dias));
  final criacao = MudancaStatus(
    statusNovo: StatusDemanda.aberta,
    alteradoEm: criadoEm,
  );
  final andamento = MudancaStatus(
    statusAnterior: StatusDemanda.aberta,
    statusNovo: StatusDemanda.emAndamento,
    alteradoEm: depois(kDiasAteAndamentoDemo),
  );
  return List.unmodifiable(switch (status) {
    StatusDemanda.aberta => [criacao],
    StatusDemanda.emAndamento => [criacao, andamento],
    StatusDemanda.resolvida => [
      criacao,
      andamento,
      MudancaStatus(
        statusAnterior: StatusDemanda.emAndamento,
        statusNovo: StatusDemanda.resolvida,
        alteradoEm: depois(kDiasAteResolucaoDemo),
      ),
    ],
    StatusDemanda.rejeitada => [
      criacao,
      MudancaStatus(
        statusAnterior: StatusDemanda.aberta,
        statusNovo: StatusDemanda.rejeitada,
        alteradoEm: depois(kDiasAteRejeicaoDemo),
      ),
    ],
  });
}

/// Monta uma fixture. [idadeDias] é a idade da demanda em [kFixturesReferencia]
/// e precisa cobrir o último passo do histórico do [status]. O protocolo da
/// prefeitura só existe para EM_ANDAMENTO e RESOLVIDA (e pode faltar).
DemandaProxima _demanda({
  required String id,
  required Categoria categoria,
  required String titulo,
  required String endereco,
  required int relatos,
  required double distanciaMetros,
  required StatusDemanda status,
  required Coordenada posicao,
  required int idadeDias,
  String? protocolo,
}) {
  assert(
    protocolo == null ||
        status == StatusDemanda.emAndamento ||
        status == StatusDemanda.resolvida,
    'protocolo só para EM_ANDAMENTO ou RESOLVIDA',
  );
  final criadoEm = kFixturesReferencia.subtract(Duration(days: idadeDias));
  return DemandaProxima(
    id: id,
    categoria: categoria,
    tituloExibicao: titulo,
    enderecoFormatado: endereco,
    relatos: relatos,
    distanciaMetros: distanciaMetros,
    status: status,
    posicaoMapa: posicao,
    criadoEm: criadoEm,
    numeroProtocolo: protocolo,
    historico: historicoDemonstracao(status, criadoEm),
  );
}

// ── Demandas próximas ─────────────────────────────────────────────────────────

/// As 12 demandas próximas ao [kFixturesCentro] dentro do raio de 2000 m.
///
/// Mistura status (10 não encerradas, 1 RESOLVIDA e 1 REJEITADA) e as 4
/// categorias. A 13ª fixture ([kFixtureDemandaForaDoRaio]) está fora do raio e
/// é usada para testar que o filtro de terminais funciona corretamente.
///
/// Dados de demonstração — não representam dados reais de backend. Datas,
/// histórico e protocolos: fonte contrato; dados do mock.
final kFixturesDemandas = <DemandaProxima>[
  // #1 — Buraco, Av. Ipiranga (spec §7.2 pino 1 — azul, badge 4, EM_ANDAMENTO)
  _demanda(
    id: 'd-001',
    categoria: _buraco,
    titulo: 'Buraco na via',
    endereco: 'Av. Ipiranga, 240',
    relatos: 4,
    distanciaMetros: 180,
    status: StatusDemanda.emAndamento,
    posicao: const Coordenada(latitude: -30.0268, longitude: -51.2301),
    idadeDias: 14,
    protocolo: 'DEMO-2026-000101',
  ),
  // #2 — Poste, Rua dos Andradas (spec §7.2 pino 2 — roxo, badge 7, ABERTA)
  // Título: "Iluminação apagada" conforme PDF (Q3); categoria continua POSTE_CAIDO.
  _demanda(
    id: 'd-002',
    categoria: _poste,
    titulo: 'Iluminação apagada',
    endereco: 'Rua dos Andradas, 1020',
    relatos: 7,
    distanciaMetros: 240,
    status: StatusDemanda.aberta,
    posicao: const Coordenada(latitude: -30.0263, longitude: -51.2278),
    idadeDias: 14,
  ),
  // #3 — Dejeto, Praça da Alfândega (spec §7.2 pino 3 — verde, badge 1, ABERTA)
  _demanda(
    id: 'd-003',
    categoria: _dejeto,
    titulo: 'Lixo acumulado',
    endereco: 'Praça da Alfândega',
    relatos: 1,
    distanciaMetros: 320,
    status: StatusDemanda.aberta,
    posicao: const Coordenada(latitude: -30.0272, longitude: -51.2265),
    idadeDias: 3,
  ),
  // #4 — Esgoto, Av. Borges de Medeiros (spec §7.2 pino 4 — âmbar, badge 3, EM_ANDAMENTO)
  // Sem protocolo emitido ainda (o protocolo pode faltar).
  _demanda(
    id: 'd-004',
    categoria: _esgoto,
    titulo: 'Vazamento de esgoto',
    endereco: 'Av. Borges de Medeiros, 500',
    relatos: 3,
    distanciaMetros: 420,
    status: StatusDemanda.emAndamento,
    posicao: const Coordenada(latitude: -30.0290, longitude: -51.2265),
    idadeDias: 8,
  ),
  // #5–12 — fora do viewport mas dentro dos 2000 m (spec §7.2)
  _demanda(
    id: 'd-005',
    categoria: _buraco,
    titulo: 'Buraco na via',
    endereco: 'Rua da Praia, 180',
    relatos: 2,
    distanciaMetros: 540,
    status: StatusDemanda.aberta,
    posicao: const Coordenada(latitude: -30.0255, longitude: -51.2310),
    idadeDias: 5,
  ),
  _demanda(
    id: 'd-006',
    categoria: _buraco,
    titulo: 'Buraco na via',
    endereco: 'Av. Salgado Filho, 90',
    relatos: 5,
    distanciaMetros: 680,
    status: StatusDemanda.emAndamento,
    posicao: const Coordenada(latitude: -30.0283, longitude: -51.2252),
    idadeDias: 21,
    protocolo: 'DEMO-2026-000102',
  ),
  _demanda(
    id: 'd-007',
    categoria: _esgoto,
    titulo: 'Esgoto a céu aberto',
    endereco: 'Rua Sete de Setembro, 300',
    relatos: 2,
    distanciaMetros: 820,
    status: StatusDemanda.emAndamento,
    posicao: const Coordenada(latitude: -30.0245, longitude: -51.2295),
    idadeDias: 6,
  ),
  _demanda(
    id: 'd-008',
    categoria: _dejeto,
    titulo: 'Entulho na calçada',
    endereco: 'Rua Marechal Floriano, 45',
    relatos: 1,
    distanciaMetros: 960,
    status: StatusDemanda.aberta,
    posicao: const Coordenada(latitude: -30.0262, longitude: -51.2320),
    idadeDias: 1,
  ),
  _demanda(
    id: 'd-009',
    categoria: _poste,
    titulo: 'Poste sem iluminação',
    endereco: 'Av. Alberto Bins, 700',
    relatos: 3,
    distanciaMetros: 1100,
    status: StatusDemanda.emAndamento,
    posicao: const Coordenada(latitude: -30.0298, longitude: -51.2278),
    idadeDias: 18,
    protocolo: 'DEMO-2026-000103',
  ),
  _demanda(
    id: 'd-010',
    categoria: _buraco,
    titulo: 'Buraco na via',
    endereco: 'Rua Uruguai, 120',
    relatos: 2,
    distanciaMetros: 1350,
    status: StatusDemanda.aberta,
    posicao: const Coordenada(latitude: -30.0252, longitude: -51.2260),
    idadeDias: 9,
  ),
  // Encerrada: não aparece no mapa (AC-4).
  _demanda(
    id: 'd-011',
    categoria: _dejeto,
    titulo: 'Descarte irregular',
    endereco: 'Av. Venâncio Aires, 400',
    relatos: 1,
    distanciaMetros: 1620,
    status: StatusDemanda.resolvida,
    posicao: const Coordenada(latitude: -30.0285, longitude: -51.2240),
    idadeDias: 30,
    protocolo: 'DEMO-2026-000090',
  ),
  // Encerrada: não aparece no mapa (AC-4).
  _demanda(
    id: 'd-012',
    categoria: _esgoto,
    titulo: 'Vazamento',
    endereco: 'Rua Demétrio Ribeiro, 85',
    relatos: 1,
    distanciaMetros: 1870,
    status: StatusDemanda.rejeitada,
    posicao: const Coordenada(latitude: -30.0310, longitude: -51.2230),
    idadeDias: 25,
  ),
];

/// Fixture fora do raio de 2000 m — usada para testar que o repositório
/// não retorna demandas além do limite configurado.
///
/// Esta fixture NÃO está incluída em [kFixturesDemandas].
final kFixtureDemandaForaDoRaio = _demanda(
  id: 'd-013',
  categoria: _esgoto,
  titulo: 'Esgoto na Zona Norte (fora do raio)',
  endereco: 'Rua Farrapos, 3000 — Floresta',
  relatos: 1,
  distanciaMetros: 4200,
  status: StatusDemanda.resolvida,
  posicao: const Coordenada(latitude: -29.9950, longitude: -51.2200),
  idadeDias: 40,
  protocolo: 'DEMO-2026-000080',
);
