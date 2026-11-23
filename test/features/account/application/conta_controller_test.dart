import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:repara/core/config/app_config.dart';
import 'package:repara/core/config/app_config_providers.dart';
import 'package:repara/core/session/session_manager.dart';
import 'package:repara/features/account/application/conta_controller.dart';
import 'package:repara/features/account/application/conta_providers.dart';
import 'package:repara/features/account/domain/conta_repository.dart';
import 'package:repara/features/account/domain/conta_usuario.dart';
import 'package:repara/features/account/domain/google_id_token_gateway.dart';
import 'package:repara/features/account/domain/vinculo_google.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/demands/domain/repositories/repara_repository.dart';
import 'package:repara/features/tracking/application/tracking_providers.dart';
import 'package:repara/features/tracking/domain/ocorrencia_resumo.dart';

class FakeContaRepository implements ContaRepository {
  ContaUsuario? usuario;
  ReparaFailure? falhaPerfil;
  ResultadoSaida resultado = ResultadoSaida.concluida;
  ReparaFailure? falhaSair;
  Completer<void>? travaSair;
  Completer<void>? travaPerfil;
  int perfis = 0;
  int saidas = 0;

  @override
  Future<ContaUsuario?> perfil() async {
    perfis++;
    await travaPerfil?.future;
    final falha = falhaPerfil;
    if (falha != null) throw falha;
    return usuario;
  }

  ResultadoVinculoGoogle resultadoVinculo = const VinculoGoogleConcluido(
    nome: 'Maria Silva',
    email: 'maria@example.com',
  );
  ReparaFailure? falhaVinculo;
  Completer<void>? travaVinculo;
  int vinculos = 0;

  @override
  Future<ResultadoVinculoGoogle> vincularGoogle(
    GoogleIdTokenGateway gateway,
  ) async {
    vinculos++;
    await travaVinculo?.future;
    final falha = falhaVinculo;
    if (falha != null) throw falha;
    return resultadoVinculo;
  }

  bool? vinculadaLocal = false;

  @override
  Future<bool?> vinculadaNoAparelho() async => vinculadaLocal;

  @override
  Future<ResultadoSaida> sair() async {
    saidas++;
    await travaSair?.future;
    final falha = falhaSair;
    if (falha != null) throw falha;
    return resultado;
  }
}

class _MockRepara extends Mock implements ReparaRepository {}

final ContaUsuario kMaria = ContaUsuario(
  nome: 'Maria Silva',
  email: 'maria@example.com',
  criadoEm: DateTime.utc(2026, 11),
);

const AppConfig kConfigReal = AppConfig(
  mockMode: false,
  mockScenario: MockScenario.success,
);

({ProviderContainer container, _MockRepara repara}) _montar(
  FakeContaRepository? conta, {
  AppConfig config = kConfigReal,
  List<Override> extras = const [],
}) {
  final repara = _MockRepara();
  when(() => repara.minhasOcorrencias(cursor: any(named: 'cursor')))
      .thenAnswer((_) async => PaginaOcorrencias(itens: const []));
  final container = ProviderContainer(
    overrides: [
      appConfigProvider.overrideWithValue(config),
      contaRepositoryProvider.overrideWithValue(conta),
      reparaRepositoryProvider.overrideWithValue(repara),
      ...extras,
    ],
  );
  addTearDown(container.dispose);
  return (container: container, repara: repara);
}

