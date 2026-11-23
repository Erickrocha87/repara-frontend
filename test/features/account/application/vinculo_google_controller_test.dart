// Vínculo Google na camada de aplicação (T17): gating do botão e controlador.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:repara/core/api/falha_de_api.dart';
import 'package:repara/core/config/app_config.dart';
import 'package:repara/core/config/app_config_providers.dart';
import 'package:repara/features/account/application/conta_controller.dart';
import 'package:repara/features/account/application/conta_providers.dart';
import 'package:repara/features/account/data/google_sign_in_id_token_gateway.dart';
import 'package:repara/features/account/domain/vinculo_google.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/demands/domain/repositories/repara_repository.dart';
import 'package:repara/features/tracking/application/espera_requisicao.dart';
import 'package:repara/features/tracking/domain/ocorrencia_resumo.dart';

import '../../../helpers/fakes/fake_google_id_token_gateway.dart';
import 'conta_controller_test.dart'
    show FakeContaRepository, kConfigReal, kMaria;

class _MockRepara extends Mock implements ReparaRepository {}

const _clientId = 'abc.apps.googleusercontent.com';

const AppConfig _configComGoogle = AppConfig(
  mockMode: false,
  mockScenario: MockScenario.success,
  googleClientId: _clientId,
);

/// Relógio do teste (o acompanhamento e a espera do vínculo leem dele).
DateTime _agora = DateTime.utc(2026, 11, 22, 12);

void _avancar(Duration d) => _agora = _agora.add(d);

ProviderContainer _montar(
  FakeContaRepository? conta, {
  AppConfig config = _configComGoogle,
  FakeGoogleIdTokenGateway? gateway,
  List<Override> extras = const [],
  bool manterControlador = true,
}) {
  _agora = DateTime.utc(2026, 11, 22, 12);
  final repara = _MockRepara();
  when(() => repara.minhasOcorrencias(cursor: any(named: 'cursor')))
      .thenAnswer((_) async => PaginaOcorrencias(itens: const []));
  final container = ProviderContainer(
    overrides: [
      appConfigProvider.overrideWithValue(config),
      contaRepositoryProvider.overrideWithValue(conta),
      reparaRepositoryProvider.overrideWithValue(repara),
      trackingClockProvider.overrideWithValue(() => _agora),
      if (gateway != null)
        googleIdTokenGatewayProvider.overrideWithValue(gateway),
      ...extras,
    ],
  );
  addTearDown(container.dispose);
  // O controlador é autoDispose: sem ouvinte o estado some entre as leituras.
  if (manterControlador) {
    container.listen(vinculoGoogleControllerProvider, (_, _) {});
  }
  return container;
}

const ReparaFailure _loginFalhou = kFalhaLoginGoogleFalhou;

