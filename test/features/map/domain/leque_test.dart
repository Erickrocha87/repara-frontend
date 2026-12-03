import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

import 'package:repara/features/map/domain/agrupamento.dart';
import 'package:repara/features/map/domain/leque.dart';

const _tela = CaixaEmTela(esquerda: 0, topo: 0, direita: 360, base: 640);
const _meio = PontoEmTela(180, 320);

List<PilulaDoLeque> _pilulas(
  int n, {
  double largura = 120,
  double altura = 36,
}) => [
  for (var i = 0; i < n; i++)
    PilulaDoLeque(id: 'd$i', largura: largura, altura: altura),
];

CaixaEmTela _botao(PontoEmTela c) => CaixaEmTela(
  esquerda: c.x - 24,
  topo: c.y - 24,
  direita: c.x + 24,
  base: c.y + 24,
);

void _semSobreposicao(LayoutDoLeque l) {
  final caixas = [for (final p in l.posicoes) p.caixa];
  for (var i = 0; i < caixas.length; i++) {
    expect(
      caixas[i].sobrepoe(_botao(l.centro)),
      isFalse,
      reason: 'pílula $i sobre o botão central',
    );
    for (var j = i + 1; j < caixas.length; j++) {
      expect(
        caixas[i].sobrepoe(caixas[j]),
        isFalse,
        reason: 'pílulas $i e $j se sobrepõem',
      );
    }
  }
}

double _angulo(PontoEmTela c, PontoEmTela p) =>
    math.atan2(p.y - c.y, p.x - c.x);

