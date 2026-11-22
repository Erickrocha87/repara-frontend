// Widget tests do campo de busca e do cartão de resultados do mapa (T17).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/features/map/application/map_search_controller.dart';
import 'package:repara/features/map/data/map_tile_source.dart';
import 'package:repara/features/map/domain/geocoding_source.dart';
import 'package:repara/features/map/presentation/widgets/map_search_field.dart';
import 'package:repara/features/map/presentation/widgets/map_search_results.dart';

import '../../../../helpers/fakes/fake_geocoding_source.dart';
import '../../../../helpers/test_screen.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  Size screen = kSmallPhoneScreen,
  double textScale = 1.0,
}) async {
  useTestScreen(tester, size: screen, textScale: textScale);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(ReparaSpacing.md),
            child: Align(alignment: Alignment.topCenter, child: child),
          ),
        ),
      ),
    ),
  );
}

void main() {
  group('MapSearchField', () {
    late TextEditingController texto;
    late FocusNode foco;
    late List<String> mudancas;
    var enviou = 0;
    var limpou = 0;

    Widget campo() => MapSearchField(
      controller: texto,
      focusNode: foco,
      onChanged: mudancas.add,
      onSubmitted: () => enviou++,
      onLimpar: () {
        limpou++;
        texto.clear();
      },
    );

    setUp(() {
      texto = TextEditingController();
      foco = FocusNode();
      mudancas = [];
      enviou = 0;
      limpou = 0;
      addTearDown(texto.dispose);
      addTearDown(foco.dispose);
    });

    testWidgets('tem 52 dp, rótulo semântico e só mostra "limpar" com texto', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, campo());

      expect(
        tester.getSize(find.byType(MapSearchField)).height,
        ReparaSizes.floatingControlSize,
      );
      expect(
        tester.getSemantics(find.byType(TextField)).label,
        contains(MapSearchField.rotulo),
      );
      expect(find.byKey(MapSearchField.clearKey), findsNothing);

      await tester.enterText(find.byType(TextField), 'rua');
      await tester.pump();

      expect(mudancas, ['rua']);
      expect(find.byKey(MapSearchField.clearKey), findsOneWidget);
      expect(
        tester.getSemantics(find.byKey(MapSearchField.clearKey)).label,
        MapSearchField.rotuloLimpar,
      );
      final alvo = tester.getSize(find.byKey(MapSearchField.clearKey));
      expect(alvo.width, greaterThanOrEqualTo(ReparaSizes.minTouchTarget));
      expect(alvo.height, greaterThanOrEqualTo(ReparaSizes.minTouchTarget));
      handle.dispose();
    });

    testWidgets('privacidade: sem sugestões, correção nem aprendizado do '
        'teclado', (tester) async {
      await _pump(tester, campo());

      final campoDeTexto = tester.widget<TextField>(find.byType(TextField));
      expect(campoDeTexto.enableIMEPersonalizedLearning, isFalse);
      expect(campoDeTexto.enableSuggestions, isFalse);
      expect(campoDeTexto.autocorrect, isFalse);
    });

    testWidgets('limpar chama onLimpar e some com o botão', (tester) async {
      await _pump(tester, campo());
      await tester.enterText(find.byType(TextField), 'rua');
      await tester.pump();

      await tester.tap(find.byKey(MapSearchField.clearKey));
      await tester.pump();

      expect(limpou, 1);
      expect(texto.text, isEmpty);
      expect(find.byKey(MapSearchField.clearKey), findsNothing);
    });

    testWidgets('a tecla de busca do teclado chama onSubmitted', (
      tester,
    ) async {
      await _pump(tester, campo());
      await tester.showKeyboard(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'rua');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();

      expect(enviou, 1);
    });

    for (final escala in [1.3, 2.0]) {
      testWidgets('sem overflow em 360x640 com texto $escala x e texto longo', (
        tester,
      ) async {
        await _pump(tester, campo(), textScale: escala);
        await tester.enterText(
          find.byType(TextField),
          'Avenida Senador Salgado Filho, Centro Histórico, Porto Alegre',
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(
          tester.getSize(find.byType(MapSearchField)).height,
          greaterThanOrEqualTo(ReparaSizes.floatingControlSize),
        );
      });
    }
  });

  group('MapSearchResults', () {
    Widget cartao(
      MapSearchState estado, {
      double alturaMaxima = 400,
      ValueChanged<LugarEncontrado>? onEscolher,
      VoidCallback? onTentarDeNovo,
    }) => MapSearchResults(
      estado: estado,
      alturaMaxima: alturaMaxima,
      onEscolher: onEscolher ?? (_) {},
      onTentarDeNovo: onTentarDeNovo ?? () {},
    );

    testWidgets('inativa não desenha nada', (tester) async {
      await _pump(tester, cartao(const BuscaInativa()));
      expect(find.byType(DecoratedBox), findsNothing);
      expect(find.byType(Text), findsNothing);
    });

    testWidgets('carregando', (tester) async {
      await _pump(tester, cartao(const BuscaCarregando()));
      expect(find.text(MapSearchTexts.buscando), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('vazio: "Nenhum lugar encontrado"', (tester) async {
      await _pump(tester, cartao(const BuscaVazia()));
      expect(find.text('Nenhum lugar encontrado'), findsOneWidget);
    });

    testWidgets('erro de cada tipo, com "Tentar de novo" de 48 dp', (
      tester,
    ) async {
      final casos = <GeocodingFailure, String>{
        const GeocodingSemRede(): MapSearchTexts.semRede,
        const GeocodingLimiteExcedido(): MapSearchTexts.limite,
        const GeocodingIndisponivel(): MapSearchTexts.indisponivel,
      };
      for (final MapEntry(key: falha, value: mensagem) in casos.entries) {
        var tentou = 0;
        await _pump(
          tester,
          cartao(BuscaComErro(falha), onTentarDeNovo: () => tentou++),
        );
        expect(find.text(mensagem), findsOneWidget);
        final botao = tester.getSize(find.byKey(MapSearchResults.retryKey));
        expect(botao.height, greaterThanOrEqualTo(ReparaSizes.minTouchTarget));
        await tester.tap(find.byKey(MapSearchResults.retryKey));
        expect(tentou, 1);
      }
    });

    testWidgets('lugares: nome, texto secundário, 48 dp, toque e atribuição', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      LugarEncontrado? escolhido;
      await _pump(
        tester,
        cartao(
          const BuscaComResultados(kLugaresDeTeste),
          onEscolher: (l) => escolhido = l,
        ),
      );

      expect(find.text('Rua da Praia'), findsOneWidget);
      expect(
        find.text('Centro Histórico, Porto Alegre, Rio Grande do Sul'),
        findsOneWidget,
      );
      expect(find.text(kMapTilerAttribution), findsOneWidget);
      for (var i = 0; i < kLugaresDeTeste.length; i++) {
        expect(
          tester.getSize(find.byKey(MapSearchResults.itemKey(i))).height,
          greaterThanOrEqualTo(ReparaSizes.minTouchTarget),
        );
      }
      expect(
        tester.getSemantics(find.byKey(MapSearchResults.itemKey(0))).label,
        'Rua da Praia, Centro Histórico, Porto Alegre, Rio Grande do Sul',
      );

      await tester.tap(find.byKey(MapSearchResults.itemKey(1)));
      expect(escolhido, kLugaresDeTeste[1]);
      handle.dispose();
    });

    for (final escala in [1.3, 2.0]) {
      testWidgets('5 lugares longos em 360x640 com texto $escala x: sem '
          'overflow e rola dentro da altura máxima', (tester) async {
        final lugares = List.generate(
          5,
          (i) => LugarEncontrado(
            nome: 'Avenida Senador Salgado Filho número $i com nome comprido',
            descricao:
                'Centro Histórico, Porto Alegre, Rio Grande do Sul, Brasil',
            coordenada: kLugaresDeTeste.first.coordenada,
          ),
        );
        await _pump(
          tester,
          cartao(BuscaComResultados(lugares), alturaMaxima: 260),
          textScale: escala,
        );

        expect(tester.takeException(), isNull);
        expect(
          tester.getSize(find.byType(MapSearchResults)).height,
          lessThanOrEqualTo(260),
        );
      });
    }
  });
}
