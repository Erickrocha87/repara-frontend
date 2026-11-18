import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/report/data/camera_session.dart';
import 'package:repara/features/report/data/location_service.dart';

import 'fake_camera_session.dart';
import 'fake_gallery_picker.dart';
import 'fake_location_service.dart';

void main() {
  group('FakeLocationService', () {
    test('começa em adquirindo e repassa estados emitidos', () async {
      final fake = FakeLocationService();
      addTearDown(fake.fechar);
      final recebidos = <LocationState>[];
      final sub = fake.observar().listen(recebidos.add);
      addTearDown(sub.cancel);
      await Future<void>.delayed(Duration.zero);

      const pronto = LocationPronto(
        coordenada: Coordenada(latitude: 1, longitude: 2),
        precisaoMetros: 5,
      );
      fake.emitir(pronto);
      await Future<void>.delayed(Duration.zero);

      expect(recebidos.first, isA<LocationAdquirindo>());
      expect(recebidos.last, pronto);
    });

    test('LocationPronto.toString não expõe a coordenada', () {
      const pronto = LocationPronto(
        coordenada: Coordenada(latitude: 1.2345, longitude: 6.789),
        precisaoMetros: 5,
      );
      expect(pronto.toString(), isNot(contains('1.2345')));
    });

    test('ouvintesAtivos conta as assinaturas vivas', () async {
      final fake = FakeLocationService();
      addTearDown(fake.fechar);
      expect(fake.ouvintesAtivos, 0);

      final sub1 = fake.observar().listen((_) {});
      final sub2 = fake.observar().listen((_) {});
      addTearDown(sub2.cancel);
      await Future<void>.delayed(Duration.zero);
      expect(fake.ouvintesAtivos, 2);

      await sub1.cancel();
      expect(fake.ouvintesAtivos, 1);
    });

    test('observar registra o argumento pedirPermissao', () async {
      final fake = FakeLocationService();
      addTearDown(fake.fechar);
      final sub1 = fake.observar().listen((_) {});
      final sub2 = fake.observar(pedirPermissao: false).listen((_) {});
      addTearDown(sub1.cancel);
      addTearDown(sub2.cancel);
      await Future<void>.delayed(Duration.zero);

      expect(fake.pedidosDePermissaoRecebidos, [true, false]);
    });

    test('abrirConfiguracoes é contado', () async {
      final fake = FakeLocationService();
      addTearDown(fake.fechar);
      await fake.abrirConfiguracoes();
      expect(fake.aberturasDeConfiguracoes, 1);
    });
  });

  group('FakeCameraSession', () {
    test('inicializar leva ao estado configurado e liberar reseta', () async {
      final fake = FakeCameraSession();
      addTearDown(fake.fechar);
      expect(fake.estado.value, isA<CameraNaoInicializada>());
      await fake.inicializar();
      expect(fake.estado.value, isA<CameraPronta>());
      await fake.liberar();
      expect(fake.estado.value, isA<CameraNaoInicializada>());
    });

    test('flash só muda para modos disponíveis', () async {
      final fake = FakeCameraSession(
        estadoAposInicializar: const CameraPronta(
          modosFlash: <ModoFlash>[ModoFlash.desligado, ModoFlash.ligado],
        ),
      );
      addTearDown(fake.fechar);
      await fake.inicializar();
      await fake.definirFlash(ModoFlash.automatico);
      expect(fake.flashAtual, ModoFlash.desligado);
      await fake.definirFlash(ModoFlash.ligado);
      expect(fake.flashAtual, ModoFlash.ligado);
    });

    test(
      'sem flash, CameraPronta.modosFlash é vazio e o flash não muda',
      () async {
        final fake = FakeCameraSession();
        addTearDown(fake.fechar);
        await fake.inicializar();
        final estado = fake.estado.value;
        expect(estado, isA<CameraPronta>());
        expect((estado as CameraPronta).modosFlash, isEmpty);
        await fake.definirFlash(ModoFlash.ligado);
        expect(fake.flashAtual, ModoFlash.desligado);
      },
    );

    test('abrirConfiguracoes é contado', () async {
      final fake = FakeCameraSession();
      addTearDown(fake.fechar);
      await fake.abrirConfiguracoes();
      expect(fake.aberturasDeConfiguracoes, 1);
    });

    test('capturar devolve os bytes ou propaga o erro configurado', () async {
      final fake = FakeCameraSession(
        bytesCapturados: Uint8List.fromList(<int>[4, 5]),
      );
      addTearDown(fake.fechar);
      expect(await fake.capturar(), <int>[4, 5]);
      expect(fake.capturas, 1);

      fake.erroNaCaptura = StateError('falha');
      await expectLater(fake.capturar(), throwsStateError);
    });
  });

  group('FakeGalleryPicker', () {
    test('devolve o resultado e null simula cancelamento', () async {
      final fake = FakeGalleryPicker(resultado: Uint8List.fromList(<int>[1]));
      expect(await fake.escolher(), <int>[1]);
      fake.resultado = null;
      expect(await fake.escolher(), isNull);
      expect(fake.aberturas, 2);
    });
  });
}
