import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/demands/data/mock/demo_layout.dart';
import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/map/domain/map_projection.dart';
import 'package:repara/features/map/presentation/widgets/demand_marker.dart';

void main() {
  const saoPaulo = Coordenada(latitude: -23.55, longitude: -46.63);
  const raio = 2000.0;

  group('demandasDemonstracaoAoRedor', () {
    test('no centro das fixtures mantém os deslocamentos vezes o fator', () {
      final lista = demandasDemonstracaoAoRedor(kFixturesCentro, raio);
      expect(lista, hasLength(kFixturesDemandas.length));
      for (final d in lista) {
        final original = kFixturesDemandas.firstWhere((f) => f.id == d.id);
        final esperado = offsetMeters(
          origin: kFixturesCentro,
          target: original.posicaoMapa,
        );
        final obtido = offsetMeters(
          origin: kFixturesCentro,
          target: d.posicaoMapa,
        );
        expect(
          obtido.east,
          closeTo(esperado.east * kFatorEspalhamentoDemonstracao, 1e-6),
        );
        expect(
          obtido.north,
          closeTo(esperado.north * kFatorEspalhamentoDemonstracao, 1e-6),
        );
      }
    });

    test('é relativa ao centro: outro centro gera outras posições', () {
      final a = demandasDemonstracaoAoRedor(kFixturesCentro, raio);
      final b = demandasDemonstracaoAoRedor(saoPaulo, raio);
      expect(b, hasLength(a.length));
      final porId = {for (final d in a) d.id: d};
      for (final d in b) {
        expect(d.posicaoMapa, isNot(porId[d.id]!.posicaoMapa));
        // Deslocamento até o centro preservado (mesmos metros, outro lugar).
        final oa = offsetMeters(
          origin: kFixturesCentro,
          target: porId[d.id]!.posicaoMapa,
        );
        final ob = offsetMeters(origin: saoPaulo, target: d.posicaoMapa);
        expect(ob.east, closeTo(oa.east, 1e-6));
        expect(ob.north, closeTo(oa.north, 1e-6));
        expect(distanceMeters(saoPaulo, d.posicaoMapa), lessThan(1000));
      }
    });

    test('mantém categoria, título, status e relatos das fixtures', () {
      for (final d in demandasDemonstracaoAoRedor(saoPaulo, raio)) {
        final f = kFixturesDemandas.firstWhere((x) => x.id == d.id);
        expect(d.categoria, f.categoria);
        expect(d.tituloExibicao, f.tituloExibicao);
        expect(d.status, f.status);
        expect(d.relatos, f.relatos);
      }
    });

    test('filtra por raio', () {
      final todas = demandasDemonstracaoAoRedor(saoPaulo, raio);
      final poucas = demandasDemonstracaoAoRedor(saoPaulo, 300);
      expect(poucas, isNotEmpty);
      expect(poucas.length, lessThan(todas.length));
      expect(poucas.every((d) => d.distanciaMetros <= 300), isTrue);
      expect(demandasDemonstracaoAoRedor(saoPaulo, 0), isEmpty);
    });

    test('distanciaMetros é calculada até o centro', () {
      for (final d in demandasDemonstracaoAoRedor(saoPaulo, raio)) {
        expect(
          d.distanciaMetros,
          closeTo(distanceMeters(saoPaulo, d.posicaoMapa), 1e-6),
        );
      }
    });

    test('ordena da mais próxima à mais distante', () {
      final dist = [
        for (final d in demandasDemonstracaoAoRedor(saoPaulo, raio))
          d.distanciaMetros,
      ];
      expect(dist, orderedEquals([...dist]..sort()));
      expect(dist.first, lessThan(dist.last));
    });

    test('endereço é neutro: nenhum endereço real sai', () {
      final reais = {for (final f in kFixturesDemandas) f.enderecoFormatado};
      for (final d in demandasDemonstracaoAoRedor(saoPaulo, raio)) {
        expect(d.enderecoFormatado, 'Local de demonstração');
        expect(reais, isNot(contains(d.enderecoFormatado)));
      }
    });

    test('ids são estáveis entre chamadas e entre centros', () {
      List<String> ids(Coordenada c) => [
        for (final d in demandasDemonstracaoAoRedor(c, raio)) d.id,
      ];
      expect(ids(saoPaulo), ids(saoPaulo));
      expect(ids(saoPaulo).toSet(), ids(kFixturesCentro).toSet());
      expect(ids(saoPaulo).toSet(), {for (final f in kFixturesDemandas) f.id});
    });

    // AC-17: caixas 56 x 48 (DemandMarker.boxSize), ponta na base central. A
    // caixa de um pino ocupa x em [-28, 28] e y em [-48, 0] em torno da ponta;
    // duas caixas se sobrepõem se |dx| < 56 e |dy| < 48 (px).
    for (final lat in [-60.0, -30.0, 0.0, 30.0, 60.0]) {
      test('AC-17: sem sobreposição de pinos em z16 na latitude $lat', () {
        final centro = Coordenada(latitude: lat, longitude: 10);
        // Metros/pixel do Web Mercator em z16.
        final mpp = 156543.03392 * cos(lat * pi / 180) / pow(2, 16);
        final lista = demandasDemonstracaoAoRedor(centro, raio);
        expect(lista, hasLength(kFixturesDemandas.length));
        final box = DemandMarker.boxSize;
        for (var i = 0; i < lista.length; i++) {
          for (var j = i + 1; j < lista.length; j++) {
            final o = offsetMeters(
              origin: lista[i].posicaoMapa,
              target: lista[j].posicaoMapa,
            );
            final dx = o.east.abs() / mpp;
            final dy = o.north.abs() / mpp;
            expect(
              dx >= box.width || dy >= box.height,
              isTrue,
              reason:
                  '${lista[i].id} x ${lista[j].id}: dx=$dx dy=$dy px (lat $lat)',
            );
          }
        }
      });
    }
  });
}
