import 'package:repara/core/formatting/codigo_protocolo.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';

/// Registro em memória de uma ocorrência enviada ao mock.
///
/// Guarda o mínimo para o acompanhamento por código (T16): sem foto, sem texto
/// livre e com a coordenada só aproximada (arredondada a ~100 m). Demonstração:
/// não existe equivalente no backend e some ao fechar o app.
///
/// A T16 lê estes dados pelo próprio mock (`registroPorCodigo`); a interface
/// `ReparaRepository` não tem consulta por código até a T16 defini-la.
final class RegistroMock {
  const RegistroMock({
    required this.codigoRastreio,
    required this.demandaId,
    required this.categoria,
    required this.coordenadaAproximada,
    required this.criadaEm,
    required this.registradoEm,
    required this.relatos,
    required this.somadoAExistente,
  });

  final String codigoRastreio;
  final String demandaId;
  final Categoria categoria;

  /// Coordenada arredondada a 3 casas decimais (~110 m).
  final Coordenada coordenadaAproximada;

  /// Data de criação da DEMANDA a que o relato ficou ligado. Numa demanda nova
  /// é o próprio momento do relato; ao somar a uma existente é uma data
  /// simulada no passado (momento do relato menos `criadaHaDias`). Não é o
  /// momento do relato: para isso use [registradoEm].
  final DateTime criadaEm;

  /// Momento em que ESTE relato foi registrado (relógio do mock).
  final DateTime registradoEm;

  /// Relatos da demanda logo após este envio.
  final int relatos;

  final bool somadoAExistente;

  @override
  // Localização é dado pessoal e o código é a única credencial de consulta:
  // ficam fora de logs e mensagens (código mascarado).
  String toString() =>
      'RegistroMock(codigoRastreio: ${mascararCodigo(codigoRastreio)}, '
      'demandaId: $demandaId, somadoAExistente: $somadoAExistente)';
}
