import 'package:repara/core/api/falha_de_api.dart';

/// Tamanho máximo aceito do access token (JWT), em caracteres.
const int kAccessTokenMaxCaracteres = 4096;

/// Tamanho máximo aceito do refresh token. O backend o emite com 43 caracteres
/// (32 bytes em base64url) e aceita até 256 em `POST /session/refresh`.
const int kRefreshTokenMaxCaracteres = 256;

/// base64url e o ponto que separa os segmentos de um JWT.
final RegExp _formatoAccess = RegExp(r'^[A-Za-z0-9_.-]+$');

/// base64url sem preenchimento.
final RegExp _formatoRefresh = RegExp(r'^[A-Za-z0-9_-]+$');

/// Data-hora ISO 8601 que traz o fuso (`Z` ou deslocamento). Sem fuso o
/// `DateTime.tryParse` assumiria o horário local do aparelho.
final RegExp _formatoDataComFuso = RegExp(
  r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(?::\d{2}(?:\.\d+)?)?(?:Z|[+-]\d{2}:?\d{2})$',
  caseSensitive: false,
);

/// Tokens devolvidos por `POST /session/anonymous` e `POST /session/refresh`
/// (BC, "Authentication"): mesma forma nas duas rotas.
///
/// `toString` não expõe nenhum valor (AC-13).
final class SessaoTokens {
  const SessaoTokens({
    required this.accessToken,
    required this.accessExpiraEm,
    required this.refreshToken,
  });

  /// Valida o JSON de sucesso. Falta de campo, tipo errado, tamanho ou
  /// caracteres fora do formato dos tokens, ou data sem fuso/ilegível viram
  /// [kFalhaRespostaInvalida]; nunca uma exceção de parse.
  factory SessaoTokens.deJson(Object? json) {
    if (json is! Map<String, Object?>) throw kFalhaRespostaInvalida;
    final access = json['accessToken'];
    final refresh = json['refreshToken'];
    final expira = json['accessTokenExpiraEm'];
    if (access is! String ||
        access.isEmpty ||
        access.length > kAccessTokenMaxCaracteres ||
        !_formatoAccess.hasMatch(access)) {
      throw kFalhaRespostaInvalida;
    }
    if (refresh is! String ||
        refresh.isEmpty ||
        refresh.length > kRefreshTokenMaxCaracteres ||
        !_formatoRefresh.hasMatch(refresh)) {
      throw kFalhaRespostaInvalida;
    }
    if (expira is! String || !_formatoDataComFuso.hasMatch(expira)) {
      throw kFalhaRespostaInvalida;
    }
    final data = DateTime.tryParse(expira);
    if (data == null) throw kFalhaRespostaInvalida;
    return SessaoTokens(
      accessToken: access,
      accessExpiraEm: data.toUtc(),
      refreshToken: refresh,
    );
  }

  final String accessToken;
  final DateTime accessExpiraEm;
  final String refreshToken;

  @override
  String toString() => 'SessaoTokens(...)';
}