void main() {
  group('posicionarLeque', () {
    test('sem pílulas devolve o centro e nenhuma posição', () {
      final l = posicionarLeque(
        centro: _meio,
        pilulas: const [],
        areaVisivel: _tela,
      );
      expect(l.posicoes, isEmpty);
      expect(l.centro, _meio);
    });

    test('uma pílula fica no topo, no raio mínimo', () {
      final l = posicionarLeque(
        centro: _meio,
        pilulas: _pilulas(1),
        areaVisivel: _tela,
      );
      expect(l.raio, raioMinimoDoLeque);
      expect(l.posicoes.single.centro.x, closeTo(180, 1e-9));
      expect(l.posicoes.single.centro.y, closeTo(320 - 94, 1e-9));
      _semSobreposicao(l);
    });

    test('duas pílulas ficam no topo e embaixo, raio mínimo', () {
      final l = posicionarLeque(
        centro: _meio,
        pilulas: _pilulas(2),
        areaVisivel: _tela,
      );
      expect(l.raio, raioMinimoDoLeque);
      expect(l.posicoes[0].centro.y, closeTo(226, 1e-9));
      expect(l.posicoes[1].centro.y, closeTo(414, 1e-9));
      expect(l.posicoes[1].centro.x, closeTo(180, 1e-9));
      _semSobreposicao(l);
    });

    test('ângulos iguais a partir do topo, no sentido horário, por id', () {
      final l = posicionarLeque(
        centro: _meio,
        pilulas: _pilulas(4, largura: 60, altura: 30),
        areaVisivel: _tela,
      );
      final ids = [for (final p in l.posicoes) p.id];
      expect(ids, ['d0', 'd1', 'd2', 'd3']);
      // Tela com y para baixo: topo = -90°, direita = 0°, baixo = 90°.
      final esperados = [-math.pi / 2, 0.0, math.pi / 2, math.pi];
      for (var i = 0; i < 4; i++) {
        final a = _angulo(l.centro, l.posicoes[i].centro);
        final diff = (a - esperados[i]).abs() % (2 * math.pi);
        expect(math.min(diff, 2 * math.pi - diff), lessThan(1e-9));
        final d = math.sqrt(
          math.pow(l.posicoes[i].centro.x - l.centro.x, 2) +
              math.pow(l.posicoes[i].centro.y - l.centro.y, 2),
        );
        expect(d, closeTo(l.raio, 1e-9));
      }
    });

    test('sem sobreposição de 2 a 8 pílulas em 360x640', () {
      for (var n = 2; n <= 8; n++) {
        for (final largura in [48.0, 96.0, 140.0, 180.0]) {
          final l = posicionarLeque(
            centro: _meio,
            pilulas: _pilulas(n, largura: largura),
            areaVisivel: _tela,
          );
          expect(l.posicoes, hasLength(n));
          expect(l.raio, greaterThanOrEqualTo(raioMinimoDoLeque));
          _semSobreposicao(l);
        }
      }
    });

    test('tamanhos diferentes também não se sobrepõem', () {
      final pilulas = [
        for (var i = 0; i < 8; i++)
          PilulaDoLeque(id: 'x$i', largura: 50.0 + 17 * i, altura: 30.0 + i),
      ];
      final l = posicionarLeque(
        centro: _meio,
        pilulas: pilulas,
        areaVisivel: _tela,
      );
      _semSobreposicao(l);
    });

    test('usa o menor raio em que cabe: um a menos sobrepõe', () {
      final pilulas = _pilulas(8, largura: 140);
      final l = posicionarLeque(
        centro: _meio,
        pilulas: pilulas,
        areaVisivel: _tela,
      );
      expect(l.raio, greaterThan(raioMinimoDoLeque));
      final menor = posicionarLeque(
        centro: _meio,
        pilulas: pilulas,
        areaVisivel: _tela,
        raioMinimo: l.raio - 1,
      );
      // Começando 1 dp abaixo, o primeiro raio que cabe é o mesmo.
      expect(menor.raio, l.raio);
    });

    test('respeita a folga entre pílulas', () {
      final l = posicionarLeque(
        centro: _meio,
        pilulas: _pilulas(8, largura: 100),
        areaVisivel: _tela,
        folga: 10,
      );
      final caixas = [
        for (final p in l.posicoes)
          CaixaEmTela(
            esquerda: p.caixa.esquerda - 5,
            topo: p.caixa.topo - 5,
            direita: p.caixa.direita + 5,
            base: p.caixa.base + 5,
          ),
      ];
      for (var i = 0; i < caixas.length; i++) {
        for (var j = i + 1; j < caixas.length; j++) {
          expect(caixas[i].sobrepoe(caixas[j]), isFalse);
        }
      }
    });

    test('determinístico e independente da ordem de entrada', () {
      final pilulas = [
        for (var i = 0; i < 6; i++)
          PilulaDoLeque(id: 'p$i', largura: 60.0 + 10 * i, altura: 36),
      ];
      final a = posicionarLeque(
        centro: _meio,
        pilulas: pilulas,
        areaVisivel: _tela,
      );
      final b = posicionarLeque(
        centro: _meio,
        pilulas: pilulas.reversed.toList(),
        areaVisivel: _tela,
      );
      final c = posicionarLeque(
        centro: _meio,
        pilulas: [...pilulas]..shuffle(math.Random(7)),
        areaVisivel: _tela,
      );
      expect(b.posicoes, a.posicoes);
      expect(c.posicoes, a.posicoes);
      expect(b.centro, a.centro);
      expect(b.raio, a.raio);
    });

    test('perto da borda, desloca o conjunto para dentro da área', () {
      final l = posicionarLeque(
        centro: const PontoEmTela(10, 15),
        pilulas: _pilulas(4, largura: 80),
        areaVisivel: _tela,
      );
      for (final p in l.posicoes) {
        expect(p.caixa.esquerda, greaterThanOrEqualTo(8 - 1e-9));
        expect(p.caixa.topo, greaterThanOrEqualTo(8 - 1e-9));
        expect(p.caixa.direita, lessThanOrEqualTo(352 + 1e-9));
      }
      // O botão central vai junto e as distâncias se mantêm.
      expect(l.centro.x, greaterThan(10));
      expect(l.centro.y, greaterThan(15));
      _semSobreposicao(l);
    });

    test('perto da borda inferior direita, desloca para cima e esquerda', () {
      final l = posicionarLeque(
        centro: const PontoEmTela(355, 635),
        pilulas: _pilulas(3, largura: 80),
        areaVisivel: _tela,
        margem: 0,
      );
      for (final p in l.posicoes) {
        expect(p.caixa.direita, lessThanOrEqualTo(360 + 1e-9));
        expect(p.caixa.base, lessThanOrEqualTo(640 + 1e-9));
      }
      expect(l.centro.x + 24, lessThanOrEqualTo(360 + 1e-9));
      expect(l.centro.y + 24, lessThanOrEqualTo(640 + 1e-9));
    });

    test('longe das bordas, o centro não se move', () {
      final l = posicionarLeque(
        centro: _meio,
        pilulas: _pilulas(3, largura: 60),
        areaVisivel: _tela,
      );
      expect(l.centro, _meio);
    });

    test(
      'área visível com deslocamento (ex.: abaixo da busca) é respeitada',
      () {
        const area = CaixaEmTela(
          esquerda: 0,
          topo: 120,
          direita: 360,
          base: 560,
        );
        final l = posicionarLeque(
          centro: const PontoEmTela(180, 130),
          pilulas: _pilulas(5, largura: 70),
          areaVisivel: area,
        );
        for (final p in l.posicoes) {
          expect(p.caixa.topo, greaterThanOrEqualTo(128 - 1e-9));
        }
      },
    );

    test('conjunto mais largo que a área fica centralizado nela', () {
      final l = posicionarLeque(
        centro: const PontoEmTela(20, 320),
        pilulas: _pilulas(8, largura: 180),
        areaVisivel: _tela,
      );
      final esquerda = l.posicoes.map((p) => p.caixa.esquerda).reduce(math.min);
      final direita = l.posicoes.map((p) => p.caixa.direita).reduce(math.max);
      expect(direita - esquerda, greaterThan(344));
      expect((esquerda + direita) / 2, closeTo(180, 1e-9));
      _semSobreposicao(l);
    });

    test('ids repetidos ou tamanhos não positivos lançam ArgumentError', () {
      expect(
        () => posicionarLeque(
          centro: _meio,
          pilulas: const [
            PilulaDoLeque(id: 'a', largura: 50, altura: 30),
            PilulaDoLeque(id: 'a', largura: 60, altura: 30),
          ],
          areaVisivel: _tela,
        ),
        throwsArgumentError,
      );
      expect(
        () => posicionarLeque(
          centro: _meio,
          pilulas: const [PilulaDoLeque(id: 'a', largura: 0, altura: 30)],
          areaVisivel: _tela,
        ),
        throwsArgumentError,
      );
    });
  });
}
