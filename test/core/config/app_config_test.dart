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
