import 'package:flutter/foundation.dart' show kReleaseMode, visibleForTesting;
import 'package:repara/features/demands/data/mock/mock_scenario.dart';

// MockScenario foi movido para lib/features/demands/data/mock/mock_scenario.dart.
// Re-exportado aqui para não quebrar imports existentes (ex: testes da Fase 0).
export 'package:repara/features/demands/data/mock/mock_scenario.dart'
    show MockScenario;

/// Raised when compile-time configuration (`--dart-define`) is invalid.
///
/// Carries a pt-BR message safe for direct display on the configuration error
/// screen. Callers must not swallow it silently or log its raw contents.
final class AppConfigError implements Exception {
  const AppConfigError(this.message);

  /// Human-readable pt-BR description naming the offending value and the
  /// accepted ones.
  final String message;

  @override
  String toString() => 'AppConfigError: $message';
}

/// Compile-time application configuration, read via `--dart-define`.
///
/// Como usar:
///
/// - `flutter run` — build de debug sem `API_BASE_URL`: `MOCK_MODE` assume
///   `true` (padrão: `!kReleaseMode && API_BASE_URL` vazio) e o cenário
///   assume `success`. `MOCK_MODE` definido explicitamente sempre prevalece.
/// - `flutter run --dart-define=MOCK_MODE=false
///   --dart-define=API_BASE_URL=http://10.0.2.2:8090` — backend local no
///   emulador Android (http só fora de release).
/// - `flutter run --dart-define=MOCK_SCENARIO=empty` — mesmo modo mock, mas
///   com o cenário vazio; outros valores aceitos: `error`, `slow`.
/// - Build de demonstração em release:
///   `flutter build apk --release --dart-define=MOCK_MODE=true`.
/// - Sem mock e sem `API_BASE_URL` (padrão em release) falha de propósito com
///   uma tela de configuração: dados mockados nunca devem ser apresentados
///   como reais.
///
/// Os valores são lidos com `*.fromEnvironment`, ou seja, resolvidos em tempo
/// de compilação; não há como alterá-los em runtime.
final class AppConfig {
  const AppConfig({
    required this.mockMode,
    required this.mockScenario,
    this.mapTileKey,
    this.geocodingKey,
    this.apiBaseUrl,
    this.googleClientId,
  });

  /// Base do backend (`API_BASE_URL`) já validada e sem barra final, ou `null`
  /// (modo mock ou ausente). Nunca entra em [toString].
  final Uri? apiBaseUrl;

  /// Client id Web do Google (`GOOGLE_CLIENT_ID`, público, usado como
  /// `serverClientId`), ou `null` (botão Google desabilitado).
  final String? googleClientId;

  /// Chave própria da busca de endereços (`GEOCODING_KEY`, geocodificação do
  /// MapTiler), ou `null`. Recomendada separada da dos tiles (cota e rotação
  /// independentes). Mesma regra de segredo de [mapTileKey]: nunca em
  /// [toString], logs ou erros.
  final String? geocodingKey;

  /// Chave usada pela busca: [geocodingKey] ou, na falta dela, [mapTileKey].
  /// `null` = sem busca (o campo não aparece no mapa).
  String? get chaveDeBusca => geocodingKey ?? mapTileKey;

  /// Chave do provedor de tiles (`MAP_TILE_KEY`, MapTiler), ou `null` para o
  /// OSM de demonstração. É pública no binário (restringir por app e cota no
  /// painel do provedor) e NUNCA entra em [toString], logs ou mensagens de erro.
  final String? mapTileKey;

  /// Whether the app runs on mock data. Release builds (demo builds) must
  /// opt in explicitly with `--dart-define=MOCK_MODE=true`; otherwise the
  /// bootstrap shows a configuration error instead of the app.
  final bool mockMode;

  /// Mock scenario selected at compile time.
  final MockScenario mockScenario;

  /// Whether `--dart-define=MOCK_MODE` was given explicitly.
  static const bool mockModeDefined = bool.hasEnvironment('MOCK_MODE');

  /// Value of `--dart-define=MOCK_MODE`; only meaningful when
  /// [mockModeDefined] is true.
  static const bool mockModeDefine = bool.fromEnvironment('MOCK_MODE');

