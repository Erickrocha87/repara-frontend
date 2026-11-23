import 'package:flutter_test/flutter_test.dart';

import 'package:repara/core/config/app_config.dart';

void main() {
  group('AppConfig.fromEnvironment', () {
    test('defaults to mock mode enabled with the success scenario', () {
      final config = AppConfig.fromEnvironment();

      // `flutter test` runs in debug mode, so `!kReleaseMode` is true.
      expect(config.mockMode, isTrue);
      expect(config.mockScenario, MockScenario.success);
    });
  });

  group('MAP_TILE_KEY', () {
    const fake = 'test-key-123';

    AppConfig parse(String chave) => AppConfig.fromDefines(
      mockMode: true,
      scenarioName: 'success',
      mapTileKey: chave,
    );

    test('without the define there is no key (OSM demo)', () {
      // Boolean comparison: a failing matcher must never print a real key
      // when the suite runs with --dart-define=MAP_TILE_KEY=....
      expect(
        AppConfig.fromEnvironment().mapTileKey == null,
        isTrue,
        reason: 'MAP_TILE_KEY must not be defined when running this test',
      );
      expect(
        AppConfig.fromDefines(
              mockMode: true,
              scenarioName: 'success',
            ).mapTileKey ==
            null,
        isTrue,
      );
    });

    test('accepts a key and trims the edges', () {
      expect(parse(fake).mapTileKey, fake);
      expect(parse('  $fake\n').mapTileKey, fake);
    });

    test(
      'rejects whitespace-only, inner spaces and URL-breaking characters',
      () {
        final invalidas = <String>[
          '   ',
          'a b',
          'ab&x=1',
          'ab?x',
          'ab/cd',
          'ab#c',
          'ab%20c',
          'ab=c',
          r'ab\c',
          'chave-ç',
          'k' * 129,
        ];
        for (final chave in invalidas) {
          expect(
            () => parse(chave),
            throwsA(
              isA<AppConfigError>().having(
                (e) => e.message,
                'message',
                contains('MAP_TILE_KEY'),
              ),
            ),
            reason: 'chave inválida "$chave"',
          );
        }
      },
    );

    test('neither the error message nor toString leak the key', () {
      const segredo = 'segredo&123';
      Object? erro;
      try {
        parse(segredo);
      } on AppConfigError catch (e) {
        erro = e;
      }
      expect(erro, isA<AppConfigError>());
      expect(erro.toString(), isNot(contains('segredo')));
      expect((erro! as AppConfigError).message, isNot(contains('segredo')));

      final config = parse(fake);
      expect(config.toString(), isNot(contains(fake)));
      expect(config.toString(), contains('definida'));
      expect(
        const AppConfig(
          mockMode: true,
          mockScenario: MockScenario.success,
        ).toString(),
        contains('ausente'),
      );
    });
  });

  group('GEOCODING_KEY', () {
    const fake = 'test-key-123';
    const outra = 'test-geo-456';

    AppConfig parse({String tiles = '', String geo = ''}) =>
        AppConfig.fromDefines(
          mockMode: true,
          scenarioName: 'success',
          mapTileKey: tiles,
          geocodingKey: geo,
        );

    test('without any key there is no search key (field hidden)', () {
      expect(parse().geocodingKey == null, isTrue);
      expect(parse().chaveDeBusca == null, isTrue);
    });

    test('falls back to MAP_TILE_KEY when GEOCODING_KEY is absent', () {
      expect(parse(tiles: fake).geocodingKey == null, isTrue);
      expect(parse(tiles: fake).chaveDeBusca, fake);
    });

    test('GEOCODING_KEY wins over MAP_TILE_KEY and is trimmed', () {
      final config = parse(tiles: fake, geo: '  $outra\n');
      expect(config.geocodingKey, outra);
      expect(config.chaveDeBusca, outra);
      expect(config.mapTileKey, fake);
    });

    test('rejects invalid keys naming GEOCODING_KEY without echoing it', () {
      for (final chave in [
        '   ',
        'TOKENZ b',
        'TOKENZ&x=1',
        'TOKENZ/cd',
        'TOKENZ${'k' * 129}',
      ]) {
        expect(
          () => parse(geo: chave),
          throwsA(
            isA<AppConfigError>()
                .having((e) => e.message, 'message', contains('GEOCODING_KEY'))
                .having((e) => e.message, 'message', isNot(contains('TOKENZ'))),
          ),
          reason: 'chave inválida "$chave"',
        );
      }
    });

    test('toString never leaks either key', () {
      final texto = parse(tiles: fake, geo: outra).toString();
      expect(texto, isNot(contains(fake)));
      expect(texto, isNot(contains(outra)));
      expect(texto, contains('geocodingKey: definida'));
      expect(parse().toString(), contains('geocodingKey: ausente'));
    });
  });

  group('MOCK_MODE default and API_BASE_URL (AC-1, AC-2)', () {
    AppConfig parse({
      bool? mock,
      String url = '',
      bool release = false,
      String google = '',
    }) => AppConfig.fromDefines(
      mockMode: mock,
      scenarioName: 'success',
      apiBaseUrl: url,
      googleClientId: google,
      release: release,
    );

    test('explicit MOCK_MODE wins over everything', () {
      expect(parse(mock: true, url: 'https://a.b').mockMode, isTrue);
      expect(parse(mock: false, url: 'https://a.b').mockMode, isFalse);
      expect(parse(mock: true, release: true).mockMode, isTrue);
    });

    test('undefined: mock only when URL is empty and not release', () {
      expect(parse().mockMode, isTrue);
      expect(parse(url: 'https://a.b').mockMode, isFalse);
      expect(parse(release: true).mockMode, isFalse);
    });

    test('mock mode ignores API_BASE_URL (even an invalid one)', () {
      final config = parse(mock: true, url: 'ftp://nada');
      expect(config.apiBaseUrl, isNull);
    });

    test('non-mock without URL has no apiBaseUrl (bootstrap shows error)', () {
      final config = parse(mock: false);
      expect(config.mockMode, isFalse);
      expect(config.apiBaseUrl, isNull);
    });

    test('accepts dev http hosts outside release', () {
      expect(
        parse(mock: false, url: 'http://10.0.2.2:8090').apiBaseUrl,
        Uri.parse('http://10.0.2.2:8090'),
      );
      expect(
        parse(mock: false, url: 'http://localhost:8090').apiBaseUrl,
        Uri.parse('http://localhost:8090'),
      );
    });

    test('accepts http for 127.0.0.1 outside release', () {
      expect(
        parse(mock: false, url: 'http://127.0.0.1:8090').apiBaseUrl,
        Uri.parse('http://127.0.0.1:8090'),
      );
    });

    test('rejects http for any other host, even outside release (M2)', () {
      final invalidas = <String>[
        'http://api.exemplo.com.br',
        'http://192.168.0.10:8090',
        'http://10.0.2.3',
        'http://localhost.evil.com',
        'http://127.0.0.2',
      ];
      for (final url in invalidas) {
        expect(
          () => parse(mock: false, url: url),
          throwsA(
            isA<AppConfigError>()
                .having(
                  (e) => e.message,
                  'message',
                  AppConfig.apiBaseUrlInvalidMessage,
                )
                .having((e) => e.message, 'message', isNot(contains(url))),
          ),
          reason: 'http não permitido: "$url"',
        );
      }
    });

    test('rejects http even for dev hosts in release', () {
      for (final url in [
        'http://10.0.2.2:8090',
        'http://localhost:8090',
        'http://127.0.0.1:8090',
      ]) {
        expect(
          () => parse(mock: false, url: url, release: true),
          throwsA(isA<AppConfigError>()),
          reason: url,
        );
      }
    });

    test('normalizes trailing slashes and keeps the path', () {
      expect(
        parse(mock: false, url: 'https://a.b///').apiBaseUrl.toString(),
        'https://a.b',
      );
      expect(
        parse(mock: false, url: ' https://a.b/api/v1/ ').apiBaseUrl.toString(),
        'https://a.b/api/v1',
      );
    });

    test('rejects invalid URLs without echoing the value', () {
      final invalidas = <String>[
        'api.exemplo.com',
        '//host',
        'https://',
        'ftp://a.b',
        'https://user:pw@a.b',
        'https://a.b?x=1',
        'https://a.b?',
        'https://a.b#f',
        'https://a.b/#',
        'file:///tmp',
      ];
      for (final url in invalidas) {
        expect(
          () => parse(mock: false, url: url),
          throwsA(
            isA<AppConfigError>()
                .having((e) => e.message, 'message', contains('API_BASE_URL'))
                .having((e) => e.message, 'message', isNot(contains('pw'))),
          ),
          reason: 'url inválida "$url"',
        );
      }
    });

    test('rejects http in release but accepts https', () {
      expect(
        () => parse(mock: false, url: 'http://a.b', release: true),
        throwsA(isA<AppConfigError>()),
      );
      expect(
        parse(mock: false, url: 'https://a.b', release: true).apiBaseUrl,
        Uri.parse('https://a.b'),
      );
    });

    test('release message names API_BASE_URL with an example command', () {
      expect(
        AppConfig.releaseMockDisabledMessage,
        allOf(
          contains('API_BASE_URL'),
          contains('--dart-define=API_BASE_URL=https://'),
          contains('MOCK_MODE=true'),
        ),
      );
    });

    test('GOOGLE_CLIENT_ID is optional, trimmed and validated', () {
      expect(parse().googleClientId, isNull);
      expect(parse(google: '  abc.apps.x\n').googleClientId, 'abc.apps.x');
      expect(
        () => parse(google: 'a b'),
        throwsA(
          isA<AppConfigError>().having(
            (e) => e.message,
            'message',
            contains('GOOGLE_CLIENT_ID'),
          ),
        ),
      );
    });

    test('toString does not leak the URL', () {
      final texto = parse(
        mock: false,
        url: 'https://segredo.exemplo',
      ).toString();
      expect(texto, isNot(contains('segredo')));
      expect(texto, contains('apiBaseUrl: definida'));
    });
  });

  group('AppConfig.fromDefines', () {
    test('maps every accepted scenario name', () {
      const scenariosByName = <String, MockScenario>{
        'success': MockScenario.success,
        'empty': MockScenario.empty,
        'error': MockScenario.error,
        'slow': MockScenario.slow,
      };
      scenariosByName.forEach((name, scenario) {
        final config = AppConfig.fromDefines(
          mockMode: true,
          scenarioName: name,
        );

        expect(config.mockScenario, scenario, reason: 'scenario "$name"');
        expect(config.mockMode, isTrue);
      });
    });

    test('rejects invalid scenario names with a clear message', () {
      const invalidNames = <String>['bogus', '', 'SUCCESS'];
      for (final name in invalidNames) {
        expect(
          () => AppConfig.fromDefines(mockMode: true, scenarioName: name),
          throwsA(
            isA<AppConfigError>().having(
              (error) => error.message,
              'message',
              allOf(
                contains('MOCK_SCENARIO'),
                contains(name),
                contains('success'),
                contains('empty'),
                contains('error'),
                contains('slow'),
              ),
            ),
          ),
          reason: 'invalid scenario "$name"',
        );
      }
    });
  });
}
