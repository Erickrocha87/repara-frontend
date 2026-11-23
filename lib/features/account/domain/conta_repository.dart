import 'package:repara/core/session/session_manager.dart';
import 'package:repara/features/account/domain/conta_usuario.dart';
import 'package:repara/features/account/domain/google_id_token_gateway.dart';
import 'package:repara/features/account/domain/vinculo_google.dart';

/// Conta do usuário no backend real (fora do `ReparaRepository`).
///
/// Todas as falhas saem como `ReparaFailure`.
abstract interface class ContaRepository {
  /// A conta vinculada à sessão, ou `null` quando a sessão é anônima.
  Future<ContaUsuario?> perfil();

  /// Flag local "sessão vinculada": `true`, `false` ou `null` quando não pôde
  /// ser lido. Não faz chamada de rede; serve para oferecer "Sair" quando a
  /// conta não carregou.
  Future<bool?> vinculadaNoAparelho();

  /// Encerra a sessão (ver `SessionManager.sair`).
  Future<ResultadoSaida> sair();

  /// Vincula a sessão a uma conta Google (ver `SessionManager.vincularGoogle`).
  Future<ResultadoVinculoGoogle> vincularGoogle(GoogleIdTokenGateway gateway);
}
