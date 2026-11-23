import 'package:repara/core/api/api_client.dart';
import 'package:repara/core/api/falha_de_api.dart';
import 'package:repara/core/session/authenticated_client.dart';
import 'package:repara/core/session/session_manager.dart';
import 'package:repara/features/account/domain/conta_repository.dart';
import 'package:repara/features/account/domain/conta_usuario.dart';
import 'package:repara/features/account/domain/google_id_token_gateway.dart';
import 'package:repara/features/account/domain/vinculo_google.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';

const String kRotaMe = '/me';

/// [ContaRepository] sobre `GET /me` e `POST /session/logout`.
///
/// Nada de `nome`, `email` ou do corpo chega a logs, falhas ou `toString`.
final class HttpContaRepository implements ContaRepository {
  HttpContaRepository({required this._cliente, required this._sessao});

  final AuthenticatedClient _cliente;
  final SessionManager _sessao;

  // Logo depois de um vínculo concluído o primeiro `perfil()` pergunta ao
  // servidor mesmo que a flag local diga "anônima" (gravação que falhou).
  bool _confirmarNoServidor = false;

  @override
  Future<ContaUsuario?> perfil() async {
    // Flag local "vinculada" falso: não há o que perguntar ao servidor, salvo
    // logo após um vínculo. Store ilegível (`null`): pergunta; 403 responde
    // "anônima".
    final confirmar = _confirmarNoServidor;
    if (await _sessao.vinculada() == false && !confirmar) return null;
    _confirmarNoServidor = false;
    final RespostaApi resposta;
    try {
      resposta = await _cliente.get(kRotaMe, contexto: ContextoFalha.conta);
    } on ReparaFailure catch (falha) {
      if (falha.ehAcessoNegado) return null;
      rethrow;
    }
    return _analisar(resposta.json);
  }

  @override
  Future<bool?> vinculadaNoAparelho() => _sessao.vinculada();

  @override
  Future<ResultadoSaida> sair() => _sessao.sair();

  @override
  Future<ResultadoVinculoGoogle> vincularGoogle(
    GoogleIdTokenGateway gateway,
  ) async {
    final resultado = await _sessao.vincularGoogle(gateway);
    if (resultado is VinculoGoogleConcluido) _confirmarNoServidor = true;
    return resultado;
  }

  ContaUsuario _analisar(Object? json) {
    if (json is! Map<String, Object?>) throw kFalhaRespostaInvalida;
    final nome = json['nome'];
    final email = json['email'];
    final criadoEm = json['criadoEm'];
    if (nome is! String || email is! String || email.isEmpty) {
      throw kFalhaRespostaInvalida;
    }
    final data = criadoEm is String ? DateTime.tryParse(criadoEm) : null;
    if (data == null) throw kFalhaRespostaInvalida;
    return ContaUsuario(nome: nome, email: email, criadoEm: data.toUtc());
  }

  @override
  String toString() => 'HttpContaRepository(...)';
}
