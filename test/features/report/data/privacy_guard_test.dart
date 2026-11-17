import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guarda de privacidade (R-3, AC-11): os adaptadores de hardware não podem
/// logar nada. Qualquer saída de log poderia carregar coordenadas, precisão,
/// bytes ou caminhos de arquivo.
///
/// Os arquivos vêm de um glob em `lib/features/report/data/` (mais
/// `report_providers.dart`): um arquivo novo nessa pasta já entra na guarda.
void main() {
  const pastaData = 'lib/features/report/data';
  const providers = 'lib/features/report/application/report_providers.dart';

  final arquivos = <File>[
    ...Directory(pastaData)
        .listSync()
        .whereType<File>()
        .where((arquivo) => arquivo.path.endsWith('.dart')),
    File(providers),
  ]..sort((a, b) => a.path.compareTo(b.path));

  final proibidos = <RegExp>[
    RegExp(r'\bprint\s*\('),
    RegExp(r'\bdebugPrint\s*\('),
    RegExp(r'\bdebugPrintStack\s*\('),
    RegExp(r'\bdeveloper\.log\b'),
    RegExp(r'dart:developer'),
    RegExp(r'\bFlutterError\.reportError\b'),
    RegExp(r'foregroundNotificationConfig'),
    RegExp(r'\bAndroidSettings\b'),
    RegExp(r'requestAlwaysPermission|ACCESS_BACKGROUND_LOCATION'),
  ];

  /// Código sem comentários de bloco (`/* */`) nem de linha (`//`, `///`).
  String semComentarios(File arquivo) {
    final semBlocos = arquivo.readAsStringSync().replaceAll(
      RegExp(r'/\*[\s\S]*?\*/'),
      '',
    );
    return semBlocos
        .split('\n')
        .where((linha) => !linha.trimLeft().startsWith('//'))
        .join('\n');
  }

  test('a guarda enxerga todos os adaptadores esperados', () {
    final nomes = arquivos.map((a) => a.uri.pathSegments.last).toSet();

    expect(
      nomes,
      containsAll(<String>{
        'geolocator_gateway.dart',
        'geolocator_location_service.dart',
        'camera_gateway.dart',
        'camera_plugin_session.dart',
        'image_picker_gateway.dart',
        'image_picker_gallery.dart',
        'foto_temporaria.dart',
        'report_providers.dart',
      }),
    );
  });

  test('o removedor de comentários tira bloco e linha', () {
    final temporario = File('${Directory.systemTemp.path}/guarda_teste.dart')
      ..writeAsStringSync('/* print(x) */\n// debugPrint(y)\nfinal a = 1;\n');
    addTearDown(temporario.deleteSync);

    final codigo = semComentarios(temporario);

    expect(codigo, isNot(contains('print')));
    expect(codigo, contains('final a = 1;'));
  });

  for (final arquivo in arquivos) {
    final nome = arquivo.uri.pathSegments.last;
    test('$nome não loga nem usa APIs de segundo plano', () {
      final codigo = semComentarios(arquivo);

      for (final padrao in proibidos) {
        expect(
          padrao.hasMatch(codigo),
          isFalse,
          reason: '$nome contém ${padrao.pattern}',
        );
      }
    });
  }

  test('CameraController( é criado num só lugar (sempre com enableAudio '
      'injetado pelo gateway)', () {
    final todos = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((arquivo) => arquivo.path.endsWith('.dart'));
    final ocorrencias = <String, int>{
      for (final arquivo in todos)
        arquivo.path.replaceAll(r'\', '/'): RegExp(r'\bCameraController\(')
            .allMatches(semComentarios(arquivo))
            .length,
    }..removeWhere((_, quantidade) => quantidade == 0);

    expect(ocorrencias, {'lib/features/report/data/camera_gateway.dart': 1});
  });
}
