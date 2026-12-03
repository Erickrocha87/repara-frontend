import 'package:repara/features/demands/domain/entities/coordenada.dart';

/// Por que o mapa está sem a localização do usuário.
enum MapMotivoSemLocalizacao {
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

/// Sem a localização do usuário e sem lugar escolhido: a aba Mapa não monta
/// o mapa nem pede demandas (AC-6).
final class MapSemLocalizacao extends MapOriginState {
  const MapSemLocalizacao({required this.motivo});

  final MapMotivoSemLocalizacao motivo;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MapSemLocalizacao && motivo == other.motivo;

  @override
  int get hashCode => motivo.hashCode;

  @override
  String toString() => 'MapSemLocalizacao(motivo: ${motivo.name})';
}

/// Mapa num lugar escolhido pela busca, sem a localização do usuário (AC-7,
/// AC-8).
///
/// [centro] é a origem das demandas; [motivo] é o de antes da escolha (por
/// que não há localização), usado pela ação "Usar minha localização" e por
/// `retomar`.
final class MapNoLugar extends MapOriginState {
  const MapNoLugar({required this.centro, required this.motivo});

  /// Coordenada do lugar escolhido: dado pessoal (revela onde a pessoa quer
  /// olhar).
  final Coordenada centro;

  final MapMotivoSemLocalizacao motivo;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MapNoLugar && centro == other.centro && motivo == other.motivo;

  @override
  int get hashCode => Object.hash(centro, motivo);

  /// Não expõe a coordenada do lugar (dado pessoal).
  @override
  String toString() => 'MapNoLugar(<omitido>, motivo: ${motivo.name})';
}
