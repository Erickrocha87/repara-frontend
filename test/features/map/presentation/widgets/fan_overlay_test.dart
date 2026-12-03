import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/features/map/presentation/widgets/fan_overlay.dart';

import '../../../../helpers/test_screen.dart';

/// Margem que o leque deixa nas bordas da área visível.
const _margem = 8.0;

const _codigos = ['BURACO', 'ESGOTO', 'DEJETO', 'POSTE_CAIDO'];

List<MembroDoLeque> _oitoLongos() => [
  for (var i = 1; i <= 8; i++)
    MembroDoLeque(
      id: 'm$i',
      codigoCategoria: _codigos[i % _codigos.length],
      nomeCategoria: 'Categoria com um nome bem comprido número $i',
      relatos: 10 * i + 7,
    ),
];

void main() {
  group('FanOverlay.layoutPara: largura das pílulas', () {
    testWidgets('8 membros com nomes longos e contagens de 2+ dígitos numa '
        'área de 360 dp: limita a largura, cabe na área e não sobrepõe', (
      tester,
    ) async {
      useTestScreen(tester, size: kSmallPhoneScreen);
      final membros = _oitoLongos();
      final area = const Rect.fromLTWH(0, 110, 360, 450);

      // As larguras naturais sozinhas não caberiam: o laço precisa encolher.
      for (final m in membros) {
        expect(
          FanOverlay.larguraNatural(m),
          greaterThan(FanOverlay.larguraMaximaDaPilula),
        );
      }

      final layout = FanOverlay.layoutPara(
        centro: area.center,
        membros: membros,
        area: area,
      );
      expect(layout.posicoes, hasLength(8));
      for (final p in layout.posicoes) {
        expect(p.caixa.largura, lessThan(FanOverlay.larguraMaximaDaPilula));
        expect(
          p.caixa.largura,
          greaterThanOrEqualTo(FanOverlay.larguraMinimaDaPilula),
        );
      }

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: kSmallPhoneScreen,
              disableAnimations: true,
            ),
            child: Scaffold(
              body: Stack(
                children: [
                  Positioned.fill(
                    child: FanOverlay(
                      centro: area.center,
                      membros: membros,
                      areaVisivel: area,
                      onEscolher: (_) {},
                      onFechar: () {},
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final dentro = area.deflate(_margem);
      final caixas = <Rect>[
        for (final m in membros)
          tester.getRect(find.byKey(FanOverlay.pilulaKey(m.id))),
      ];
      for (final c in caixas) {
        expect(c.left, greaterThanOrEqualTo(dentro.left - 0.001));
        expect(c.right, lessThanOrEqualTo(dentro.right + 0.001));
        expect(c.top, greaterThanOrEqualTo(dentro.top - 0.001));
        expect(c.bottom, lessThanOrEqualTo(dentro.bottom + 0.001));
      }
      for (var i = 0; i < caixas.length; i++) {
        for (var j = i + 1; j < caixas.length; j++) {
          final inter = caixas[i].intersect(caixas[j]);
          expect(
            inter.width <= 0 || inter.height <= 0,
            isTrue,
            reason: 'pílulas ${membros[i].id} e ${membros[j].id} se sobrepõem',
          );
        }
      }

      for (final m in membros) {
        final nome = tester.renderObject<RenderParagraph>(
          find.text(m.nomeCategoria),
        );
        expect(nome.didExceedMaxLines, isTrue, reason: m.id);
        // A contagem aparece inteira.
        expect(find.text('${m.relatos}'), findsOneWidget);
      }
    });
  });
}
