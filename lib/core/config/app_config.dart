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
/// - `flutter run` — build de debug: `MOCK_MODE` assume `true` (o padrão
///   `_defaultMockMode` é `!kReleaseMode`) e o cenário assume `success`.
/// - `flutter run --dart-define=MOCK_SCENARIO=empty` — mesmo modo mock, mas
///   com o cenário vazio; outros valores aceitos: `error`, `slow`.
/// - Build de demonstração em release:
///   `flutter build apk --release --dart-define=MOCK_MODE=true`.
/// - `MOCK_MODE=false` (padrão em release) falha de propósito com uma tela de
///   configuração: o backend não existe, então não há fonte de dados, e dados
///   mockados nunca devem ser apresentados como reais.
///
/// Os valores são lidos com `*.fromEnvironment`, ou seja, resolvidos em tempo
/// de compilação; não há como alterá-los em runtime.
final class AppConfig {
  const AppConfig({
    required this.mockMode,
    required this.mockScenario,
    this.mapTileKey,
    this.geocodingKey,
  });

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

  /// Default for [mockModeDefine]: mock data is allowed in debug/profile
  /// builds and rejected in release builds.
  static const bool _defaultMockMode = !kReleaseMode;

  /// Value of `--dart-define=MOCK_MODE` (default: [_defaultMockMode]).
  static const bool mockModeDefine = bool.fromEnvironment(
    'MOCK_MODE',
    defaultValue: _defaultMockMode,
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
    mockMode: mockModeDefine,
    scenarioName: mockScenarioDefine,
    mapTileKey: mapTileKeyDefine,
    geocodingKey: geocodingKeyDefine,
  );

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
      'geocodingKey: ${geocodingKey == null ? 'ausente' : 'definida'})';

  /// Builds a configuration from explicit values (test seam for the parsing
  /// rules used by [fromEnvironment]).
  ///
  /// Throws [AppConfigError] when [scenarioName] is not one of the accepted
  /// scenario names (`success`, `empty`, `error`, `slow`).
  @visibleForTesting
  factory AppConfig.fromDefines({
    required bool mockMode,
    required String scenarioName,
    String mapTileKey = '',
    String geocodingKey = '',
  }) {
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
      mockMode: mockMode,
      mockScenario: scenario,
      mapTileKey: _validarChave(mapTileKey),
      geocodingKey: _validarChave(
        geocodingKey,
        mensagem: geocodingKeyInvalidMessage,
      ),
    );
  }

  /// Message shown when a release build runs without
  /// `--dart-define=MOCK_MODE=true`.
  static const String releaseMockDisabledMessage =
      'Este aplicativo foi compilado em release sem '
      '--dart-define=MOCK_MODE=true. O backend do Repara ainda não existe, '
      'portanto não há fonte de dados para exibir. Para gerar uma build de '
      'demonstração, compile novamente com --dart-define=MOCK_MODE=true. Uma '
      'build de demonstração não deve ser distribuída como produção.';
}
