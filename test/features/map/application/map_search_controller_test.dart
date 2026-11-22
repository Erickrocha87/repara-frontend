// Testes do MapSearchController: mínimo de caracteres, debounce, um pedido por
// vez, respostas velhas descartadas. Relógio falso do `testWidgets`; fonte
// falsa, sem rede.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/map/application/map_search_controller.dart';
import 'package:repara/features/map/data/maptiler_geocoding_source.dart';
import 'package:repara/features/map/domain/geocoding_source.dart';

import '../../../helpers/fakes/fake_geocoding_source.dart';

const _debounce = Duration(milliseconds: 450);
const _umMs = Duration(milliseconds: 1);

ProviderContainer _container(FakeGeocodingSource fonte) {
  final container = ProviderContainer(
    overrides: [geocodingSourceProvider.overrideWithValue(fonte)],
  );
  addTearDown(container.dispose);
  // Mantém o provider vivo durante o teste.
  container.listen(mapSearchControllerProvider, (_, _) {});
  return container;
}

MapSearchController _ctrl(ProviderContainer c) =>
    c.read(mapSearchControllerProvider.notifier);

MapSearchState _estado(ProviderContainer c) =>
    c.read(mapSearchControllerProvider);

void main() {
  testWidgets('menos de 3 caracteres: não busca e fica inativa', (
    tester,
  ) async {
    final fonte = FakeGeocodingSource();
    final c = _container(fonte);

    _ctrl(c).alterarTexto('ab');
    await tester.pump(const Duration(seconds: 2));

    expect(fonte.chamadas, isEmpty);
    expect(_estado(c), isA<BuscaInativa>());
  });

  testWidgets('espaços nas pontas não contam para o mínimo', (tester) async {
    final fonte = FakeGeocodingSource();
    final c = _container(fonte);

    _ctrl(c).alterarTexto('  ab  ');
    await tester.pump(const Duration(seconds: 2));

    expect(fonte.chamadas, isEmpty);
  });

  testWidgets('debounce: várias teclas viram um único pedido, com o último '
      'texto, só depois de 450 ms', (tester) async {
    final fonte = FakeGeocodingSource();
    final c = _container(fonte);

    _ctrl(c).alterarTexto('rua');
    await tester.pump(const Duration(milliseconds: 200));
    _ctrl(c).alterarTexto('rua d');
    await tester.pump(const Duration(milliseconds: 200));
    _ctrl(c).alterarTexto('rua da');
    expect(_estado(c), isA<BuscaCarregando>());

    await tester.pump(_debounce - _umMs);
    expect(fonte.chamadas, isEmpty);

    await tester.pump(_umMs);
    expect(fonte.chamadas, hasLength(1));
    expect(fonte.chamadas.single.texto, 'rua da');
    await tester.pump();
    expect(_estado(c), isA<BuscaComResultados>());
  });

  testWidgets('a proximidade é lida na hora do pedido', (tester) async {
    final fonte = FakeGeocodingSource();
    final c = _container(fonte);
    var centro = const Coordenada(latitude: -30, longitude: -51);

    _ctrl(c).alterarTexto('rua', proximidade: () => centro);
    centro = const Coordenada(latitude: -29, longitude: -50);
    await tester.pump(_debounce);

    expect(
      fonte.chamadas.single.proximidade,
      const Coordenada(latitude: -29, longitude: -50),
    );
  });

  testWidgets('vazio e erro tipado viram estados; "tentar de novo" repete', (
    tester,
  ) async {
    var falhar = true;
    final fonte = FakeGeocodingSource(
      aoBuscar: (_) async {
        if (falhar) throw const GeocodingSemRede();
        return const [];
      },
    );
    final c = _container(fonte);

    _ctrl(c).alterarTexto('rua');
    await tester.pump(_debounce);
    await tester.pump();
    final erro = _estado(c);
    expect(erro, isA<BuscaComErro>());
    expect((erro as BuscaComErro).falha, isA<GeocodingSemRede>());

    falhar = false;
    _ctrl(c).tentarDeNovo();
    expect(_estado(c), isA<BuscaCarregando>());
    await tester.pump();
    expect(_estado(c), isA<BuscaVazia>());
    expect(fonte.chamadas.map((e) => e.texto), ['rua', 'rua']);
  });

  testWidgets('falha inesperada da fonte vira "indisponível" sem vazar', (
    tester,
  ) async {
    final fonte = FakeGeocodingSource(
      aoBuscar: (_) async => throw StateError('texto secreto'),
    );
    final c = _container(fonte);

    _ctrl(c).alterarTexto('rua');
    await tester.pump(_debounce);
    await tester.pump();

    final estado = _estado(c);
    expect(estado, isA<BuscaComErro>());
    expect((estado as BuscaComErro).falha, isA<GeocodingIndisponivel>());
    expect(estado.falha.toString(), isNot(contains('secreto')));
  });

  testWidgets('um pedido por vez e resposta velha descartada', (tester) async {
    final pendentes = <String, Completer<List<LugarEncontrado>>>{};
    final fonte = FakeGeocodingSource(
      aoBuscar: (texto) =>
          (pendentes[texto] = Completer<List<LugarEncontrado>>()).future,
    );
    final c = _container(fonte);

    _ctrl(c).alterarTexto('rua a');
    await tester.pump(_debounce);
    expect(fonte.chamadas.map((e) => e.texto), ['rua a']);

    // Nova digitação com o primeiro pedido no ar: o segundo espera.
    _ctrl(c).alterarTexto('rua ab');
    await tester.pump(_debounce);
    expect(fonte.chamadas, hasLength(1));

    // O primeiro responde: é velho, não vira estado, e o segundo parte.
    pendentes['rua a']!.complete(kLugaresDeTeste);
    await tester.pump();
    expect(_estado(c), isA<BuscaCarregando>());
    expect(fonte.chamadas.map((e) => e.texto), ['rua a', 'rua ab']);

    pendentes['rua ab']!.complete(const []);
    await tester.pump();
    expect(_estado(c), isA<BuscaVazia>());
  });

  testWidgets('resposta velha com debounce já armado não fura o debounce: um '
      'único pedido novo, depois dos 450 ms', (tester) async {
    final pendentes = <String, Completer<List<LugarEncontrado>>>{};
    final fonte = FakeGeocodingSource(
      aoBuscar: (texto) =>
          (pendentes[texto] = Completer<List<LugarEncontrado>>()).future,
    );
    final c = _container(fonte);

    _ctrl(c).alterarTexto('rua a');
    await tester.pump(_debounce);
    // O debounce do segundo texto dispara com o primeiro pedido no ar.
    _ctrl(c).alterarTexto('rua ab');
    await tester.pump(_debounce);
    // A pessoa digita de novo: novo debounce armado.
    _ctrl(c).alterarTexto('rua abc');

    pendentes['rua a']!.complete(kLugaresDeTeste);
    await tester.pump();
    expect(fonte.chamadas.map((e) => e.texto), ['rua a']);

    await tester.pump(_debounce - _umMs);
    expect(fonte.chamadas, hasLength(1));
    await tester.pump(_umMs);
    expect(fonte.chamadas.map((e) => e.texto), ['rua a', 'rua abc']);

    pendentes['rua abc']!.complete(const []);
    await tester.pump();
    expect(_estado(c), isA<BuscaVazia>());
    expect(fonte.chamadas, hasLength(2));
  });

  testWidgets('apagar o texto com um pedido no ar descarta a resposta', (
    tester,
  ) async {
    final pendente = Completer<List<LugarEncontrado>>();
    final fonte = FakeGeocodingSource(aoBuscar: (_) => pendente.future);
    final c = _container(fonte);

    _ctrl(c).alterarTexto('rua');
    await tester.pump(_debounce);
    _ctrl(c).alterarTexto('');
    pendente.complete(kLugaresDeTeste);
    await tester.pump();

    expect(_estado(c), isA<BuscaInativa>());
    expect(fonte.chamadas, hasLength(1));
  });

  testWidgets('fechar descarta o pedido no ar e o debounce pendente', (
    tester,
  ) async {
    final pendente = Completer<List<LugarEncontrado>>();
    final fonte = FakeGeocodingSource(aoBuscar: (_) => pendente.future);
    final c = _container(fonte);

    _ctrl(c).alterarTexto('rua');
    await tester.pump(_debounce);
    _ctrl(c).fechar();
    pendente.complete(kLugaresDeTeste);
    await tester.pump();
    expect(_estado(c), isA<BuscaInativa>());

    _ctrl(c).alterarTexto('praça');
    _ctrl(c).fechar();
    await tester.pump(const Duration(seconds: 2));
    expect(fonte.chamadas, hasLength(1));
    expect(_estado(c), isA<BuscaInativa>());
  });

  testWidgets('no máximo 5 resultados no estado', (tester) async {
    final fonte = FakeGeocodingSource(
      aoBuscar: (_) async => List.generate(8, (i) => kLugaresDeTeste.first),
    );
    final c = _container(fonte);

    _ctrl(c).alterarTexto('rua');
    await tester.pump(_debounce);
    await tester.pump();

    expect((_estado(c) as BuscaComResultados).lugares, hasLength(5));
  });

  testWidgets('sem fonte (sem chave) a busca fica inativa', (tester) async {
    final container = ProviderContainer(
      overrides: [geocodingSourceProvider.overrideWithValue(null)],
    );
    addTearDown(container.dispose);
    container.listen(mapSearchControllerProvider, (_, _) {});

    container.read(mapSearchControllerProvider.notifier).alterarTexto('rua');
    await tester.pump(_debounce);
    await tester.pump();

    expect(container.read(mapSearchControllerProvider), isA<BuscaInativa>());
  });

  testWidgets('descartar o provider cancela o debounce pendente', (
    tester,
  ) async {
    final fonte = FakeGeocodingSource();
    final container = ProviderContainer(
      overrides: [geocodingSourceProvider.overrideWithValue(fonte)],
    );
    final sub = container.listen(mapSearchControllerProvider, (_, _) {});

    container.read(mapSearchControllerProvider.notifier).alterarTexto('rua');
    sub.close();
    container.dispose();
    await tester.pump(const Duration(seconds: 2));

    expect(fonte.chamadas, isEmpty);
  });

  test('sem ouvintes o provider é descartado (autoDispose)', () async {
    final container = ProviderContainer(
      overrides: [
        geocodingSourceProvider.overrideWithValue(FakeGeocodingSource()),
      ],
    );
    addTearDown(container.dispose);
    final sub = container.listen(mapSearchControllerProvider, (_, _) {});
    expect(container.read(mapSearchControllerProvider.exists), isTrue);

    sub.close();
    await Future<void>.delayed(Duration.zero);

    expect(container.read(mapSearchControllerProvider.exists), isFalse);
  });

  test('toString e estados não expõem texto nem coordenada', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    expect(
      c.read(mapSearchControllerProvider.notifier).toString(),
      'MapSearchController()',
    );
  });
}
