import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/map/domain/agrupamento.dart';

PontoParaAgrupar p(String id, double x, double y) =>
    PontoParaAgrupar(id: id, x: x, y: y);

/// Representação comparável, independente de identidade de objetos.
List<String> resumo(List<ItemAgrupado> itens) => [
  for (final i in itens)
    switch (i) {
      PinoIsolado() => 'pino:${i.id}@${i.ancora.x},${i.ancora.y}',
      Cluster() =>
        'cluster:${i.ids.join(",")}@${i.centroide.x},${i.centroide.y}',
    },
];

void expectSemSobreposicao(List<ItemAgrupado> itens) {
  for (var i = 0; i < itens.length; i++) {
    for (var j = i + 1; j < itens.length; j++) {
      expect(
        itens[i].limites.sobrepoe(itens[j].limites),
        isFalse,
        reason: '${itens[i].ids} x ${itens[j].ids}',
      );
    }
  }
}

void main() {
  group('agruparPinos', () {
    test('sem pontos devolve lista vazia', () {
      expect(agruparPinos(const []), isEmpty);
    });

    test('um ponto vira pino isolado com a ponta na âncora', () {
      final itens = agruparPinos([p('a', 100, 200)]);

      expect(itens, hasLength(1));
      final pino = itens.single as PinoIsolado;
      expect(pino.id, 'a');
      expect(pino.ids, ['a']);
      expect(pino.limites.esquerda, 72);
      expect(pino.limites.direita, 128);
      expect(pino.limites.topo, 156);
      expect(pino.limites.base, 200);
    });

    test('ancoragem do pino é parâmetro', () {
      const config = ConfigAgrupamento(pinAncoraX: 0, pinAncoraY: 0);
      final pino =
          agruparPinos([p('a', 10, 10)], config: config).single as PinoIsolado;

      expect(pino.limites.esquerda, 10);
      expect(pino.limites.topo, 10);
      expect(pino.limites.direita, 66);
      expect(pino.limites.base, 54);
    });

    test('pontos distantes continuam isolados', () {
      final itens = agruparPinos([
        p('a', 0, 100),
        p('b', 500, 100),
        p('c', 0, 600),
      ]);

      expect(itens.whereType<PinoIsolado>(), hasLength(3));
      expectSemSobreposicao(itens);
    });

    test('caixas que só se tocam nas bordas não se fundem', () {
      // Largura 56: x separados por exatamente 56 apenas encostam.
      final itens = agruparPinos([p('a', 0, 100), p('b', 56, 100)]);

      expect(itens.whereType<PinoIsolado>(), hasLength(2));
    });

    test('pinos sobrepostos viram cluster com centroide médio', () {
      final itens = agruparPinos([p('b', 110, 100), p('a', 100, 100)]);

      final cluster = itens.single as Cluster;
      expect(cluster.ids, ['a', 'b']);
      expect(cluster.centroide.x, 105);
      expect(cluster.centroide.y, 100);
      // 2 itens (<= 9): círculo compacto de 38 centrado no centroide.
      expect(cluster.limites.largura, 38);
      expect(cluster.limites.altura, 38);
      expect(cluster.limites.esquerda, 105 - 19);
      expect(cluster.limites.topo, 100 - 19);
    });

    test('cluster com mais de 9 itens usa o diâmetro de 44', () {
      final itens = agruparPinos([
        for (var i = 0; i < 10; i++)
          p('d${i.toString().padLeft(2, '0')}', 50, 50),
      ]);

      final cluster = itens.single as Cluster;
      expect(cluster.ids, hasLength(10));
      expect(cluster.limites.largura, 44);
    });

    test('cluster com exatamente 9 itens usa o diâmetro de 38', () {
      final itens = agruparPinos([
        for (var i = 0; i < 9; i++) p('d$i', 50, 50),
      ]);

      expect((itens.single as Cluster).limites.largura, 38);
    });

    test('pontos com coordenadas idênticas formam um cluster', () {
      final itens = agruparPinos([p('x', 10, 10), p('y', 10, 10)]);

      final cluster = itens.single as Cluster;
      expect(cluster.ids, ['x', 'y']);
      expect(cluster.centroide, const PontoEmTela(10, 10));
    });

    test(
      'fusão em cadeia: cluster novo que passa a sobrepor outro se funde',
      () {
        // Caixas dos pinos (56x44, ponta no centro da base):
        //   a(0,100)  -> x[-28,28]  y[56,100]
        //   b(20,100) -> x[-8,48]   y[56,100]  (sobrepõe a)
        //   c(0,144)  -> x[-28,28]  y[100,144] (só encosta em a e b)
        // Fusão de a+b: centroide (10,100), círculo de 38 ->
        // x[-9,29] y[81,119], que passa a sobrepor c (y[100,144]).
        final itens = agruparPinos([
          p('a', 0, 100),
          p('b', 20, 100),
          p('c', 0, 144),
        ]);

        final cluster = itens.single as Cluster;
        expect(cluster.ids, ['a', 'b', 'c']);
        expectSemSobreposicao(itens);
      },
    );

    test('resultado não depende da ordem da entrada', () {
      final base = [
        for (var i = 0; i < 40; i++)
          p(
            'id${i.toString().padLeft(2, '0')}',
            (i * 37) % 300 + 0.5,
            (i * 53) % 200 + 100,
          ),
      ];
      final esperado = resumo(agruparPinos(base));

      final aleatorio = Random(7);
      for (var rodada = 0; rodada < 10; rodada++) {
        final embaralhado = [...base]..shuffle(aleatorio);
        expect(resumo(agruparPinos(embaralhado)), esperado);
      }
      expect(resumo(agruparPinos(base.reversed.toList())), esperado);
    });

    test('empates de distância são resolvidos de forma estável', () {
      final base = [
        p('a', 100, 100),
        p('b', 100, 100),
        p('c', 100, 100),
        p('d', 100, 100),
      ];
      final esperado = resumo(agruparPinos(base));

      expect(resumo(agruparPinos(base.reversed.toList())), esperado);
      expect(esperado, hasLength(1));
    });

    test('saída é ordenada pelo menor id de cada item', () {
      final itens = agruparPinos([
        p('z', 900, 900),
        p('m', 0, 0),
        p('m2', 5, 0),
        p('b', 500, 500),
      ]);

      expect([for (final i in itens) i.ids.first], ['b', 'm', 'z']);
    });

    test('propriedade: sem sobreposição e cada id em exatamente um item', () {
      final aleatorio = Random(20261118);
      for (var rodada = 0; rodada < 60; rodada++) {
        final n = 1 + aleatorio.nextInt(80);
        final largura = 200 + aleatorio.nextInt(800);
        final pontos = [
          for (var i = 0; i < n; i++)
            p(
              'p${i.toString().padLeft(3, '0')}',
              aleatorio.nextDouble() * largura,
              aleatorio.nextDouble() * 600,
            ),
        ];

        final itens = agruparPinos(pontos);

        expectSemSobreposicao(itens);
        final vistos = [for (final i in itens) ...i.ids]..sort();
        final entrada = [for (final q in pontos) q.id]..sort();
        expect(vistos, entrada);
      }
    });

    test('200 pontos agrupam em tempo razoável', () {
      final aleatorio = Random(1);
      final pontos = [
        for (var i = 0; i < 200; i++)
          p(
            'p${i.toString().padLeft(3, '0')}',
            aleatorio.nextDouble() * 360,
            aleatorio.nextDouble() * 640,
          ),
      ];

      final relogio = Stopwatch()..start();
      final itens = agruparPinos(pontos);
      relogio.stop();

      expectSemSobreposicao(itens);
      // Limite folgado: só protege contra explosões acidentais de custo.
      expect(relogio.elapsedMilliseconds, lessThan(1000));
    });

    test('400 pontos espalhados numa área de viewport agrupam em tempo '
        'razoável', () {
      final aleatorio = Random(2);
      final pontos = [
        for (var i = 0; i < 400; i++)
          p(
            'p${i.toString().padLeft(3, '0')}',
            aleatorio.nextDouble() * 1200,
            aleatorio.nextDouble() * 2000,
          ),
      ];

      final relogio = Stopwatch()..start();
      final itens = agruparPinos(pontos);
      relogio.stop();

      expectSemSobreposicao(itens);
      // Limite folgado: só protege contra explosões acidentais de custo.
      expect(relogio.elapsedMilliseconds, lessThan(1000));
    });
  });
}
