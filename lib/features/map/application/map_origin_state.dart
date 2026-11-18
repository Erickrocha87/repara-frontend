import 'package:repara/features/demands/domain/entities/coordenada.dart';

/// Por que o mapa está na região de demonstração.
enum MapMotivoDemonstracao {
  /// Permissão ainda não concedida (pode ser pedida).
  permissaoNegada,

  /// Permissão negada permanentemente: só pelas configurações do sistema.
  permissaoNegadaPermanente,

  /// Serviço de localização do aparelho desligado.
  servicoDesligado,

  /// Localização indisponível (inclui estouro de prazo da primeira leitura).
  indisponivel,

  /// O usuário escolheu "Agora não".
  usuarioRecusou,
}

/// Origem do mapa e das demandas próximas.
///
/// Coordenadas são dado pessoal: ficam só em memória e nenhum [toString]
/// as expõe.
sealed class MapOriginState {
  const MapOriginState();
}

/// Primeira leitura de localização ainda não chegou.
final class MapAguardandoLocalizacao extends MapOriginState {
  const MapAguardandoLocalizacao();

  @override
  bool operator ==(Object other) => other is MapAguardandoLocalizacao;

  @override
  int get hashCode => (MapAguardandoLocalizacao).hashCode;

  @override
  String toString() => 'MapAguardandoLocalizacao()';
}

/// Mapa na posição do usuário.
///
/// [origem] é o centro das demandas (muda só na primeira leitura ou quando
/// "centralizar" cai a mais de 1000 m dela); [ultimaLeitura] e [precisao]
/// acompanham a leitura mais recente.
final class MapNoUsuario extends MapOriginState {
  const MapNoUsuario({
    required this.origem,
    required this.ultimaLeitura,
    required this.precisao,
  });

  final Coordenada origem;
  final Coordenada ultimaLeitura;

  /// Precisão da leitura, em metros.
  final double precisao;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MapNoUsuario &&
          origem == other.origem &&
          ultimaLeitura == other.ultimaLeitura &&
          precisao == other.precisao;

  @override
  int get hashCode => Object.hash(origem, ultimaLeitura, precisao);

  /// Não expõe coordenadas nem precisão (dado pessoal).
  @override
  String toString() => 'MapNoUsuario(<omitido>)';
}

/// Mapa na região de demonstração.
final class MapEmDemonstracao extends MapOriginState {
  const MapEmDemonstracao({required this.motivo});

  final MapMotivoDemonstracao motivo;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MapEmDemonstracao && motivo == other.motivo;

  @override
  int get hashCode => motivo.hashCode;

  @override
  String toString() => 'MapEmDemonstracao(motivo: ${motivo.name})';
}
