import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/report/data/geolocator_gateway.dart'
    show PermissaoLocalizacao;

// Mesmo enum do gateway (concedida, negada, negadaPermanente), exposto junto
// com o serviço para quem consulta ou pede a permissão.
export 'package:repara/features/report/data/geolocator_gateway.dart'
    show PermissaoLocalizacao;

/// Estado da obtenção de localização do aparelho.
///
/// Coordenadas são dado pessoal: nunca devem ser logadas nem persistidas.
sealed class LocationState {
  const LocationState();
}

/// Aguardando a primeira leitura do GPS.
final class LocationAdquirindo extends LocationState {
  const LocationAdquirindo();

  @override
  String toString() => 'LocationAdquirindo()';
}

/// Localização obtida.
final class LocationPronto extends LocationState {
  const LocationPronto({
    required this.coordenada,
    required this.precisaoMetros,
  });

  final Coordenada coordenada;
  final double precisaoMetros;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LocationPronto &&
          coordenada == other.coordenada &&
          precisaoMetros == other.precisaoMetros;

  @override
  int get hashCode => Object.hash(coordenada, precisaoMetros);

  /// Não expõe coordenada nem precisão (dado pessoal).
  @override
  String toString() => 'LocationPronto(<omitido>)';
}

/// Permissão de localização negada (pode ser pedida de novo).
final class LocationPermissaoNegada extends LocationState {
  const LocationPermissaoNegada();

  @override
  String toString() => 'LocationPermissaoNegada()';
}

/// Permissão negada permanentemente: só pelas configurações do sistema.
final class LocationPermissaoNegadaPermanente extends LocationState {
  const LocationPermissaoNegadaPermanente();

  @override
  String toString() => 'LocationPermissaoNegadaPermanente()';
}

/// Serviço de localização do aparelho desligado.
final class LocationServicoDesligado extends LocationState {
  const LocationServicoDesligado();

  @override
  String toString() => 'LocationServicoDesligado()';
}

/// Localização indisponível por outro motivo (timeout, erro do plugin...).
final class LocationIndisponivel extends LocationState {
  const LocationIndisponivel();

  @override
  String toString() => 'LocationIndisponivel()';
}

/// Fonte de localização do aparelho (when-in-use, sem background).
///
/// A implementação real chega na T9; testes usam `FakeLocationService`.
abstract interface class LocationService {
  /// Emite os estados da obtenção de localização, começando por
  /// [LocationAdquirindo]. Cancelar a assinatura encerra a leitura.
  ///
  /// Estourar o prazo da primeira posição emite [LocationIndisponivel] mas
  /// mantém a leitura: se uma posição chegar depois, volta a
  /// [LocationPronto]. "Tentar de novo" = cancelar a assinatura e assinar
  /// `observar()` de novo (refaz checagem de serviço e permissão).
  ///
  /// GPS contínuo só enquanto a tela de captura está aberta: quem assina
  /// (T10) deve cancelar a assinatura quando o rascunho fixar a coordenada e
  /// ao sair da tela. Alvos: Android e iOS; web e desktop não são alvos da
  /// captura (sem localização/câmera utilizáveis ali).
  ///
  /// Com [pedirPermissao] `false` nunca abre o diálogo de permissão do SO:
  /// sem permissão concedida emite [LocationPermissaoNegada] (ou
  /// [LocationPermissaoNegadaPermanente]); com permissão já concedida segue
  /// normalmente.
  Stream<LocationState> observar({bool pedirPermissao = true});

  /// Consulta a permissão "durante o uso" sem abrir o diálogo do sistema.
  ///
  /// Falhas do plugin chegam como `LocalizacaoGatewayException`.
  Future<PermissaoLocalizacao> permissao();

  /// Abre o diálogo de permissão do sistema (único ponto que o faz, além da
  /// leitura de [observar] com `pedirPermissao` true) e devolve o resultado.
  ///
  /// Falhas do plugin chegam como `LocalizacaoGatewayException`.
  Future<PermissaoLocalizacao> pedirPermissao();

  /// Abre as configurações do sistema (permissão ou serviço de localização).
  Future<void> abrirConfiguracoes();
}
