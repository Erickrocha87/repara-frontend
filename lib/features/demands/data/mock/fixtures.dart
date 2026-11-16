import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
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
  codigo: 'POSTE',
  nome: 'Poste sem Iluminação',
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

// ── Demandas próximas ─────────────────────────────────────────────────────────

/// As 12 demandas próximas ao [kFixturesCentro] dentro do raio de 2000 m.
///
/// A 13ª fixture ([kFixtureDemandaForaDoRaio]) está fora do raio e é usada
/// para testar que o filtro de terminais funciona corretamente.
///
/// Dados de demonstração — não representam dados reais de backend.
const kFixturesDemandas = <DemandaProxima>[
  // #1 — Buraco, Av. Ipiranga (spec §7.2 pino 1 — azul, badge 4, EM_ANDAMENTO)
  DemandaProxima(
    id: 'd-001',
    categoria: _buraco,
    tituloExibicao: 'Buraco na via',
    enderecoFormatado: 'Av. Ipiranga, 240',
    relatos: 4,
    distanciaMetros: 180,
    status: StatusDemanda.emAndamento,
    posicaoMapa: Coordenada(latitude: -30.0268, longitude: -51.2301),
  ),
  // #2 — Poste, Rua dos Andradas (spec §7.2 pino 2 — roxo, badge 7, ABERTA)
  // Título: "Iluminação apagada" conforme PDF (Q3); categoria continua POSTE.
  DemandaProxima(
    id: 'd-002',
    categoria: _poste,
    tituloExibicao: 'Iluminação apagada',
    enderecoFormatado: 'Rua dos Andradas, 1020',
    relatos: 7,
    distanciaMetros: 240,
    status: StatusDemanda.aberta,
    posicaoMapa: Coordenada(latitude: -30.0263, longitude: -51.2278),
  ),
  // #3 — Dejeto, Praça da Alfândega (spec §7.2 pino 3 — verde, badge 1, ABERTA)
  DemandaProxima(
    id: 'd-003',
    categoria: _dejeto,
    tituloExibicao: 'Lixo acumulado',
    enderecoFormatado: 'Praça da Alfândega',
    relatos: 1,
    distanciaMetros: 320,
    status: StatusDemanda.aberta,
    posicaoMapa: Coordenada(latitude: -30.0272, longitude: -51.2265),
  ),
  // #4 — Esgoto, Av. Borges de Medeiros (spec §7.2 pino 4 — âmbar, badge 3, EM_ANDAMENTO)
  DemandaProxima(
    id: 'd-004',
    categoria: _esgoto,
    tituloExibicao: 'Vazamento de esgoto',
    enderecoFormatado: 'Av. Borges de Medeiros, 500',
    relatos: 3,
    distanciaMetros: 420,
    status: StatusDemanda.emAndamento,
    posicaoMapa: Coordenada(latitude: -30.0290, longitude: -51.2265),
  ),
  // #5–12 — fora do viewport mas dentro dos 2000 m (spec §7.2)
  DemandaProxima(
    id: 'd-005',
    categoria: _buraco,
    tituloExibicao: 'Buraco na via',
    enderecoFormatado: 'Rua da Praia, 180',
    relatos: 2,
    distanciaMetros: 540,
    status: StatusDemanda.aberta,
    posicaoMapa: Coordenada(latitude: -30.0255, longitude: -51.2310),
  ),
  DemandaProxima(
    id: 'd-006',
    categoria: _buraco,
    tituloExibicao: 'Buraco na via',
    enderecoFormatado: 'Av. Salgado Filho, 90',
    relatos: 5,
    distanciaMetros: 680,
    status: StatusDemanda.emAndamento,
    posicaoMapa: Coordenada(latitude: -30.0283, longitude: -51.2252),
  ),
  DemandaProxima(
    id: 'd-007',
    categoria: _esgoto,
    tituloExibicao: 'Esgoto a céu aberto',
    enderecoFormatado: 'Rua Sete de Setembro, 300',
    relatos: 2,
    distanciaMetros: 820,
    status: StatusDemanda.emAndamento,
    posicaoMapa: Coordenada(latitude: -30.0245, longitude: -51.2295),
  ),
  DemandaProxima(
    id: 'd-008',
    categoria: _dejeto,
    tituloExibicao: 'Entulho na calçada',
    enderecoFormatado: 'Rua Marechal Floriano, 45',
    relatos: 1,
    distanciaMetros: 960,
    status: StatusDemanda.aberta,
    posicaoMapa: Coordenada(latitude: -30.0262, longitude: -51.2320),
  ),
  DemandaProxima(
    id: 'd-009',
    categoria: _poste,
    tituloExibicao: 'Poste sem iluminação',
    enderecoFormatado: 'Av. Alberto Bins, 700',
    relatos: 3,
    distanciaMetros: 1100,
    status: StatusDemanda.emAndamento,
    posicaoMapa: Coordenada(latitude: -30.0298, longitude: -51.2278),
  ),
  DemandaProxima(
    id: 'd-010',
    categoria: _buraco,
    tituloExibicao: 'Buraco na via',
    enderecoFormatado: 'Rua Uruguai, 120',
    relatos: 2,
    distanciaMetros: 1350,
    status: StatusDemanda.aberta,
    posicaoMapa: Coordenada(latitude: -30.0252, longitude: -51.2260),
  ),
  DemandaProxima(
    id: 'd-011',
    categoria: _dejeto,
    tituloExibicao: 'Descarte irregular',
    enderecoFormatado: 'Av. Venâncio Aires, 400',
    relatos: 1,
    distanciaMetros: 1620,
    status: StatusDemanda.aberta,
    posicaoMapa: Coordenada(latitude: -30.0285, longitude: -51.2240),
  ),
  DemandaProxima(
    id: 'd-012',
    categoria: _esgoto,
    tituloExibicao: 'Vazamento',
    enderecoFormatado: 'Rua Demétrio Ribeiro, 85',
    relatos: 1,
    distanciaMetros: 1870,
    status: StatusDemanda.aberta,
    posicaoMapa: Coordenada(latitude: -30.0310, longitude: -51.2230),
  ),
];

/// Fixture fora do raio de 2000 m — usada para testar que o repositório
/// não retorna demandas além do limite configurado.
///
/// Esta fixture NÃO está incluída em [kFixturesDemandas].
const kFixtureDemandaForaDoRaio = DemandaProxima(
  id: 'd-013',
  categoria: _esgoto,
  tituloExibicao: 'Esgoto na Zona Norte (fora do raio)',
  enderecoFormatado: 'Rua Farrapos, 3000 — Floresta',
  relatos: 1,
  distanciaMetros: 4200,
  status: StatusDemanda.resolvida,
  posicaoMapa: Coordenada(latitude: -29.9950, longitude: -51.2200),
);
