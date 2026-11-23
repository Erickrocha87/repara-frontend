import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/report/presentation/widgets/foto_miniaturas.dart';

import '../../../../helpers/fotos_para_testes.dart';

void main() {
  Future<void> pump(
    WidgetTester tester, {
    required VoidCallback? onAdicionar,
    List<int> marcas = const [1],
    void Function(int)? onRemover,
  }) {
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FotoMiniaturas(
            fotos: [for (final m in marcas) jpegParaTestes(m)],
            onRemover: onRemover ?? (_) {},
            onAdicionar: onAdicionar,
          ),
        ),
      ),
    );
  }

  testWidgets('botão adicionar expõe rótulo, papel e ação de toque', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var toques = 0;
    await pump(tester, onAdicionar: () => toques++);

    final data = tester
        .getSemantics(find.byKey(FotoMiniaturas.addKey))
        .getSemanticsData();
    expect(data.label, 'Adicionar foto');
    expect(data.hasAction(SemanticsAction.tap), isTrue);
    expect(data.flagsCollection.isButton, isTrue);

    tester.semantics.tap(find.semantics.byLabel('Adicionar foto'));
    expect(toques, 1);
    handle.dispose();
  });

  testWidgets('botão adicionar desabilitado não tem ação de toque', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pump(tester, onAdicionar: () {});
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: FotoMiniaturas(
            fotos: [],
            onRemover: _noop,
            onAdicionar: _noop0,
            enabled: false,
          ),
        ),
      ),
    );

    final data = tester
        .getSemantics(find.byKey(FotoMiniaturas.addKey))
        .getSemanticsData();
    expect(data.hasAction(SemanticsAction.tap), isFalse);
    handle.dispose();
  });

  testWidgets('botão remover expõe ação de toque e dispara o callback', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    int? removida;
    await pump(tester, onAdicionar: () {}, onRemover: (i) => removida = i);

    final data = tester
        .getSemantics(find.byKey(FotoMiniaturas.removerKey(0)))
        .getSemanticsData();
    expect(data.hasAction(SemanticsAction.tap), isTrue);

    await tester.tap(find.byKey(FotoMiniaturas.removerKey(0)));
    expect(removida, 0);
    handle.dispose();
  });
}

void _noop(int _) {}

void _noop0() {}