  /// Value of `--dart-define=API_BASE_URL` (default: empty).
  static const String apiBaseUrlDefine = String.fromEnvironment('API_BASE_URL');

  /// Value of `--dart-define=GOOGLE_CLIENT_ID` (default: empty).
  static const String googleClientIdDefine = String.fromEnvironment(
    'GOOGLE_CLIENT_ID',
  );

  /// Value of `--dart-define=MOCK_SCENARIO` (default: `'success'`).
  static const String mockScenarioDefine = String.fromEnvironment(
    'MOCK_SCENARIO',
    defaultValue: 'success',
  );

  /// Value of `--dart-define=MAP_TILE_KEY` (default: empty = OSM demo tiles).
  static const String mapTileKeyDefine = String.fromEnvironment('MAP_TILE_KEY');

  /// Value of `--dart-define=GEOCODING_KEY` (default: empty = usa
  /// `MAP_TILE_KEY`, se houver).
  static const String geocodingKeyDefine = String.fromEnvironment(
    'GEOCODING_KEY',
  );

  /// Builds the configuration from the compiled-in `--dart-define` values.
  factory AppConfig.fromEnvironment() => AppConfig.fromDefines(
    mockMode: mockModeDefined ? mockModeDefine : null,
    scenarioName: mockScenarioDefine,
    mapTileKey: mapTileKeyDefine,
    geocodingKey: geocodingKeyDefine,
    apiBaseUrl: apiBaseUrlDefine,
    googleClientId: googleClientIdDefine,
  );

  /// Mensagem de `API_BASE_URL` inválida (sem o valor recebido: pode conter
  /// credenciais).
  static const String apiBaseUrlInvalidMessage =
      'Valor inválido para API_BASE_URL: use uma URL http ou https com host, '
      'sem usuário, query nem fragmento (ex.: https://api.exemplo.com.br). '
      'Em release só https é aceito; http só vale fora de release e apenas '
      'para 10.0.2.2, localhost ou 127.0.0.1.';

  /// Hosts em que `http` (sem TLS) é tolerado, e só fora de release: emulador
  /// Android e máquina local de desenvolvimento.
  static const Set<String> _hostsHttpDeDesenvolvimento = {
    '10.0.2.2',
    'localhost',
    '127.0.0.1',
  };

  /// Mensagem de `GOOGLE_CLIENT_ID` inválido (sem o valor recebido).
  static const String googleClientIdInvalidMessage =
      'Valor inválido para GOOGLE_CLIENT_ID: não pode conter espaços nem '
      'passar de 256 caracteres.';

