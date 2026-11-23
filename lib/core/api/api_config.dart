/// Base e limites de tempo do cliente HTTP.
///
/// A base vem de `AppConfig.apiBaseUrl` (já validada: http/https, sem userinfo,
/// query nem fragmento, sem barra final). Nada aqui entra em `toString`: a
/// base pode conter um host interno e nunca deve parar em log ou em erro.
final class ApiConfig {
  const ApiConfig({
    required this.baseUrl,
    this.timeoutLeitura = kTimeoutLeitura,
    this.timeoutEnvio = kTimeoutEnvio,
  });

  /// Limite de leitura e de sessão: 15 s (spec, "Timeouts e novas tentativas").
  static const Duration kTimeoutLeitura = Duration(seconds: 15);

  /// Limite de upload multipart: 90 s.
  static const Duration kTimeoutEnvio = Duration(seconds: 90);

  final Uri baseUrl;
  final Duration timeoutLeitura;
  final Duration timeoutEnvio;

  /// Monta a URI de [path] sob [baseUrl].
  ///
  /// A junção nunca gera `//`: barras repetidas no fim da base e no início ou
  /// no meio de [path] são colapsadas. [query] aceita valores [Iterable] para
  /// parâmetros repetidos (`?a=1&a=2`); os demais valores viram texto com
  /// `toString`. Chaves e valores são codificados pelo próprio [Uri].
  Uri resolver(String path, {Map<String, Object>? query}) {
    final juntado = '${baseUrl.path}/$path'.replaceAll(RegExp('/{2,}'), '/');
    final caminho = juntado.startsWith('/') ? juntado : '/$juntado';
    final todos = <String, List<String>>{};
    if (query != null) {
      for (final entrada in query.entries) {
        final valor = entrada.value;
        todos[entrada.key] = valor is Iterable<Object>
            ? [for (final item in valor) item.toString()]
            : [valor.toString()];
      }
    }
    return baseUrl.replace(
      path: caminho,
      queryParameters: todos.isEmpty ? null : todos,
    );
  }

  @override
  String toString() => 'ApiConfig(...)';
}
