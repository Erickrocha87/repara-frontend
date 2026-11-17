import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/report/application/report_draft_controller.dart';
import 'package:repara/features/report/application/report_draft_state.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/domain/origem_localizacao.dart';

void main() {
  const categoria = Categoria(
    id: 1,
    codigo: 'buraco',
    nome: 'Buraco na via',
    raioMatchingMetros: 30,
  );
  const gps = Coordenada(latitude: -30.0346, longitude: -51.2177);
  const ajustada = Coordenada(latitude: -30.0347, longitude: -51.2178);
  final foto = Uint8List.fromList(<int>[9, 8, 7]);

  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer();
    addTearDown(container.dispose);
  });

  ReportDraftStateReader read() => ReportDraftStateReader(container);

  test('estado inicial é vazio, não sujo e não completo', () {
    final s = read().state;
    expect(s.sujo, isFalse);
    expect(s.completo, isFalse);
    expect(s.foto, isNull);
    expect(s.descricao, isEmpty);
    expect(s.origemLocalizacao, OrigemLocalizacao.gps);
  });

  test('qualquer dado deixa o rascunho sujo', () {
    final ctrl = read().controller;

    ctrl.definirFoto(foto);
    expect(read().state.sujo, isTrue);
    ctrl.descartar();

    ctrl.definirCategoria(categoria);
    expect(read().state.sujo, isTrue);
    ctrl.descartar();

    ctrl.definirDescricao('x');
    expect(read().state.sujo, isTrue);
    ctrl.descartar();

    ctrl.definirLocalizacao(gps, 12);
    expect(read().state.sujo, isTrue);
  });

  test('descrição só com espaços é suja mas não completa', () {
    final ctrl = read().controller
      ..definirFoto(foto)
      ..definirCategoria(categoria)
      ..definirLocalizacao(gps, 10)
      ..definirDescricao('   ');
    expect(read().state.sujo, isTrue);
    expect(read().state.completo, isFalse);
    ctrl.definirDescricao('Buraco fundo');
    expect(read().state.completo, isTrue);
  });

  test('completo exige foto, categoria, descrição e localização', () {
    final ctrl = read().controller
      ..definirCategoria(categoria)
      ..definirDescricao('Buraco')
      ..definirLocalizacao(gps, 10);
    expect(read().state.completo, isFalse); // falta foto
    ctrl.definirFoto(foto);
    expect(read().state.completo, isTrue);
    ctrl.limparFoto();
    expect(read().state.completo, isFalse);
  });

  test('completo é falso sem localização', () {
    read().controller
      ..definirFoto(foto)
      ..definirCategoria(categoria)
      ..definirDescricao('Buraco');
    expect(read().state.completo, isFalse);
  });

  test('limparFoto remove só a foto e preserva o resto', () {
    read().controller
      ..definirFoto(foto)
      ..definirCategoria(categoria)
      ..definirDescricao('Buraco')
      ..definirLocalizacao(gps, 10)
      ..limparFoto();
    final s = read().state;
    expect(s.foto, isNull);
    expect(s.categoria, categoria);
    expect(s.descricao, 'Buraco');
    expect(s.coordenada, gps);
    expect(s.precisaoMetros, 10);
  });

  test('copyWith troca só os campos informados e removerFoto limpa a foto', () {
    final base = const ReportDraftState().copyWith(
      foto: foto,
      categoria: categoria,
      descricao: 'Buraco',
      coordenada: gps,
      precisaoMetros: 10,
    );
    final trocada = base.copyWith(descricao: 'Outro');
    expect(trocada.descricao, 'Outro');
    expect(trocada.foto, foto);
    expect(trocada.categoria, categoria);
    expect(trocada.coordenada, gps);
    expect(trocada.precisaoMetros, 10);
    expect(trocada.origemLocalizacao, OrigemLocalizacao.gps);

    final semFoto = base.copyWith(removerFoto: true);
    expect(semFoto.foto, isNull);
    expect(semFoto.categoria, categoria);
  });

  test('ajustarLocalizacao marca origem ajustada e mantém a precisão', () {
    final ctrl = read().controller..definirLocalizacao(gps, 15);
    expect(read().state.origemLocalizacao, OrigemLocalizacao.gps);

    ctrl.ajustarLocalizacao(ajustada);

    final s = read().state;
    expect(s.coordenada, ajustada);
    expect(s.origemLocalizacao, OrigemLocalizacao.ajustada);
    expect(s.precisaoMetros, 15);
  });

  test('nova leitura de GPS volta a origem para gps', () {
    read().controller
      ..definirLocalizacao(gps, 15)
      ..ajustarLocalizacao(ajustada)
      ..definirLocalizacao(gps, 8);
    expect(read().state.origemLocalizacao, OrigemLocalizacao.gps);
    expect(read().state.precisaoMetros, 8);
  });

  test('descartar limpa tudo', () {
    read().controller
      ..definirFoto(foto)
      ..definirCategoria(categoria)
      ..definirDescricao('Buraco')
      ..definirLocalizacao(gps, 10)
      ..ajustarLocalizacao(ajustada)
      ..descartar();
    final s = read().state;
    expect(s.sujo, isFalse);
    expect(s.foto, isNull);
    expect(s.categoria, isNull);
    expect(s.descricao, isEmpty);
    expect(s.coordenada, isNull);
    expect(s.precisaoMetros, isNull);
    expect(s.origemLocalizacao, OrigemLocalizacao.gps);
  });

  test('AC-15: dados persistem enquanto o provider é lido de novo '
      '(voltar entre etapas)', () {
    read().controller
      ..definirFoto(foto)
      ..definirCategoria(categoria)
      ..definirDescricao('Buraco')
      ..definirLocalizacao(gps, 10);

    // Simula uma tela saindo e outra entrando: listener novo, mesmo container.
    final subscription = container.listen(
      reportDraftControllerProvider,
      (_, _) {},
    );
    addTearDown(subscription.close);
    final s = subscription.read();

    expect(s.foto, foto);
    expect(s.categoria, categoria);
    expect(s.descricao, 'Buraco');
    expect(s.coordenada, gps);
    expect(s.completo, isTrue);
  });

  test('toString não expõe bytes nem coordenadas', () {
    read().controller
      ..definirFoto(foto)
      ..definirLocalizacao(gps, 10);
    final texto = read().state.toString();
    expect(texto, isNot(contains('-30.0346')));
    expect(texto, isNot(contains('-51.2177')));
    expect(texto, isNot(contains('9, 8, 7')));
    expect(texto, contains('temFoto: true'));
  });

  test('providers de hardware sem override lançam erro claro', () {
    expect(
      () => container.read(locationServiceProvider),
      throwsA(
        isA<Object>().having((e) => e.toString(), 'mensagem', contains('T9')),
      ),
    );
  });
}

/// Atalho de leitura do controller e do estado no [ProviderContainer].
class ReportDraftStateReader {
  ReportDraftStateReader(this._container);

  final ProviderContainer _container;

  ReportDraftController get controller =>
      _container.read(reportDraftControllerProvider.notifier);
  ReportDraftState get state => _container.read(reportDraftControllerProvider);
}
