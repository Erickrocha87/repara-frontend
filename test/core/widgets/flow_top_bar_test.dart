import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/app/theme/app_theme.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/core/widgets/flow_top_bar.dart';
import 'package:repara/core/widgets/step_badge.dart';

import '../../helpers/test_screen.dart';

Future<void> _pump(WidgetTester tester, Widget child) {
  return tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(body: SafeArea(child: child)),
    ),
  );
}

void main() {
  testWidgets('back button fires onBack', (tester) async {
    var backs = 0;
    await _pump(tester, FlowTopBar(onBack: () => backs += 1));

    await tester.tap(find.byTooltip('Voltar'));

    expect(backs, 1);
  });

  testWidgets('back button is announced as "Voltar"', (tester) async {
    final handle = tester.ensureSemantics();

    await _pump(tester, FlowTopBar(onBack: () {}));

    final data = tester
        .getSemantics(find.byType(IconButton))
        .getSemanticsData();
    expect(data.flagsCollection.isButton, isTrue);
    expect('${data.label}|${data.tooltip}', contains('Voltar'));

    handle.dispose();
  });

  testWidgets('back button is at least 48 dp', (tester) async {
    await _pump(tester, FlowTopBar(onBack: () {}));

    final size = tester.getSize(find.byType(IconButton));
    expect(size.width, greaterThanOrEqualTo(ReparaSizes.minTouchTarget));
    expect(size.height, greaterThanOrEqualTo(ReparaSizes.minTouchTarget));
  });

  testWidgets('meets the tap target guidelines', (tester) async {
    final handle = tester.ensureSemantics();

    await _pump(tester, FlowTopBar(title: 'Detalhes', onBack: () {}));

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

    handle.dispose();
  });

  testWidgets('shows the optional title and trailing step badge', (
    tester,
  ) async {
    await _pump(
      tester,
      FlowTopBar(
        title: 'Detalhes',
        trailing: const StepBadge(
          current: 2,
          total: 3,
          tone: StepBadgeTone.light,
        ),
        onBack: () {},
      ),
    );

    expect(find.text('Detalhes'), findsOneWidget);
    expect(find.text('2 de 3'), findsOneWidget);
  });

  testWidgets('omits title and trailing when not provided', (tester) async {
    await _pump(tester, FlowTopBar(onBack: () {}));

    expect(find.byType(Text), findsNothing);
    expect(find.byType(StepBadge), findsNothing);
  });

  testWidgets('has no overflow at 1.3 text scale on 360x640', (tester) async {
    useTestScreen(tester, size: kSmallPhoneScreen, textScale: 1.3);
    await _pump(
      tester,
      FlowTopBar(
        title: 'Detalhes da ocorrência com um título bem comprido',
        trailing: const StepBadge(
          current: 2,
          total: 3,
          tone: StepBadgeTone.light,
        ),
        onBack: () {},
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('2 de 3'), findsOneWidget);
  });
}