  /// Valida e normaliza `API_BASE_URL`: vazio vira `null`; esquema http/https,
  /// host, sem userinfo, query ou fragmento; `http` só fora de release e só
  /// para 10.0.2.2, localhost ou 127.0.0.1; barras finais removidas.
  static Uri? _validarApiBaseUrl(String bruta, {required bool release}) {
    final texto = bruta.trim();
    if (texto.isEmpty) return null;
    final uri = Uri.tryParse(texto);
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.scheme == 'http' &&
            (release || !_hostsHttpDeDesenvolvimento.contains(uri.host)))) {
      throw const AppConfigError(apiBaseUrlInvalidMessage);
    }
    return uri.replace(path: uri.path.replaceFirst(RegExp(r'/+$'), ''));
  }

  static String? _validarGoogleClientId(String bruta) {
    final texto = bruta.trim();
    if (texto.isEmpty) return null;
    if (texto.length > 256 || RegExp(r'\s').hasMatch(texto)) {
      throw const AppConfigError(googleClientIdInvalidMessage);
    }
    return texto;
  }

  /// Mensagem de chave de busca inválida (sem o valor recebido).
  static const String geocodingKeyInvalidMessage =
      'Valor inválido para GEOCODING_KEY: a chave não pode conter espaços nem '
      'os caracteres & ? / # % = e deve ter no máximo 128 caracteres. Remova '
      'a definição para usar MAP_TILE_KEY ou ficar sem a busca de endereços.';

  /// Mensagem de chave inválida. Não inclui o valor recebido (é um segredo).
  static const String mapTileKeyInvalidMessage =
      'Valor inválido para MAP_TILE_KEY: a chave não pode conter espaços nem '
      'os caracteres & ? / # % = e deve ter no máximo 128 caracteres. Remova '
      'a definição para usar os tiles de demonstração.';

  static final RegExp _caracteresProibidosNaChave = RegExp(
    r'[\s&?/#%=\\]|[^\x21-\x7E]',
  );

  /// Normaliza `MAP_TILE_KEY`: ausente (vazio) vira `null`; só espaços, espaços
  /// internos ou caracteres que mudariam a URL são rejeitados com
  /// [AppConfigError] sem ecoar o valor. Espaços nas pontas são removidos.
  static String? _validarChave(
    String bruta, {
    String mensagem = mapTileKeyInvalidMessage,
  }) {
    if (bruta.isEmpty) return null;
    final chave = bruta.trim();
    if (chave.isEmpty ||
        chave.length > 128 ||
        _caracteresProibidosNaChave.hasMatch(chave)) {
      throw AppConfigError(mensagem);
    }
    return chave;
  }

  /// Nunca inclui [mapTileKey] nem [geocodingKey]: só informa se há chave.
  @override
  String toString() =>
      'AppConfig(mockMode: $mockMode, mockScenario: ${mockScenario.name}, '
      'mapTileKey: ${mapTileKey == null ? 'ausente' : 'definida'}, '
      'geocodingKey: ${geocodingKey == null ? 'ausente' : 'definida'}, '
      'apiBaseUrl: ${apiBaseUrl == null ? 'ausente' : 'definida'}, '
      'googleClientId: ${googleClientId == null ? 'ausente' : 'definido'})';

  /// Builds a configuration from explicit values (test seam for the parsing
  /// rules used by [fromEnvironment]).
  ///
  /// Throws [AppConfigError] when [scenarioName] is not one of the accepted
  /// scenario names (`success`, `empty`, `error`, `slow`).
  ///
  /// [mockMode] `null` means "not defined": mock when [apiBaseUrl] is empty
  /// and the build is not release. [release] defaults to [kReleaseMode].
  /// [apiBaseUrl] is validated only outside mock mode (it is ignored in mock
  /// mode).
  @visibleForTesting
  factory AppConfig.fromDefines({
    required String scenarioName,
    bool? mockMode,
    String mapTileKey = '',
    String geocodingKey = '',
    String apiBaseUrl = '',
    String googleClientId = '',
    bool release = kReleaseMode,
  }) {
    final mock = mockMode ?? (!release && apiBaseUrl.trim().isEmpty);
    final scenario = switch (scenarioName) {
      'success' => MockScenario.success,
      'empty' => MockScenario.empty,
      'error' => MockScenario.error,
      'slow' => MockScenario.slow,
      _ => throw AppConfigError(
        'Valor inválido para MOCK_SCENARIO: "$scenarioName". '
        'Valores aceitos: success, empty, error, slow (padrão: success).',
      ),
    };
    return AppConfig(
      mockMode: mock,
      mockScenario: scenario,
      mapTileKey: _validarChave(mapTileKey),
      geocodingKey: _validarChave(
        geocodingKey,
        mensagem: geocodingKeyInvalidMessage,
      ),
      apiBaseUrl: mock
          ? null
          : _validarApiBaseUrl(apiBaseUrl, release: release),
      googleClientId: _validarGoogleClientId(googleClientId),
    );
  }

  /// Message shown when the app is not in mock mode and has no
  /// `API_BASE_URL` (e.g. a release build without defines).
  static const String releaseMockDisabledMessage =
      'Este aplicativo foi compilado sem --dart-define=API_BASE_URL e sem '
      '--dart-define=MOCK_MODE=true, portanto não há fonte de dados. Para '
      'usar o backend, compile novamente com '
      '--dart-define=API_BASE_URL=https://api.exemplo.com.br (em release só '
      'https é aceito). Para gerar uma build de demonstração, use '
      '--dart-define=MOCK_MODE=true; ela não deve ser distribuída como '
      'produção.';
}
