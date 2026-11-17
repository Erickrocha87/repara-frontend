import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/data/camera_plugin_session.dart';
import 'package:repara/features/report/data/geolocator_location_service.dart';
import 'package:repara/features/report/data/image_picker_gallery.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// `encerrar` é assíncrono (espera um frame antes de soltar a câmera e só
  /// então descarta o notifier); a sessão sem câmera aberta termina em seguida.
  Future<void> aguardarEncerramento() async {
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
  }

  group('providers de hardware de produção', () {
    test('resolvem sem override e sem tocar nos plugins', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final camera = container.listen(cameraSessionProvider, (_, _) {});
      addTearDown(camera.close);

      expect(
        container.read(locationServiceProvider),
        isA<GeolocatorLocationService>(),
      );
      expect(camera.read(), isA<CameraPluginSession>());
      expect(container.read(galleryPickerProvider), isA<ImagePickerGallery>());
    });

    test('sair da tela (sem ouvintes) encerra a sessão de câmera, mesmo com '
        'o container vivo', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final ouvinte = container.listen(cameraSessionProvider, (_, _) {});
      final sessao = ouvinte.read();
      // Enquanto a tela observa, a sessão segue de pé.
      await container.pump();
      await aguardarEncerramento();
      sessao.estado.addListener(() {});

      ouvinte.close();
      await container.pump();
      await aguardarEncerramento();

      expect(
        () => sessao.estado.addListener(() {}),
        throwsA(isA<FlutterError>()),
      );
    });

    test('com ouvinte ativo a sessão não é descartada', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final ouvinte = container.listen(cameraSessionProvider, (_, _) {});
      addTearDown(ouvinte.close);
      final sessao = ouvinte.read();

      await container.pump();
      await aguardarEncerramento();

      // Não lança: o notifier continua vivo.
      sessao.estado.addListener(() {});
      expect(ouvinte.read(), same(sessao));
    });

    test('descartar o container também encerra a sessão de câmera', () async {
      final container = ProviderContainer();
      final sessao = container.listen(cameraSessionProvider, (_, _) {}).read();

      container.dispose();
      await aguardarEncerramento();

      expect(
        () => sessao.estado.addListener(() {}),
        throwsA(isA<FlutterError>()),
      );
    });
  });
}
