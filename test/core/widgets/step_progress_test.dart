import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/app/theme/app_theme.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/core/widgets/step_progress.dart';

import '../../helpers/test_screen.dart';

Future<void> _pump(WidgetTester tester, Widget child) {
  return tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Padding(padding: const EdgeInsets.all(16), child: child),
      ),
    ),
  );
}

Color? _segmentColor(WidgetTester tester, int index) {
  final box = tester.widget<DecoratedBox>(
    find.byKey(ValueKey<String>('step-progress-segment-$index')),
  );
  return (box.decoration as BoxDecoration).color;
}

void main() {
  testWidgets('fills the segments up to the current step (2 of 3)', (
    tester,
  ) async {
    await _pump(tester, const StepProgress(current: 2));

    expect(_segmentColor(tester, 1), ReparaColors.brandPrimary);
    expect(_segmentColor(tester, 2), ReparaColors.brandPrimary);
    expect(_segmentColor(tester, 3), ReparaColors.border);
  });

  testWidgets('renders one segment per step', (tester) async {
    await _pump(tester, const StepProgress(current: 1, total: 4));

    for (var i = 1; i <= 4; i++) {
      expect(
        find.byKey(ValueKey<String>('step-progress-segment-$i')),
        findsOneWidget,
      );
    }
    expect(
      find.byKey(const ValueKey<String>('step-progress-segment-5')),
      findsNothing,
    );
  });

  testWidgets('is announced as "Etapa 2 de 3"', (tester) async {
    final handle = tester.ensureSemantics();

    await _pump(tester, const StepProgress(current: 2));

    expect(find.bySemanticsLabel('Etapa 2 de 3'), findsOneWidget);

    handle.dispose();
  });

  testWidgets('segments use the progress height token', (tester) async {
    await _pump(tester, const StepProgress(current: 2));

    expect(
      tester.getSize(find.byType(StepProgress)).height,
      ReparaSizes.stepProgressHeight,
    );
  });

  testWidgets('has no overflow at 1.3 text scale on 360x640', (tester) async {
    useTestScreen(tester, size: kSmallPhoneScreen, textScale: 1.3);
    await _pump(tester, const StepProgress(current: 2));

    expect(tester.takeException(), isNull);
  });

  test('rejects out-of-range steps', () {
    expect(() => StepProgress(current: 0), throwsAssertionError);
    expect(() => StepProgress(current: 4), throwsAssertionError);
  });
}
