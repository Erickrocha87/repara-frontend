import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:repara/features/report/data/geolocator_gateway.dart';

void main() {
  group('configuracaoDePosicao', () {
    test('usa precisão alta', () {
      expect(
        PluginGeolocatorGateway.configuracaoDePosicao().accuracy,
        LocationAccuracy.high,
      );
    });

    test('filtra por distância (10 m) para não emitir sem movimento', () {
      final configuracao = PluginGeolocatorGateway.configuracaoDePosicao();

      expect(configuracao.distanceFilter, 10);
      expect(
        configuracao.distanceFilter,
        PluginGeolocatorGateway.filtroDeDistanciaMetros,
      );
    });

    test('não tem configuração de plataforma (sem notificação em primeiro '
        'plano, sem serviço de localização em segundo plano)', () {
      final configuracao = PluginGeolocatorGateway.configuracaoDePosicao();

      expect(configuracao, isNot(isA<AndroidSettings>()));
      expect(configuracao, isNot(isA<AppleSettings>()));
    });
  });

  group('traduzirPermissao', () {
    test('mapeia todos os valores do plugin', () {
      expect(
        PluginGeolocatorGateway.traduzirPermissao(LocationPermission.denied),
        PermissaoLocalizacao.negada,
      );
      expect(
        PluginGeolocatorGateway.traduzirPermissao(
          LocationPermission.unableToDetermine,
        ),
        PermissaoLocalizacao.negada,
      );
      expect(
        PluginGeolocatorGateway.traduzirPermissao(
          LocationPermission.deniedForever,
        ),
        PermissaoLocalizacao.negadaPermanente,
      );
      expect(
        PluginGeolocatorGateway.traduzirPermissao(
          LocationPermission.whileInUse,
        ),
        PermissaoLocalizacao.concedida,
      );
      expect(
        PluginGeolocatorGateway.traduzirPermissao(LocationPermission.always),
        PermissaoLocalizacao.concedida,
      );
    });
  });

  group('traduzirErroDeLocalizacao', () {
    FalhaLocalizacao falhaDe(Object erro) =>
        PluginGeolocatorGateway.traduzirErroDeLocalizacao(erro).falha;

    test('serviço desligado', () {
      expect(
        falhaDe(const LocationServiceDisabledException()),
        FalhaLocalizacao.servicoDesligado,
      );
    });

    test('permissão negada', () {
      expect(
        falhaDe(const PermissionDeniedException('texto interno')),
        FalhaLocalizacao.permissaoNegada,
      );
    });

    test('timeout e erros desconhecidos viram indisponivel', () {
      expect(falhaDe(TimeoutException('x')), FalhaLocalizacao.indisponivel);
      expect(
        falhaDe(const PositionUpdateException('texto interno')),
        FalhaLocalizacao.indisponivel,
      );
      expect(
        falhaDe(const PermissionRequestInProgressException('x')),
        FalhaLocalizacao.indisponivel,
      );
      expect(falhaDe(StateError('x')), FalhaLocalizacao.indisponivel);
    });

    test('a exceção traduzida não carrega o texto do plugin', () {
      final traduzida = PluginGeolocatorGateway.traduzirErroDeLocalizacao(
        const PermissionDeniedException('segredo-interno'),
      );

      expect(traduzida.toString(), isNot(contains('segredo-interno')));
    });
  });

  group('verificarPermissao', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    const canal = MethodChannel('flutter.baseflow.com/geolocator');
    final mensageiro =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    tearDown(() => mensageiro.setMockMethodCallHandler(canal, null));

    test('traduz a resposta do plugin', () async {
      mensageiro.setMockMethodCallHandler(canal, (chamada) async {
        if (chamada.method == 'checkPermission') {
          return LocationPermission.whileInUse.index;
        }
        return null;
      });

      expect(
        await const PluginGeolocatorGateway().verificarPermissao(),
        PermissaoLocalizacao.concedida,
      );
    });

    test('erro do plugin vira LocalizacaoGatewayException', () async {
      mensageiro.setMockMethodCallHandler(canal, (chamada) async {
        throw PlatformException(code: 'ERRO', message: 'segredo-interno');
      });

      await expectLater(
        const PluginGeolocatorGateway().verificarPermissao(),
        throwsA(
          isA<LocalizacaoGatewayException>()
              .having((e) => e.falha, 'falha', FalhaLocalizacao.indisponivel)
              .having(
                (e) => e.toString(),
                'toString',
                isNot(contains('segredo-interno')),
              ),
        ),
      );
    });
  });
}
