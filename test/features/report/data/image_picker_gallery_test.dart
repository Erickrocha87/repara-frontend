import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mocktail/mocktail.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/report/data/image_picker_gallery.dart';
import 'package:repara/features/report/data/image_picker_gateway.dart';

import '../../../helpers/fakes/fake_camera_gateway.dart';
import '../../../helpers/fakes/fake_image_picker_gateway.dart';

class _MockImagePicker extends Mock implements ImagePicker {}

void main() {
  group('ImagePickerGallery', () {
    late FakeImagePickerGateway gateway;
    late ImagePickerGallery galeria;

    setUp(() {
      gateway = FakeImagePickerGateway();
      galeria = ImagePickerGallery(gateway: gateway);
    });

    test('cancelar devolve null', () async {
      gateway.foto = null;

      expect(await galeria.escolher(), isNull);
      expect(gateway.chamadas, 1);
    });

    test('devolve os bytes e apaga o temporário', () async {
      final foto = FakeFotoTemporaria();
      gateway.foto = foto.foto;

      final bytes = await galeria.escolher();

      expect(bytes, foto.bytes);
      expect(foto.apagamentos, 1);
    });

    test('erro do plugin vira capturaFalhou sem expor a mensagem', () async {
      gateway.erro = PlatformException(
        code: 'photo_access_denied',
        message: 'caminho /storage/segredo',
      );

      final erro = await _capturarErro(galeria.escolher());

      expect(erro, isA<ReparaFailure>());
      expect(erro.toString(), contains('capturaFalhou'));
      expect(erro.toString(), isNot(contains('segredo')));
      expect(erro.toString(), isNot(contains('photo_access_denied')));
    });

    test('Error (não Exception), ex.: UnsupportedError na web, vira '
        'capturaFalhou sem texto cru', () async {
      gateway.erro = UnsupportedError('Platform._operatingSystem /segredo');

      final erro = await _capturarErro(galeria.escolher());

      expect(erro, isA<ReparaFailure>());
      expect(erro.toString(), isNot(contains('segredo')));
      expect(erro.toString(), isNot(contains('Unsupported')));
    });

    test('falha de leitura apaga o temporário e vira capturaFalhou', () async {
      final foto = FakeFotoTemporaria(erroNaLeitura: Exception('x'));
      gateway.foto = foto.foto;

      final erro = await _capturarErro(galeria.escolher());

      expect(erro, isA<ReparaFailure>());
      expect(foto.apagamentos, 1);
    });
  });

  group('PluginImagePickerGateway', () {
    late _MockImagePicker picker;
    late Directory pasta;

    setUp(() {
      picker = _MockImagePicker();
      pasta = Directory.systemTemp.createTempSync('repara_galeria_test');
      addTearDown(() => pasta.deleteSync(recursive: true));
    });

    Future<XFile?> pick() => picker.pickImage(
      source: ImageSource.gallery,
      requestFullMetadata: false,
      maxWidth: 2560,
      maxHeight: 2560,
      imageQuality: 85,
    );

    test('abre a galeria sem pedir metadados completos e reduz a foto para '
        '2560 px e qualidade 85 (AC-18)', () async {
      when(pick).thenAnswer((_) async => null);

      final foto = await PluginImagePickerGateway(picker: picker)
          .escolherDaGaleria();

      expect(foto, isNull);
      // `pick` fixa os valores literais do contrato: com outros parâmetros o
      // `verify` falha.
      verify(pick).called(1);
      verifyNever(() => picker.pickImage(source: ImageSource.camera));
    });

    test(
      'Android/iOS (cópia em cache): apaga o arquivo depois de ler',
      () async {
        final arquivo = File('${pasta.path}/escolhida.jpg')
          ..writeAsBytesSync(<int>[4, 5]);
        when(pick).thenAnswer((_) async => XFile(arquivo.path));

        final foto = await PluginImagePickerGateway(
          picker: picker,
          apagarAposLer: true,
        ).escolherDaGaleria();
        final bytes = await foto!.consumir();

        expect(bytes, Uint8List.fromList(<int>[4, 5]));
        expect(arquivo.existsSync(), isFalse);
      },
    );

    test('desktop (arquivo original do usuário): lê e NÃO apaga', () async {
      final arquivo = File('${pasta.path}/original.jpg')
        ..writeAsBytesSync(<int>[4, 5]);
      when(pick).thenAnswer((_) async => XFile(arquivo.path));

      final foto = await PluginImagePickerGateway(
        picker: picker,
        apagarAposLer: false,
      ).escolherDaGaleria();
      final bytes = await foto!.consumir();

      expect(bytes, Uint8List.fromList(<int>[4, 5]));
      expect(arquivo.existsSync(), isTrue);
    });

    test(
      'padrão do gateway no desktop de teste: não apaga o original',
      () async {
        final arquivo = File('${pasta.path}/original.jpg')
          ..writeAsBytesSync(<int>[4, 5]);
        when(pick).thenAnswer((_) async => XFile(arquivo.path));

        final foto = await PluginImagePickerGateway(picker: picker)
            .escolherDaGaleria();
        await foto!.consumir();

        expect(arquivo.existsSync(), isTrue);
      },
    );
  });
}

Future<Object> _capturarErro<T>(Future<T> futuro) async {
  try {
    await futuro;
  } on Object catch (erro) {
    return erro;
  }
  fail('era esperado um erro');
}
