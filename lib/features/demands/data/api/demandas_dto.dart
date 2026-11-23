import 'package:repara/core/api/falha_de_api.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_detalhe.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/mudanca_status.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';
import 'package:repara/features/map/domain/map_projection.dart';

/// Conversão das respostas JSON de leitura (`GET /categorias`, `GET /demandas`,
/// `GET /demandas/{id}`) para as entidades do domínio.
///
/// Formato inesperado (campo ausente, tipo errado, data inválida) lança
/// [kFalhaRespostaInvalida]; nenhuma mensagem carrega o corpo. Enums
/// desconhecidos são tolerados (ver cada função). Ver `docs/API_CONTRACT.md`.

/// Status de demanda do contrato; `null` para um valor desconhecido.
StatusDemanda? statusDemandaDoContrato(Object? valor) => switch (valor) {
  'ABERTA' => StatusDemanda.aberta,
  'EM_ANDAMENTO' => StatusDemanda.emAndamento,
  'RESOLVIDA' => StatusDemanda.resolvida,
  'REJEITADA' => StatusDemanda.rejeitada,
  _ => null,
};

Map<String, Object?> _objeto(Object? valor) {
  if (valor is! Map<String, Object?>) throw kFalhaRespostaInvalida;
  return valor;
}

List<Object?> _lista(Object? valor) {
  if (valor is! List<Object?>) throw kFalhaRespostaInvalida;
  return valor;
}

int _inteiro(Object? valor) {
  if (valor is! int) throw kFalhaRespostaInvalida;
  return valor;
}

double _decimal(Object? valor) {
  if (valor is! num || !valor.isFinite) throw kFalhaRespostaInvalida;
  return valor.toDouble();
}

String _texto(Object? valor) {
  if (valor is! String || valor.isEmpty) throw kFalhaRespostaInvalida;
  return valor;
}

DateTime _data(Object? valor) {
  final texto = _texto(valor);
  final data = DateTime.tryParse(texto);
  if (data == null) throw kFalhaRespostaInvalida;
  return data.toUtc();
}

DateTime? _dataOpcional(Object? valor) => valor == null ? null : _data(valor);

String? _textoOpcional(Object? valor) => valor == null ? null : _texto(valor);

/// `GET /categorias`: lista de `{id, codigo, nome}`.
List<Categoria> categoriasDeJson(Object? json) {
  return [for (final item in _lista(json)) categoriaDeJson(item)];
}

Categoria categoriaDeJson(Object? json) {
  final mapa = _objeto(json);
  return Categoria(
    id: _inteiro(mapa['id']),
    codigo: _texto(mapa['codigo']),
    nome: _texto(mapa['nome']),
  );
}

Coordenada _posicao(Map<String, Object?> mapa) => Coordenada(
  latitude: _decimal(mapa['latitude']),
  longitude: _decimal(mapa['longitude']),
);

/// `GET /demandas`: `{itens: [...], truncado}`. Itens com status desconhecido
/// são ignorados; a distância é calculada a partir de [centro].
List<DemandaProxima> demandasProximasDeJson(
  Object? json, {
  required Coordenada centro,
}) {
  final corpo = _objeto(json);
  final itens = _lista(corpo['itens']);
  final demandas = <DemandaProxima>[];
  for (final bruto in itens) {
    final mapa = _objeto(bruto);
    final categoria = categoriaDeJson(mapa['categoria']);
    final id = _inteiro(mapa['id']);
    final relatos = _inteiro(mapa['relatos']);
    final posicao = _posicao(mapa);
    final criadoEm = _data(mapa['criadoEm']);
    _data(mapa['atualizadoEm']);
    final status = statusDemandaDoContrato(_texto(mapa['status']));
    if (status == null) continue;
    demandas.add(
      DemandaProxima(
        id: id.toString(),
        categoria: categoria,
        tituloExibicao: categoria.nome,
        relatos: relatos,
        distanciaMetros: distanceMeters(centro, posicao),
        status: status,
        posicaoMapa: posicao,
        criadoEm: criadoEm,
        historico: const [],
      ),
    );
  }
  return demandas;
}

/// `GET /demandas/{id}`. Status atual desconhecido vira `null`; entradas do
/// histórico com status desconhecido são descartadas.
DemandaDetalhe demandaDetalheDeJson(Object? json) {
  final mapa = _objeto(json);
  final historico = <MudancaStatus>[];
  StatusDemanda? anterior;
  for (final bruto in _lista(mapa['historico'])) {
    final entrada = _objeto(bruto);
    final status = statusDemandaDoContrato(_texto(entrada['status']));
    final em = _data(entrada['em']);
    if (status == null) continue;
    historico.add(
      MudancaStatus(
        statusAnterior: anterior,
        statusNovo: status,
        alteradoEm: em,
      ),
    );
    anterior = status;
  }
  return DemandaDetalhe(
    id: _inteiro(mapa['id']).toString(),
    categoria: categoriaDeJson(mapa['categoria']),
    status: statusDemandaDoContrato(_texto(mapa['status'])),
    relatos: _inteiro(mapa['relatos']),
    posicao: _posicao(mapa),
    criadoEm: _data(mapa['criadoEm']),
    encerradoEm: _dataOpcional(mapa['encerradoEm']),
    numeroProtocolo: _textoOpcional(mapa['numeroProtocolo']),
    historico: historico,
  );
}
