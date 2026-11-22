import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/app/app.dart';
import 'package:repara/features/account/application/acesso_controller.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/data/mock/mock_scenario.dart';
import 'package:repara/features/map/data/map_tile_source.dart';
import 'package:repara/features/report/application/report_providers.dart';

import 'acesso_overrides.dart';
import 'fakes/fake_location_service.dart';
import 'fakes/fake_tile_provider.dart';

/// Termina as cargas do mock (timers de latência zero, como o de
/// `categoriasProvider`, observado pelo mapa), desmonta a árvore e deixa o
/// Riverpod descartar os providers `autoDispose`: sem isso o teste falha com
/// "A Timer is still pending".
Future<void> unmountApp(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 1));
  await tester.pumpWidget(const SizedBox());
  await tester.pump();
}

/// Pumps [child] (default [ReparaApp]) inside a [ProviderScope] with
/// [overrides].
///
/// Overrides [reparaRepositoryProvider] with a [MockReparaRepository] using
/// `defaultDelay: Duration.zero` so no simulated-latency timer stays pending
/// after the widget tree is disposed (avoids "A Timer is still pending"
/// failures in widget tests).
Future<void> pumpApp(
  WidgetTester tester, {
  Widget? child,
  List<Override> overrides = const <Override>[],
  AcessoSessao acesso = AcessoSessao.anonimo,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        // Por padrão o app já passou pela tela Entrar (T18).
        acessoOverride(acesso),
        reparaRepositoryProvider.overrideWithValue(
          MockReparaRepository(
            scenario: MockScenario.success,
            defaultDelay: Duration.zero,
          ),
        ),
        // Nenhum teste faz requisição de rede nem usa o plugin de localização
        // (AC-20): tiles falsos e localização falsa (sem leitura: o mapa fica
        // em "Obtendo sua localização…") por padrão.
        mapTileSourceProvider.overrideWithValue(fakeTileSource()),
        locationServiceProvider.overrideWithValue(FakeLocationService()),
        ...overrides,
      ],
      child: child ?? const ReparaApp(),
    ),
  );
}
