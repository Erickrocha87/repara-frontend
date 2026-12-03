import 'package:flutter_test/flutter_test.dart';

import 'package:repara/features/map/domain/resumo_de_grupo.dart';

void main() {
  group('resumoDeCategorias', () {
    test('conta por categoria e ordena por quantidade decrescente', () {
      final r = resumoDeCategorias(
        ['ESGOTO', 'BURACO', 'BURACO', 'DEJETO', 'BURACO', 'ESGOTO'],
        nomes: const {'BURACO': 'Buraco', 'ESGOTO': 'Esgoto'},
      );
      expect(r, const [
        ParcelaDeCategoria(codigo: 'BURACO', nome: 'Buraco', quantidade: 3),
        ParcelaDeCategoria(codigo: 'ESGOTO', nome: 'Esgoto', quantidade: 2),
        ParcelaDeCategoria(codigo: 'DEJETO', nome: 'DEJETO', quantidade: 1),
      ]);
    });

    test('empate segue BURACO, ESGOTO, POSTE_CAIDO, DEJETO e depois '
        'desconhecidos por código', () {
      final r = resumoDeCategorias([
        'ZETA',
        'DEJETO',
        'ALFA',
        'POSTE_CAIDO',
        'ESGOTO',
        'BURACO',
      ]);
      expect(r.map((p) => p.codigo), [
        'BURACO',
        'ESGOTO',
        'POSTE_CAIDO',
        'DEJETO',
        'ALFA',
        'ZETA',
      ]);
    });

    test('independe da ordem da entrada', () {
      final a = resumoDeCategorias(['DEJETO', 'BURACO', 'DEJETO', 'ESGOTO']);
      final b = resumoDeCategorias(['ESGOTO', 'DEJETO', 'BURACO', 'DEJETO']);
      expect(a, b);
    });

    test('lista vazia', () {
      expect(resumoDeCategorias(const []), isEmpty);
    });
  });

  group('arcosDoAnel', () {
    ParcelaDeCategoria p(String c, int q) =>
        ParcelaDeCategoria(codigo: c, nome: c, quantidade: q);

    test('uma categoria fecha o círculo sem separador', () {
      expect(arcosDoAnel([p('BURACO', 4)]), const [
        ArcoDoAnel(codigo: 'BURACO', inicioGraus: 0, varreduraGraus: 360),
      ]);
    });

    test('proporcional, a partir do topo, com 2° de separador', () {
      // Protótipo: 4 categorias iguais → 0–88, 90–178, 180–268, 270–358.
      final arcos = arcosDoAnel([
        p('BURACO', 1),
        p('POSTE_CAIDO', 1),
        p('ESGOTO', 1),
        p('DEJETO', 1),
      ]);
      expect(arcos.map((a) => a.inicioGraus), [0, 90, 180, 270]);
      expect(arcos.map((a) => a.varreduraGraus), [88, 88, 88, 88]);
    });

    test('3 para 2 divide 216° e 144°', () {
      final arcos = arcosDoAnel([p('BURACO', 3), p('ESGOTO', 2)]);
      expect(arcos[0].inicioGraus, 0);
      expect(arcos[0].varreduraGraus, closeTo(214, 1e-9));
      expect(arcos[1].inicioGraus, closeTo(216, 1e-9));
      expect(arcos[1].varreduraGraus, closeTo(142, 1e-9));
    });

    test('sem parcelas, sem arcos', () {
      expect(arcosDoAnel(const []), isEmpty);
    });
  });
}