void main() {
  group('ContaController', () {
    test('modo mock: anônima, sem repositório', () async {
      final c = _montar(
        null,
        config: AppConfig.fromDefines(scenarioName: 'success', mockMode: true),
      ).container;

      expect(await c.read(contaControllerProvider.future), isA<ContaAnonima>());
    });

    test('perfil nulo: anônima', () async {
      final repo = FakeContaRepository();
      final c = _montar(repo).container;

      expect(await c.read(contaControllerProvider.future), isA<ContaAnonima>());
      expect(repo.perfis, 1);
    });

    test('perfil com conta: vinculada, toString sem PII', () async {
      final repo = FakeContaRepository()..usuario = kMaria;
      final c = _montar(repo).container;

      final estado = await c.read(contaControllerProvider.future);

      expect(estado, isA<ContaVinculada>());
      expect((estado as ContaVinculada).usuario.nome, 'Maria Silva');
      expect('$estado', isNot(contains('Maria')));
      expect('$estado', isNot(contains('maria@')));
    });

    for (final falha in const [
      ReparaFailure.limiteExcedido(
        message: 'Muitas tentativas. Aguarde 5 s.',
        retryAfter: Duration(seconds: 5),
      ),
      ReparaFailure.servicoIndisponivel(
        message: 'Serviço indisponível. Tente em instantes.',
      ),
      ReparaFailure.sessaoInvalida(message: 'Sua sessão expirou.'),
    ]) {
      test('falha (${falha.message}) vira AsyncError tipado', () async {
        final repo = FakeContaRepository()..falhaPerfil = falha;
        final c = _montar(repo).container;

        await expectLater(
          c.read(contaControllerProvider.future),
          throwsA(same(falha)),
        );
        expect(c.read(contaControllerProvider).hasError, isTrue);
      });
    }

    test('recarregar tenta de novo depois do erro', () async {
      final repo = FakeContaRepository()
        ..falhaPerfil = const ReparaFailure.servidor(message: 'x');
      final c = _montar(repo).container;
      await expectLater(
        c.read(contaControllerProvider.future),
        throwsA(isA<ReparaFailure>()),
      );
      repo
        ..falhaPerfil = null
        ..usuario = kMaria;

      await c.read(contaControllerProvider.notifier).recarregar();

      expect(c.read(contaControllerProvider).value, isA<ContaVinculada>());
    });
  });

  group('SaidaController', () {
    test('concluída: invalida conta e registros da sessão', () async {
      final repo = FakeContaRepository()..usuario = kMaria;
      final m = _montar(repo);
      final c = m.container;
      await c.read(contaControllerProvider.future);
      await c.read(meusRegistrosProvider.future);
      repo.usuario = null;

      await c.read(saidaControllerProvider.notifier).sair();

      expect(c.read(saidaControllerProvider), isA<SaidaOciosa>());
      expect(await c.read(contaControllerProvider.future), isA<ContaAnonima>());
      await c.read(meusRegistrosProvider.future);
      verify(() => m.repara.minhasOcorrencias(cursor: any(named: 'cursor')))
          .called(2);
      expect(repo.perfis, 2);
    });

    test('servidor não confirmou: sessão local acabou e avisa', () async {
      final repo = FakeContaRepository()
        ..resultado = ResultadoSaida.servidorNaoConfirmou;
      final c = _montar(repo).container;

      await c.read(saidaControllerProvider.notifier).sair();

      expect(
        c.read(saidaControllerProvider),
        isA<SaidaSemConfirmacaoDoServidor>(),
      );
    });

    test('limpeza incompleta: avisa e repetir chama sair de novo', () async {
      final repo = FakeContaRepository()
        ..resultado = ResultadoSaida.limpezaIncompleta;
      final c = _montar(repo).container;

      await c.read(saidaControllerProvider.notifier).sair();
      expect(c.read(saidaControllerProvider), isA<SaidaIncompleta>());

      repo.resultado = ResultadoSaida.concluida;
      await c.read(saidaControllerProvider.notifier).sair();

      expect(repo.saidas, 2);
      expect(c.read(saidaControllerProvider), isA<SaidaOciosa>());
    });

    test(
      'falha antes de limpar: nada é invalidado e a falha fica no estado',
      () async {
        final repo = FakeContaRepository()..usuario = kMaria;
        final c = _montar(repo).container;
        await c.read(contaControllerProvider.future);
        repo.falhaSair = const ReparaFailure.tempoEsgotado(message: 'demorou');

        await c.read(saidaControllerProvider.notifier).sair();

        final estado = c.read(saidaControllerProvider);
        expect(estado, isA<SaidaFalhou>());
        expect((estado as SaidaFalhou).falha.message, 'demorou');
        expect(c.read(contaControllerProvider).value, isA<ContaVinculada>());
      },
    );

    test('segundo toque durante a saída não repete a chamada', () async {
      final repo = FakeContaRepository()..travaSair = Completer<void>();
      final c = _montar(repo).container;

      final primeira = c.read(saidaControllerProvider.notifier).sair();
      await Future<void>.delayed(Duration.zero);
      expect(c.read(saidaControllerProvider), isA<SaidaEmAndamento>());
      await c.read(saidaControllerProvider.notifier).sair();
      repo.travaSair!.complete();
      await primeira;

      expect(repo.saidas, 1);
    });

    test('modo mock: sair não faz nada', () async {
      final c = _montar(null).container;

      await c.read(saidaControllerProvider.notifier).sair();

      expect(c.read(saidaControllerProvider), isA<SaidaOciosa>());
    });
  });

  group('googleDisponivelProvider (AC-29)', () {
    ProviderContainer cfg(AppConfig config, {bool acao = false}) {
      final c = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWithValue(config),
          if (acao) vincularGoogleProvider.overrideWithValue(() async {}),
          if (!acao) googleIdTokenGatewayProvider.overrideWithValue(null),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    const real = AppConfig(
      mockMode: false,
      mockScenario: MockScenario.success,
      googleClientId: 'abc.apps.googleusercontent.com',
    );

    test('real, com client id e com fluxo: disponível', () {
      expect(cfg(real, acao: true).read(googleDisponivelProvider), isTrue);
    });

    test('real, com client id, mas sem fluxo de vínculo: indisponível', () {
      expect(cfg(real).read(googleDisponivelProvider), isFalse);
    });

    test('real sem client id: indisponível mesmo com fluxo', () {
      expect(
        cfg(kConfigReal, acao: true).read(googleDisponivelProvider),
        isFalse,
      );
      expect(
        cfg(
          const AppConfig(
            mockMode: false,
            mockScenario: MockScenario.success,
            googleClientId: '',
          ),
          acao: true,
        ).read(googleDisponivelProvider),
        isFalse,
      );
    });

    test('modo mock: indisponível mesmo com client id e fluxo', () {
      const mock = AppConfig(
        mockMode: true,
        mockScenario: MockScenario.success,
        googleClientId: 'abc',
      );
      expect(cfg(mock, acao: true).read(googleDisponivelProvider), isFalse);
    });
  });
}
