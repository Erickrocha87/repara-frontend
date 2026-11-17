import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/report/data/foto_temporaria.dart';

void main() {
  late Directory pasta;

  setUp(() {
    pasta = Directory.systemTemp.createTempSync('repara_foto_test');
    addTearDown(() {
      if (pasta.existsSync()) {
        pasta.deleteSync(recursive: true);
      }
    });
  });

  test('arquivo apagável: consumir lê os bytes e apaga o arquivo', () async {
    final arquivo = File('${pasta.path}/foto.jpg')
      ..writeAsBytesSync(<int>[1, 2, 3]);

    final bytes = await FotoTemporaria.arquivo(
      arquivo.path,
      apagarAposLer: true,
    ).consumir();

    expect(bytes, Uint8List.fromList(<int>[1, 2, 3]));
    expect(arquivo.existsSync(), isFalse);
  });

  test('arquivo NÃO apagável (original em desktop): lê e preserva', () async {
    final arquivo = File('${pasta.path}/original.jpg')
      ..writeAsBytesSync(<int>[1, 2, 3]);
    final foto = FotoTemporaria.arquivo(arquivo.path, apagarAposLer: false);

    final bytes = await foto.consumir();
    await foto.apagar();

    expect(bytes, Uint8List.fromList(<int>[1, 2, 3]));
    expect(arquivo.existsSync(), isTrue);
  });

  test(
    'padrão: segue a plataforma e nunca apaga o original em desktop',
    () async {
      final arquivo = File('${pasta.path}/original.jpg')
        ..writeAsBytesSync(<int>[7]);
      // `flutter test` roda no desktop (Windows/macOS/Linux): o padrão é não
      // apagar, senão o arquivo ORIGINAL do usuário se perderia.
      expect(FotoTemporaria.plataformaComCopiaTemporaria, isFalse);

      await FotoTemporaria.arquivo(arquivo.path).consumir();

      expect(arquivo.existsSync(), isTrue);
    },
  );

  test('arquivo: apagar é idempotente (inclusive se já sumiu)', () async {
    final arquivo = File('${pasta.path}/foto.jpg')..writeAsBytesSync(<int>[1]);
    final foto = FotoTemporaria.arquivo(arquivo.path, apagarAposLer: true);

    await foto.apagar();
    await foto.apagar();

    expect(arquivo.existsSync(), isFalse);
  });

  test('apagar um arquivo que nunca existiu não lança', () async {
    final foto = FotoTemporaria.arquivo(
      '${pasta.path}/nao_existe.jpg',
      apagarAposLer: true,
    );

    await foto.apagar();
  });

  test(
    'consumir apaga mesmo quando a leitura falha e repassa o erro',
    () async {
      var apagou = false;
      final foto = FotoTemporaria(
        ler: () async => throw StateError('leitura'),
        apagar: () async => apagou = true,
      );

      await expectLater(foto.consumir(), throwsStateError);
      expect(apagou, isTrue);
    },
  );

  test('falha ao apagar não derruba a leitura', () async {
    final foto = FotoTemporaria(
      ler: () async => Uint8List.fromList(<int>[5]),
      apagar: () async => throw const FileSystemException('x'),
    );

    expect(await foto.consumir(), Uint8List.fromList(<int>[5]));
  });

  test(
    'Error (não Exception) ao apagar também não derruba a leitura',
    () async {
      final foto = FotoTemporaria(
        ler: () async => Uint8List.fromList(<int>[5]),
        apagar: () async => throw UnsupportedError('web'),
      );

      expect(await foto.consumir(), Uint8List.fromList(<int>[5]));
    },
  );

  test('erro ao apagar nunca substitui o erro da leitura', () async {
    final foto = FotoTemporaria(
      ler: () async => throw StateError('erro-da-leitura'),
      apagar: () async => throw ArgumentError('erro-do-apagar'),
    );

    await expectLater(
      foto.consumir(),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          'erro-da-leitura',
        ),
      ),
    );
  });

  test('toString não expõe o caminho', () {
    final foto = FotoTemporaria.arquivo('${pasta.path}/segredo.jpg');

    expect(foto.toString(), isNot(contains('segredo')));
    expect(foto.toString(), isNot(contains(pasta.path)));
  });
}
