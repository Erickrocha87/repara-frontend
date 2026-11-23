import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:repara/core/api/api_client.dart';
import 'package:repara/core/api/api_config.dart';
import 'package:repara/core/config/app_config_providers.dart';

/// Cliente `package:http` único do app. Fecha ao descartar o provider.
/// Os testes o sobrescrevem com `MockClient` (`package:http/testing.dart`).
final httpClientProvider = Provider<http.Client>((ref) {
  final cliente = http.Client();
  ref.onDispose(cliente.close);
  return cliente;
});

/// Cliente da API. Só existe fora do modo mock (`API_BASE_URL` definida); sem
/// ela é erro de programação (o bootstrap já recusa a configuração).
final apiClientProvider = Provider<ApiClient>((ref) {
  final base = ref.watch(appConfigProvider).apiBaseUrl;
  if (base == null) {
    throw StateError('apiClientProvider usado sem API_BASE_URL (modo mock).');
  }
  return ApiClient(
    client: ref.watch(httpClientProvider),
    config: ApiConfig(baseUrl: base),
  );
});
