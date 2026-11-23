import 'package:repara/core/api/falha_de_api.dart';
import 'package:repara/core/formatting/codigo_protocolo.dart';
import 'package:repara/features/demands/data/api/demandas_dto.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';
import 'package:repara/features/demands/domain/entities/status_ocorrencia.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';
import 'package:repara/features/tracking/domain/acompanhamento_demanda.dart';
import 'package:repara/features/tracking/domain/linha_do_tempo.dart';
import 'package:repara/features/tracking/domain/ocorrencia_resumo.dart';

/// Conversão da resposta `201` de `POST /ocorrencia` (`{status, codigoRastreio}`)
/// em [ResultadoEnvio].
///
/// O código precisa estar na forma canônica (8 caracteres do alfabeto
/// Crockford, sem prefixo nem traço): nada é normalizado nem corrigido. `status`
/// ausente ou que não seja texto é resposta inválida; um valor de texto que o
/// app não conhece é tolerado e vira [StatusOcorrencia.desconhecido]. Qualquer
/// outro formato lança [kFalhaRespostaInvalida], sem carregar o corpo.
ResultadoEnvio resultadoEnvioDeJson(
  Object? json, {
  required DateTime registradoEm,
}) {
  if (json is! Map<String, Object?>) throw kFalhaRespostaInvalida;
  final codigo = json['codigoRastreio'];
  final status = json['status'];
  if (codigo is! String || status is! String || status.isEmpty) {
    throw kFalhaRespostaInvalida;
  }
  if (normalizarCodigo(codigo) != codigo) throw kFalhaRespostaInvalida;
  return ResultadoEnvio(
    codigoRastreio: codigo,
    statusOcorrencia: StatusOcorrencia.deCodigo(status),
    registradoEm: registradoEm,
  );
}

Map<String, Object?> _objeto(Object? valor) {
  if (valor is! Map<String, Object?>) throw kFalhaRespostaInvalida;
  return valor;
}

String _texto(Object? valor) {
  if (valor is! String || valor.isEmpty) throw kFalhaRespostaInvalida;
  return valor;
}

String? _textoOpcional(Object? valor) => valor == null ? null : _texto(valor);

/// Código de rastreio na forma canônica; qualquer outra coisa é inválida.
String _codigo(Object? valor) {
  final codigo = _texto(valor);
  if (normalizarCodigo(codigo) != codigo) throw kFalhaRespostaInvalida;
  return codigo;
}

DateTime _data(Object? valor) {
  final data = DateTime.tryParse(_texto(valor));
  if (data == null) throw kFalhaRespostaInvalida;
  return data.toUtc();
}

/// `statusDemanda`: `null` ou texto; valor desconhecido vira `null`.
StatusDemanda? _statusDemanda(Object? valor) {
  if (valor == null) return null;
  if (valor is! String) throw kFalhaRespostaInvalida;
  return statusDemandaDeCodigo(valor);
}

/// Conversão da resposta `200` de `POST /ocorrencia/consulta` em
/// [AcompanhamentoDemanda].
///
/// Tolera status desconhecidos (ocorrência, demanda e eventos) e datas nulas
/// nos eventos; campo obrigatório ausente ou de tipo errado lança
/// [kFalhaRespostaInvalida], sem carregar o corpo. `demandaId` fica nulo: a
/// resposta não o traz.
AcompanhamentoDemanda acompanhamentoDeJson(Object? json) {
  final mapa = _objeto(json);
  final eventos = mapa['linhaDoTempo'];
  if (eventos is! List<Object?>) throw kFalhaRespostaInvalida;
  final minha = mapa['minha'];
  if (minha is! bool) throw kFalhaRespostaInvalida;
  return AcompanhamentoDemanda(
    codigo: _codigo(mapa['codigo']),
    statusOcorrencia: StatusOcorrencia.deCodigo(
      _texto(mapa['statusOcorrencia']),
    ),
    statusDemanda: _statusDemanda(mapa['statusDemanda']),
    numeroProtocolo: _textoOpcional(mapa['numeroProtocolo']),
    categoria: categoriaDeJson(mapa['categoria']),
    criadoEm: _data(mapa['criadoEm']),
    atualizadoEm: _data(mapa['atualizadoEm']),
    linhaDoTempo: [for (final bruto in eventos) _evento(bruto)],
    minha: minha,
  );
}

EventoLinhaDoTempo _evento(Object? json) {
  final mapa = _objeto(json);
  final status = mapa['status'];
  if (status != null && status is! String) throw kFalhaRespostaInvalida;
  final em = mapa['em'];
  return EventoLinhaDoTempo(
    tipo: TipoEventoLinhaDoTempo.deCodigo(status is String ? status : null),
    em: em == null ? null : _data(em),
  );
}

/// Conversão da resposta `200` de `GET /me/ocorrencias` em
/// [PaginaOcorrencias]. `proximoCursor` é opaco: `null` na última página, senão
/// um texto não vazio devolvido sem alteração.
PaginaOcorrencias paginaOcorrenciasDeJson(Object? json) {
  final mapa = _objeto(json);
  final itens = mapa['itens'];
  if (itens is! List<Object?>) throw kFalhaRespostaInvalida;
  return PaginaOcorrencias(
    itens: [for (final bruto in itens) _resumo(bruto)],
    proximoCursor: _textoOpcional(mapa['proximoCursor']),
  );
}

OcorrenciaResumo _resumo(Object? json) {
  final mapa = _objeto(json);
  return OcorrenciaResumo(
    codigo: _codigo(mapa['codigo']),
    statusOcorrencia: StatusOcorrencia.deCodigo(
      _texto(mapa['statusOcorrencia']),
    ),
    statusDemanda: _statusDemanda(mapa['statusDemanda']),
    numeroProtocolo: _textoOpcional(mapa['numeroProtocolo']),
    categoria: categoriaDeJson(mapa['categoria']),
    criadoEm: _data(mapa['criadoEm']),
    atualizadoEm: _data(mapa['atualizadoEm']),
  );
}
