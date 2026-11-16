import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';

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

    test('true — foto opcional não impede submit', () {
      final draft = NovaOcorrenciaDraft(
        categoria: cat,
        descricao: 'Descrição válida',
        localizacao: loc,
        criadoEm: now,
      );
      expect(draft.isReadyToSubmit, isTrue);
    });

    test('false — todos os opcionais ausentes e descricao vazia', () {
      final draft = NovaOcorrenciaDraft(descricao: '', criadoEm: now);
      expect(draft.isReadyToSubmit, isFalse);
    });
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
  });
}
