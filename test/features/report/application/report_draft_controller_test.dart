import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/map/domain/map_projection.dart';
import 'package:repara/features/report/application/report_draft_controller.dart';
import 'package:repara/features/report/application/report_draft_state.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/report/domain/origem_localizacao.dart';
import 'package:repara/features/report/domain/validacao_foto.dart';

import '../../../helpers/fotos_para_testes.dart';

void main() {
  const categoria = Categoria(
    id: 1,
    codigo: 'buraco',
    nome: 'Buraco na via',
    raioMatchingMetros: 30,
  );
  const gps = Coordenada(latitude: -30.0346, longitude: -51.2177);
  const ajustada = Coordenada(latitude: -30.0347, longitude: -51.2178);
  final foto = jpegParaTestes(7);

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
    expect(s.fotos, isEmpty);
    expect(s.temFoto, isFalse);
    expect(s.descricao, isEmpty);
    expect(s.origemLocalizacao, OrigemLocalizacao.gps);
  });

  test('qualquer dado deixa o rascunho sujo', () {
    final ctrl = read().controller;

    ctrl.adicionarFoto(foto);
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
      ..adicionarFoto(foto)
      ..definirCategoria(categoria)
      ..definirLocalizacao(gps, 10)
      ..definirDescricao('   ');
    expect(read().state.sujo, isTrue);
    expect(read().state.completo, isFalse);
    ctrl.definirDescricao('Buraco fundo');
    expect(read().state.completo, isTrue);
  });

  group('limite da descrição (2000 caracteres)', () {
    test('2000 caracteres são aceitos inteiros', () {
      final texto = 'a' * limiteDescricaoCaracteres;
      read().controller.definirDescricao(texto);
      expect(read().state.descricao, texto);
    });

    test('2001 caracteres são cortados em 2000', () {
      read().controller.definirDescricao('a' * (limiteDescricaoCaracteres + 1));
      expect(read().state.descricao.length, limiteDescricaoCaracteres);
    });

    test('o corte não parte um emoji (par substituto) ao meio', () {
      // 1999 letras + emoji (2 unidades UTF-16): ultrapassaria 2000 em 1.
      final texto = '${'a' * (limiteDescricaoCaracteres - 1)}😀';
      read().controller.definirDescricao(texto);
      expect(read().state.descricao, 'a' * (limiteDescricaoCaracteres - 1));
    });

    test('limitarDescricao devolve textos curtos sem mudar', () {
      expect(limitarDescricao('Buraco fundo'), 'Buraco fundo');
      expect(limitarDescricao(''), '');
    });
  });

  test('completo exige foto, categoria, descrição e localização', () {
    final ctrl = read().controller
      ..definirCategoria(categoria)
      ..definirDescricao('Buraco')
      ..definirLocalizacao(gps, 10);
    expect(read().state.completo, isFalse); // falta foto
    ctrl.adicionarFoto(foto);
    expect(read().state.completo, isTrue);
    ctrl.limparFotos();
    expect(read().state.completo, isFalse);
  });

  test('completo é falso sem localização', () {
    read().controller
      ..adicionarFoto(foto)
      ..definirCategoria(categoria)
      ..definirDescricao('Buraco');
    expect(read().state.completo, isFalse);
  });

  test('limparFotos remove as fotos e a localização e preserva categoria e '
      'descrição', () {
    read().controller
      ..adicionarFoto(foto)
      ..adicionarFoto(jpegParaTestes(8))
      ..definirCategoria(categoria)
      ..definirDescricao('Buraco')
      ..definirLocalizacao(gps, 10)
      ..ajustarLocalizacao(ajustada)
      ..limparFotos();
    final s = read().state;
    expect(s.fotos, isEmpty);
    expect(s.categoria, categoria);
    expect(s.descricao, 'Buraco');
    expect(s.coordenada, isNull);
    expect(s.coordenadaGps, isNull);
    expect(s.referenciaGps, isNull);
    expect(s.precisaoMetros, isNull);
    expect(s.temLocalizacao, isFalse);
    expect(s.origemLocalizacao, OrigemLocalizacao.gps);
    expect(s.sujo, isTrue); // categoria e descrição seguem no rascunho
  });

  test('depois de limparFotos, uma nova leitura do GPS vale (mesmo após '
      'um ajuste manual)', () {
    const outraPosicao = Coordenada(latitude: -30.05, longitude: -51.25);
    read().controller
      ..definirLocalizacao(gps, 10)
      ..ajustarLocalizacao(ajustada)
      ..limparFotos()
      ..definirLocalizacao(outraPosicao, 6);
    final s = read().state;
    expect(s.coordenada, outraPosicao);
    expect(s.coordenadaGps, outraPosicao);
    expect(s.precisaoMetros, 6);
    expect(s.origemLocalizacao, OrigemLocalizacao.gps);
  });

  test('copyWith troca só os campos informados e fotos vazias limpa as '
      'fotos', () {
    final base = const ReportDraftState().copyWith(
      fotos: [foto],
      categoria: categoria,
      descricao: 'Buraco',
      coordenada: gps,
      precisaoMetros: 10,
    );
    final trocada = base.copyWith(descricao: 'Outro');
    expect(trocada.descricao, 'Outro');
    expect(trocada.fotos, [foto]);
    expect(trocada.categoria, categoria);
    expect(trocada.coordenada, gps);
    expect(trocada.precisaoMetros, 10);
    expect(trocada.origemLocalizacao, OrigemLocalizacao.gps);

    final semFoto = base.copyWith(fotos: const <Uint8List>[]);
    expect(semFoto.fotos, isEmpty);
    expect(semFoto.categoria, categoria);
    expect(semFoto.coordenada, gps);

    final semLocal = base.copyWith(removerLocalizacao: true);
    expect(semLocal.coordenada, isNull);
    expect(semLocal.precisaoMetros, isNull);
    expect(semLocal.origemLocalizacao, OrigemLocalizacao.gps);
    expect(semLocal.fotos, [foto]);
    expect(semLocal.categoria, categoria);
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

  test('ajustar preserva a leitura original do GPS, mesmo após reajustar', () {
    const outra = Coordenada(latitude: -30.0348, longitude: -51.2179);
    final ctrl = read().controller
      ..definirLocalizacao(gps, 15)
      ..ajustarLocalizacao(ajustada);
    expect(read().state.coordenadaGps, gps);
    expect(read().state.referenciaGps, gps);

    ctrl.ajustarLocalizacao(outra);
    expect(read().state.coordenada, outra);
    expect(read().state.referenciaGps, gps);
  });

  test('sem leitura guardada, ajustar usa a coordenada atual como GPS', () {
    final container2 = ProviderContainer(
      overrides: [
        reportDraftControllerProvider.overrideWith(_SoCoordenada.new),
      ],
    );
    addTearDown(container2.dispose);
    final ctrl = container2.read(reportDraftControllerProvider.notifier);
    expect(container2.read(reportDraftControllerProvider).referenciaGps, gps);

    ctrl.ajustarLocalizacao(ajustada);
    final s = container2.read(reportDraftControllerProvider);
    expect(s.coordenadaGps, gps);
    expect(s.coordenada, ajustada);
  });

  test('nova leitura de GPS atualiza a posição enquanto a origem é gps', () {
    const outraLeitura = Coordenada(latitude: -30.0349, longitude: -51.218);
    read().controller
      ..definirLocalizacao(gps, 15)
      ..definirLocalizacao(outraLeitura, 8);
    expect(read().state.coordenada, outraLeitura);
    expect(read().state.origemLocalizacao, OrigemLocalizacao.gps);
    expect(read().state.precisaoMetros, 8);
  });

  test('leitura de GPS não sobrescreve um ajuste manual', () {
    const outraLeitura = Coordenada(latitude: -30.0349, longitude: -51.218);
    read().controller
      ..definirLocalizacao(gps, 15)
      ..ajustarLocalizacao(ajustada)
      ..definirLocalizacao(outraLeitura, 8);
    final s = read().state;
    expect(s.coordenada, ajustada);
    expect(s.coordenadaGps, gps);
    expect(s.origemLocalizacao, OrigemLocalizacao.ajustada);
    expect(s.precisaoMetros, 15);
  });

  test('ajustarLocalizacao limita o deslocamento a 90 m do GPS', () {
    // ~1,1 km ao norte do GPS.
    const longe = Coordenada(latitude: -30.0246, longitude: -51.2177);
    read().controller
      ..definirLocalizacao(gps, 15)
      ..ajustarLocalizacao(longe);
    final s = read().state;
    expect(s.origemLocalizacao, OrigemLocalizacao.ajustada);
    expect(distanceMeters(gps, s.coordenada!), closeTo(90, 0.5));
    // Mesma direção (norte): a longitude não muda.
    expect(s.coordenada!.latitude, greaterThan(gps.latitude));
    expect(s.coordenada!.longitude, closeTo(gps.longitude, 1e-9));
    expect(s.coordenadaGps, gps);
  });

  test('ajustarLocalizacao dentro do limite grava a coordenada como veio', () {
    read().controller
      ..definirLocalizacao(gps, 15)
      ..ajustarLocalizacao(ajustada);
    expect(read().state.coordenada, ajustada);
  });

  test('ajustarLocalizacao sem localização no rascunho é ignorado', () {
    read().controller.ajustarLocalizacao(ajustada);
    expect(read().state.coordenada, isNull);
    expect(read().state.origemLocalizacao, OrigemLocalizacao.gps);
  });

  final invalidas = <String, Coordenada>{
    'latitude NaN': const Coordenada(latitude: double.nan, longitude: -51),
    'longitude NaN': const Coordenada(latitude: -30, longitude: double.nan),
    'latitude infinita': const Coordenada(
      latitude: double.infinity,
      longitude: -51,
    ),
    'longitude infinita': const Coordenada(
      latitude: -30,
      longitude: double.negativeInfinity,
    ),
    'latitude acima de 90': const Coordenada(latitude: 90.1, longitude: -51),
    'latitude abaixo de -90': const Coordenada(latitude: -91, longitude: -51),
    'longitude acima de 180': const Coordenada(latitude: -30, longitude: 180.5),
    'longitude abaixo de -180': const Coordenada(
      latitude: -30,
      longitude: -181,
    ),
  };

  for (final entry in invalidas.entries) {
    test('definirLocalizacao ignora coordenada inválida (${entry.key})', () {
      read().controller.definirLocalizacao(entry.value, 10);
      expect(read().state.coordenada, isNull);
      expect(read().state.coordenadaGps, isNull);
      expect(read().state.precisaoMetros, isNull);
    });

    test('ajustarLocalizacao ignora coordenada inválida (${entry.key})', () {
      read().controller
        ..definirLocalizacao(gps, 10)
        ..ajustarLocalizacao(entry.value);
      expect(read().state.coordenada, gps);
      expect(read().state.origemLocalizacao, OrigemLocalizacao.gps);
    });
  }

  test('definirLocalizacao com coordenada inválida não troca uma válida', () {
    read().controller
      ..definirLocalizacao(gps, 10)
      ..definirLocalizacao(invalidas['latitude NaN']!, 5);
    expect(read().state.coordenada, gps);
    expect(read().state.precisaoMetros, 10);
  });

  test('descartar limpa tudo', () {
    read().controller
      ..adicionarFoto(foto)
      ..definirCategoria(categoria)
      ..definirDescricao('Buraco')
      ..definirLocalizacao(gps, 10)
      ..ajustarLocalizacao(ajustada)
      ..descartar();
    final s = read().state;
    expect(s.sujo, isFalse);
    expect(s.fotos, isEmpty);
    expect(s.categoria, isNull);
    expect(s.descricao, isEmpty);
    expect(s.coordenada, isNull);
    expect(s.precisaoMetros, isNull);
    expect(s.origemLocalizacao, OrigemLocalizacao.gps);
  });

  test('AC-15: dados persistem enquanto o provider é lido de novo '
      '(voltar entre etapas)', () {
    read().controller
      ..adicionarFoto(foto)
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

    expect(s.fotos, [foto]);
    expect(s.categoria, categoria);
    expect(s.descricao, 'Buraco');
    expect(s.coordenada, gps);
    expect(s.completo, isTrue);
  });

  test('toString não expõe bytes nem coordenadas', () {
    read().controller
      ..adicionarFoto(foto)
      ..definirLocalizacao(gps, 10);
    final texto = read().state.toString();
    expect(texto, isNot(contains('-30.0346')));
    expect(texto, isNot(contains('-51.2177')));
    expect(texto, isNot(contains('255, 216')));
    expect(texto, contains('fotos: 1'));
  });

  group('fotos (AC-18)', () {
    test('adicionarFoto aceita de 1 a 5 fotos, na ordem', () {
      final ctrl = read().controller;
      for (var i = 0; i < 5; i++) {
        expect(ctrl.adicionarFoto(jpegParaTestes(i)), isNull);
      }
      expect(read().state.fotos, [
        for (var i = 0; i < 5; i++) jpegParaTestes(i),
      ]);
    });

    test('a 6ª foto é bloqueada com aviso e o rascunho não muda', () {
      final ctrl = read().controller;
      for (var i = 0; i < 5; i++) {
        ctrl.adicionarFoto(jpegParaTestes(i));
      }
      final falha = ctrl.adicionarFoto(jpegParaTestes(9));
      expect(falha, FalhaValidacaoFoto.limiteDeFotos);
      expect(falha!.mensagem, contains('5 fotos'));
      expect(read().state.fotos, hasLength(5));
    });

    test('foto inválida é recusada e não entra no rascunho', () {
      final ctrl = read().controller;
      expect(
        ctrl.adicionarFoto(Uint8List.fromList([1, 2, 3])),
        FalhaValidacaoFoto.formatoNaoSuportado,
      );
      expect(read().state.fotos, isEmpty);
      expect(read().state.sujo, isFalse);
    });

    test('foto acima do total de 45 MiB é recusada', () {
      final ctrl = read().controller;
      for (var i = 0; i < 4; i++) {
        expect(
          ctrl.adicionarFoto(jpegComTamanhoParaTestes(maxBytesPorFoto)),
          isNull,
        );
      }
      expect(
        ctrl.adicionarFoto(jpegComTamanhoParaTestes(maxBytesPorFoto)),
        FalhaValidacaoFoto.totalExcedido,
      );
      expect(read().state.fotos, hasLength(4));
    });

    test('removerFoto tira só a foto indicada e mantém a localização', () {
      final ctrl = read().controller
        ..definirLocalizacao(gps, 10)
        ..adicionarFoto(jpegParaTestes(1))
        ..adicionarFoto(jpegParaTestes(2))
        ..adicionarFoto(jpegParaTestes(3))
        ..removerFoto(1);
      expect(read().state.fotos, [jpegParaTestes(1), jpegParaTestes(3)]);
      expect(read().state.coordenada, gps);

      ctrl.removerFoto(7);
      ctrl.removerFoto(-1);
      expect(read().state.fotos, hasLength(2));
    });

    test('depois de remover uma, dá para adicionar de novo até 5', () {
      final ctrl = read().controller;
      for (var i = 0; i < 5; i++) {
        ctrl.adicionarFoto(jpegParaTestes(i));
      }
      ctrl.removerFoto(0);
      expect(ctrl.adicionarFoto(jpegParaTestes(8)), isNull);
      expect(read().state.fotos, hasLength(5));
    });

    test('remover a última foto limpa também a localização', () {
      read().controller
        ..definirLocalizacao(gps, 10)
        ..definirCategoria(categoria)
        ..adicionarFoto(foto)
        ..removerFoto(0);
      final s = read().state;
      expect(s.fotos, isEmpty);
      expect(s.coordenada, isNull);
      expect(s.categoria, categoria);
    });

    test('completo exige ao menos uma foto', () {
      final ctrl = read().controller
        ..definirCategoria(categoria)
        ..definirDescricao('Buraco')
        ..definirLocalizacao(gps, 10);
      expect(read().state.completo, isFalse);
      ctrl.adicionarFoto(foto);
      expect(read().state.completo, isTrue);
      ctrl.removerFoto(0);
      expect(read().state.completo, isFalse);
    });

    test('a lista do estado não pode ser alterada por fora', () {
      read().controller.adicionarFoto(foto);
      expect(() => read().state.fotos.add(foto), throwsUnsupportedError);
    });
  });
}

/// Rascunho montado só com [ReportDraftState.coordenada] (sem leitura de GPS
/// guardada à parte).
class _SoCoordenada extends ReportDraftController {
  @override
  ReportDraftState build() => const ReportDraftState(
    coordenada: Coordenada(latitude: -30.0346, longitude: -51.2177),
  );
}

/// Atalho de leitura do controller e do estado no [ProviderContainer].
class ReportDraftStateReader {
  ReportDraftStateReader(this._container);

  final ProviderContainer _container;

  ReportDraftController get controller =>
      _container.read(reportDraftControllerProvider.notifier);
  ReportDraftState get state => _container.read(reportDraftControllerProvider);
}
