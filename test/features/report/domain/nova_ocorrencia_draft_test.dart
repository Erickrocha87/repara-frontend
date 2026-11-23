import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';

import '../../../helpers/fotos_para_testes.dart';

void main() {
  final now = DateTime(2025, 1, 15);
  const cat = Categoria(
    id: 1,
    codigo: 'BURACO',
    nome: 'Buraco na Via',
    raioMatchingMetros: 50,
  );
  const loc = Coordenada(latitude: -30.0277, longitude: -51.2287);

  group('NovaOcorrenciaDraft.isReadyToSubmit', () {
    test('true — todos os campos obrigatórios presentes', () {
      final draft = NovaOcorrenciaDraft(
        categoria: cat,
        descricao: 'Buraco grande na esquina',
        localizacao: loc,
        criadoEm: now,
        fotos: [jpegParaTestes()],
      );
      expect(draft.isReadyToSubmit, isTrue);
    });

    test('false — sem categoria', () {
      final draft = NovaOcorrenciaDraft(
        descricao: 'Buraco grande',
        localizacao: loc,
        criadoEm: now,
      );
      expect(draft.isReadyToSubmit, isFalse);
    });

    test('false — sem localização', () {
      final draft = NovaOcorrenciaDraft(
        categoria: cat,
        descricao: 'Buraco grande',
        criadoEm: now,
      );
      expect(draft.isReadyToSubmit, isFalse);
    });

    test('false — descrição vazia', () {
      final draft = NovaOcorrenciaDraft(
        categoria: cat,
        descricao: '',
        localizacao: loc,
        criadoEm: now,
      );
      expect(draft.isReadyToSubmit, isFalse);
    });

    test('false — descrição só com espaços', () {
      final draft = NovaOcorrenciaDraft(
        categoria: cat,
        descricao: '   ',
        localizacao: loc,
        criadoEm: now,
      );
      expect(draft.isReadyToSubmit, isFalse);
    });

    test('false — sem fotos', () {
      final draft = NovaOcorrenciaDraft(
        categoria: cat,
        descricao: 'Descrição válida',
        localizacao: loc,
        criadoEm: now,
      );
      expect(draft.isReadyToSubmit, isFalse);
    });

    test('false — todos os opcionais ausentes e descricao vazia', () {
      final draft = NovaOcorrenciaDraft(descricao: '', criadoEm: now);
      expect(draft.isReadyToSubmit, isFalse);
    });
  });

  test('guarda a lista de fotos e toString só conta, sem expor bytes', () {
    final draft = NovaOcorrenciaDraft(
      descricao: 'desc',
      criadoEm: now,
      fotos: [jpegParaTestes(1), jpegParaTestes(2)],
    );
    expect(draft.fotos, hasLength(2));
    expect(draft.toString(), contains('fotos: 2'));
    expect(draft.toString(), isNot(contains('255')));
    expect(NovaOcorrenciaDraft(descricao: '', criadoEm: now).fotos, isEmpty);
  });

  group('NovaOcorrenciaDraft equality', () {
    test('instâncias com mesmos valores são iguais', () {
      final d1 = NovaOcorrenciaDraft(
        categoria: cat,
        descricao: 'desc',
        localizacao: loc,
        criadoEm: now,
      );
      final d2 = NovaOcorrenciaDraft(
        categoria: cat,
        descricao: 'desc',
        localizacao: loc,
        criadoEm: now,
      );
      expect(d1, equals(d2));
    });

    NovaOcorrenciaDraft comFotos(List<Uint8List> fotos) =>
        NovaOcorrenciaDraft(descricao: 'desc', criadoEm: now, fotos: fotos);

    test('fotos com o mesmo conteúdo são iguais e têm o mesmo hashCode', () {
      final d1 = comFotos([jpegParaTestes(1), jpegParaTestes(2)]);
      final d2 = comFotos([jpegParaTestes(1), jpegParaTestes(2)]);
      expect(d1, equals(d2));
      expect(d1.hashCode, d2.hashCode);
    });

    test('fotos com bytes diferentes não são iguais', () {
      expect(
        comFotos([jpegParaTestes(1)]),
        isNot(equals(comFotos([jpegParaTestes(2)]))),
      );
    });

    test('quantidade diferente de fotos não é igual', () {
      expect(
        comFotos([jpegParaTestes(1)]),
        isNot(equals(comFotos([jpegParaTestes(1), jpegParaTestes(1)]))),
      );
      expect(comFotos(const []), isNot(equals(comFotos([jpegParaTestes()]))));
    });
  });
}
