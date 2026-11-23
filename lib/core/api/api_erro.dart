import 'dart:convert';

/// Erro HTTP já interpretado, sem texto do servidor.
///
/// O envelope `StandardError` do backend traz `statusCode`, `message`,
/// `response`, `internalCode` e `description`. O cliente decide só pelo
/// [status] HTTP e pelo [internalCode]: `message`, `description` e `response`
/// são descartados (podem conter texto do servidor e nunca são exibidos).
/// O parse é tolerante: corpo ausente, vazio, não JSON, não objeto ou com
/// campos de tipo errado resulta em [internalCode] nulo.
final class ApiErro {
  const ApiErro({required this.status, this.internalCode, this.retryAfter});

  /// Interpreta uma resposta de erro. [status] é o status HTTP real.
  factory ApiErro.analisar({
    required int status,
    String? corpo,
    String? retryAfter,
  }) {
    return ApiErro(
      status: status,
      internalCode: _extrairCodigo(corpo),
      retryAfter: _extrairEspera(retryAfter),
    );
  }

  /// Status HTTP da resposta.
  final int status;

  /// Código estável do catálogo do backend, quando o envelope é válido.
  final String? internalCode;

  /// Espera pedida pelo servidor (`Retry-After` em segundos inteiros).
  final Duration? retryAfter;

  /// Teto defensivo para um `Retry-After` absurdo (1 hora).
  static const Duration esperaMaxima = Duration(hours: 1);

  static final RegExp _formatoCodigo = RegExp(r'^[A-Z][A-Z0-9_]{0,63}$');

  static String? _extrairCodigo(String? corpo) {
    if (corpo == null || corpo.isEmpty) return null;
    final Object? json;
    try {
      json = jsonDecode(corpo);
    } on FormatException {
      return null;
    }
    if (json is! Map<String, Object?>) return null;
    final codigo = json['internalCode'];
    if (codigo is! String || !_formatoCodigo.hasMatch(codigo)) return null;
    return codigo;
  }

  static Duration? _extrairEspera(String? valor) {
    if (valor == null) return null;
    final segundos = int.tryParse(valor.trim());
    if (segundos == null || segundos < 1) return null;
    final espera = Duration(seconds: segundos);
    return espera > esperaMaxima ? esperaMaxima : espera;
  }

  @override
  String toString() =>
      'ApiErro(status: $status, internalCode: $internalCode, '
      'retryAfter: ${retryAfter?.inSeconds}s)';
}
