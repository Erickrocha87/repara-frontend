import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/app/theme/app_theme.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/core/widgets/demo_badge.dart';

import '../../helpers/test_screen.dart';

Future<void> _pump(WidgetTester tester, Widget child) {
  return tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(body: Center(child: child)),
    ),
  );
}

void main() {
  testWidgets('shows the "Demonstração" text', (tester) async {
    await _pump(tester, const DemoBadge());

    expect(find.text('Demonstração'), findsOneWidget);
  });

  testWidgets('is announced as "Dados de demonstração"', (tester) async {
    final handle = tester.ensureSemantics();

    await _pump(tester, const DemoBadge());

    expect(find.bySemanticsLabel('Dados de demonstração'), findsOneWidget);
    // The visible text is replaced by the richer label for screen readers.
    expect(find.bySemanticsLabel('Demonstração'), findsNothing);

    handle.dispose();
  });

  testWidgets('uses the muted surface, border and ink-muted tokens', (
    tester,
  ) async {
    await _pump(tester, const DemoBadge());

    final box = tester.widget<DecoratedBox>(
      find.descendant(
        of: find.byType(DemoBadge),
        matching: find.byType(DecoratedBox),
      ),
    );
    final decoration = box.decoration as BoxDecoration;
    expect(decoration.color, ReparaColors.surfaceMuted);
    expect(decoration.border, isNotNull);

    final text = tester.widget<Text>(find.text('Demonstração'));
    expect(text.style?.color, ReparaColors.inkMuted);
  });

  testWidgets('grows with the text scale and does not overflow', (
    tester,
  ) async {
    useTestScreen(tester, size: kSmallPhoneScreen, textScale: 1.3);
    await _pump(tester, const DemoBadge());
    final scaled = tester.getSize(find.byType(DemoBadge));

    useTestScreen(tester, size: kSmallPhoneScreen);
    await _pump(tester, const DemoBadge());
    final normal = tester.getSize(find.byType(DemoBadge));

    expect(tester.takeException(), isNull);
    expect(scaled.height, greaterThan(normal.height));
    expect(scaled.width, greaterThan(normal.width));
  });

  testWidgets('wraps instead of overflowing in a narrow parent', (
    tester,
  ) async {
    useTestScreen(tester, size: kSmallPhoneScreen, textScale: 1.3);
    await _pump(tester, const SizedBox(width: 60, child: DemoBadge()));

    expect(tester.takeException(), isNull);
  });
}