void main() {
  group('vincularGoogleProvider (gating)', () {
    test('com client id, gateway e repositório: disponível', () {
      final c = _montar(
        FakeContaRepository(),
        gateway: FakeGoogleIdTokenGateway(),
      );

      expect(c.read(vincularGoogleProvider), isNotNull);
      expect(c.read(googleDisponivelProvider), isTrue);
    });

    test('adapter real registrado só no modo real com client id (T18)', () {
      final real = _montar(FakeContaRepository());
      expect(
        real.read(googleIdTokenGatewayProvider),
        isA<GoogleSignInIdTokenGateway>(),
      );

      final semClientId = _montar(FakeContaRepository(), config: kConfigReal);
      expect(semClientId.read(googleIdTokenGatewayProvider), isNull);

      final mock = _montar(
        null,
        config: const AppConfig(
          mockMode: true,
          mockScenario: MockScenario.success,
          googleClientId: _clientId,
        ),
      );
      expect(mock.read(googleIdTokenGatewayProvider), isNull);
    });

    test('sem gateway registrado: indisponível', () {
      final c = _montar(
        FakeContaRepository(),
        extras: [googleIdTokenGatewayProvider.overrideWithValue(null)],
      );

      expect(c.read(googleIdTokenGatewayProvider), isNull);
      expect(c.read(vincularGoogleProvider), isNull);
      expect(c.read(googleDisponivelProvider), isFalse);
    });

    test('sem client id: indisponível mesmo com gateway', () {
      final c = _montar(
        FakeContaRepository(),
        config: kConfigReal,
        gateway: FakeGoogleIdTokenGateway(),
      );

      expect(c.read(vincularGoogleProvider), isNull);
      expect(c.read(googleDisponivelProvider), isFalse);
    });

    test('modo mock: indisponível', () {
      final c = _montar(
        null,
        config: const AppConfig(
          mockMode: true,
          mockScenario: MockScenario.success,
          googleClientId: _clientId,
        ),
        gateway: FakeGoogleIdTokenGateway(),
      );

      expect(c.read(vincularGoogleProvider), isNull);
      expect(c.read(googleDisponivelProvider), isFalse);
    });
  });

  group('VinculoGoogleController', () {
    test('sucesso: invalida conta, vínculo local e Meus registros', () async {
      final repo = FakeContaRepository();
      final c = _montar(repo, gateway: FakeGoogleIdTokenGateway());
      expect(await c.read(contaControllerProvider.future), isA<ContaAnonima>());
      expect(repo.perfis, 1);
      repo.usuario = null;

      await c.read(vincularGoogleProvider)!();

      expect(repo.vinculos, 1);
      expect(
        c.read(vinculoGoogleControllerProvider),
        isA<VinculoGoogleSucesso>(),
      );
      // A conta é lida de novo (agora vinculada).
      repo.usuario = kMaria;
      expect(
        await c.read(contaControllerProvider.future),
        isA<ContaVinculada>(),
      );
      expect(repo.perfis, 2);
    });

    test('durante o voo: em andamento e sem reentrada', () async {
      final repo = FakeContaRepository()..travaVinculo = Completer<void>();
      final c = _montar(repo, gateway: FakeGoogleIdTokenGateway());

      final a = c.read(vincularGoogleProvider)!();
      final b = c.read(vincularGoogleProvider)!();
      expect(
        c.read(vinculoGoogleControllerProvider),
        isA<VinculoGoogleEmAndamento>(),
      );
      repo.travaVinculo!.complete();
      await Future.wait([a, b]);

      expect(repo.vinculos, 1);
    });

    test('cancelar: volta a ocioso, sem mensagem e sem invalidar', () async {
      final repo = FakeContaRepository()
        ..resultadoVinculo = const VinculoGoogleCancelado();
      final c = _montar(repo, gateway: FakeGoogleIdTokenGateway());
      await c.read(contaControllerProvider.future);

      await c.read(vincularGoogleProvider)!();
      await c.read(contaControllerProvider.future);

      expect(
        c.read(vinculoGoogleControllerProvider),
        isA<VinculoGoogleOcioso>(),
      );
      expect(repo.perfis, 1);
    });

    for (final falha in const [
      ReparaFailure.loginGoogleFalhou(
        message: 'Não foi possível entrar com o Google. Tente novamente.',
      ),
      ReparaFailure.conflito(message: 'Esta conta não pôde ser vinculada.'),
      ReparaFailure.loginGoogleIndisponivel(
        message: 'Entrar com o Google não está disponível no momento.',
      ),
      ReparaFailure.limiteExcedido(
        message: 'Muitas tentativas. Aguarde 5 s.',
        retryAfter: Duration(seconds: 5),
      ),
    ]) {
      test(
        'falha ${falha.message}: estado Falhou com a mensagem do app',
        () async {
          final repo = FakeContaRepository()..falhaVinculo = falha;
          final c = _montar(repo, gateway: FakeGoogleIdTokenGateway());

          await c.read(vincularGoogleProvider)!();

          final estado = c.read(vinculoGoogleControllerProvider);
          expect(estado, isA<VinculoGoogleFalhou>());
          expect((estado as VinculoGoogleFalhou).falha.message, falha.message);
          // Nova tentativa é permitida depois da falha (e da espera, se houve).
          _avancar(const Duration(minutes: 3));
          repo.falhaVinculo = null;
          await c.read(vincularGoogleProvider)!();
          expect(repo.vinculos, 2);
          expect(
            c.read(vinculoGoogleControllerProvider),
            isA<VinculoGoogleSucesso>(),
          );
        },
      );
    }
  });

  group('espera local entre tentativas', () {
    DateTime? espera(ProviderContainer c) =>
        c.read(vinculoGoogleEsperaProvider);

    Future<void> tentar(ProviderContainer c) =>
        c.read(vincularGoogleProvider)!();

    test('429: espera o Retry-After e não envia nada antes do fim', () async {
      final repo = FakeContaRepository()
        ..falhaVinculo = const ReparaFailure.limiteExcedido(
          message: 'Muitas tentativas.',
          retryAfter: Duration(seconds: 45),
        );
      final c = _montar(repo, gateway: FakeGoogleIdTokenGateway());

      await tentar(c);
      expect(espera(c), _agora.add(const Duration(seconds: 45)));

      repo.falhaVinculo = null;
      _avancar(const Duration(seconds: 44));
      await tentar(c);
      expect(repo.vinculos, 1);

      _avancar(const Duration(seconds: 2));
      await tentar(c);
      expect(repo.vinculos, 2);
      expect(
        c.read(vinculoGoogleControllerProvider),
        isA<VinculoGoogleSucesso>(),
      );
      expect(espera(c), isNull);
    });

    test('503 com Retry-After também espera', () async {
      final repo = FakeContaRepository()
        ..falhaVinculo = const ReparaFailure.servicoIndisponivel(
          message: 'Indisponível.',
          retryAfter: Duration(seconds: 5),
        );
      final c = _montar(repo, gateway: FakeGoogleIdTokenGateway());

      await tentar(c);

      expect(espera(c), _agora.add(const Duration(seconds: 5)));
    });

    test('503 sem Retry-After não cria espera', () async {
      final repo = FakeContaRepository()
        ..falhaVinculo = const ReparaFailure.servicoIndisponivel(
          message: 'Indisponível.',
        );
      final c = _montar(repo, gateway: FakeGoogleIdTokenGateway());

      await tentar(c);

      expect(espera(c), isNull);
    });

    test('TOKEN_GOOGLE_INVALIDO seguidos: 30 s, 60 s, 120 s e fica em 120 s; '
        'sucesso zera', () async {
      final repo = FakeContaRepository()..falhaVinculo = _loginFalhou;
      final c = _montar(repo, gateway: FakeGoogleIdTokenGateway());

      for (final segundos in [30, 60, 120, 120]) {
        await tentar(c);
        expect(espera(c), _agora.add(Duration(seconds: segundos)));
        _avancar(Duration(seconds: segundos));
      }

      repo.falhaVinculo = null;
      await tentar(c);
      expect(espera(c), isNull);

      // Zerado: a próxima falha volta a 30 s.
      repo.falhaVinculo = _loginFalhou;
      await tentar(c);
      expect(espera(c), _agora.add(const Duration(seconds: 30)));
    });

    test('NAO_AUTENTICADO (sessão inválida) também recua', () async {
      final repo = FakeContaRepository()..falhaVinculo = kFalhaSessaoInvalida;
      final c = _montar(repo, gateway: FakeGoogleIdTokenGateway());

      await tentar(c);
      expect(espera(c), _agora.add(const Duration(seconds: 30)));
      _avancar(const Duration(seconds: 30));
      await tentar(c);
      expect(espera(c), _agora.add(const Duration(seconds: 60)));
    });

    test('cancelar zera o recuo', () async {
      final repo = FakeContaRepository()..falhaVinculo = _loginFalhou;
      final c = _montar(repo, gateway: FakeGoogleIdTokenGateway());
      await tentar(c);
      _avancar(const Duration(seconds: 30));
      await tentar(c);
      expect(espera(c), _agora.add(const Duration(seconds: 60)));
      _avancar(const Duration(seconds: 60));

      repo
        ..falhaVinculo = null
        ..resultadoVinculo = const VinculoGoogleCancelado();
      await tentar(c);
      expect(espera(c), isNull);

      repo.falhaVinculo = _loginFalhou;
      await tentar(c);
      expect(espera(c), _agora.add(const Duration(seconds: 30)));
    });

    test('conflito não cria espera', () async {
      final repo = FakeContaRepository()
        ..falhaVinculo = const ReparaFailure.conflito(message: 'Conflito.');
      final c = _montar(repo, gateway: FakeGoogleIdTokenGateway());

      await tentar(c);

      expect(espera(c), isNull);
    });

    test(
      'sair da tela descarta o estado do vínculo, mas a espera continua',
      () async {
        final repo = FakeContaRepository()..falhaVinculo = _loginFalhou;
        final c = _montar(
          repo,
          gateway: FakeGoogleIdTokenGateway(),
          manterControlador: false,
        );

        await tentar(c);
        await pumpEventQueue();

        // Sem ouvinte: o controlador foi descartado e volta ocioso.
        expect(
          c.read(vinculoGoogleControllerProvider),
          isA<VinculoGoogleOcioso>(),
        );
        expect(espera(c), isNotNull);
        repo.falhaVinculo = null;
        await tentar(c);
        expect(repo.vinculos, 1);
      },
    );

    test(
      'tela fechada durante o voo: o vínculo conclui e invalida a conta',
      () async {
        final repo = FakeContaRepository()..travaVinculo = Completer<void>();
        final c = _montar(
          repo,
          gateway: FakeGoogleIdTokenGateway(),
          manterControlador: false,
        );
        expect(
          await c.read(contaControllerProvider.future),
          isA<ContaAnonima>(),
        );

        final voo = tentar(c);
        await pumpEventQueue();
        repo
          ..usuario = kMaria
          ..travaVinculo!.complete();
        await voo;

        expect(
          await c.read(contaControllerProvider.future),
          isA<ContaVinculada>(),
        );
        expect(espera(c), isNull);
      },
    );
  });
}
