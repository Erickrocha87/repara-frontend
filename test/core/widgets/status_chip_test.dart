// Phase 1 widget tests for StatusChip: enum -> label/color mapping, custom
// presentation label, semantics, contrast and large text scale.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/app/theme/app_theme.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/core/widgets/status_chip.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';

const _expectedLabels = <StatusDemanda, String>{
  StatusDemanda.aberta: 'Aberta',
  StatusDemanda.emAndamento: 'Em andamento',
  StatusDemanda.resolvida: 'Resolvida',
  StatusDemanda.rejeitada: 'Rejeitada',
};

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  double textScale = 1.0,
}) {
  return tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: Scaffold(body: Center(child: child)),
        ),
      ),
    ),
  );
}

/// The pill is the only [Container] of the chip with a rounded [BoxDecoration];
/// the dot is a circle.
Finder _pillFinder() {
  return find.descendant(
    of: find.byType(StatusChip),
    matching: find.byWidgetPredicate(
      (widget) =>
          widget is Container &&
          widget.decoration is BoxDecoration &&
          (widget.decoration! as BoxDecoration).borderRadius != null,
    ),
  );
}

double _contrastRatio(Color foreground, Color background) {
  final foregroundLuminance = foreground.computeLuminance();
  final backgroundLuminance = background.computeLuminance();
  final lighter = math.max(foregroundLuminance, backgroundLuminance);
  final darker = math.min(foregroundLuminance, backgroundLuminance);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  test('statusSemanticLabel covers every status with its pt-BR label', () {
    expect({
      for (final s in StatusDemanda.values) s: statusSemanticLabel(s),
    }, _expectedLabels);
  });

  testWidgets('maps all four statuses to their default labels', (
    WidgetTester tester,
  ) async {
    for (final entry in _expectedLabels.entries) {
      await _pump(tester, StatusChip(status: entry.key));

      expect(
        find.text(entry.value),
        findsOneWidget,
        reason: 'status ${entry.key}',
      );
    }
  });

  testWidgets('accepts a presentation label override', (
    WidgetTester tester,
  ) async {
    await _pump(
      tester,
      const StatusChip(status: StatusDemanda.emAndamento, label: 'Em análise'),
    );

    expect(find.text('Em análise'), findsOneWidget);
    expect(find.text('Em andamento'), findsNothing);
  });

  testWidgets('exposes the status through semantics', (
    WidgetTester tester,
  ) async {
    final handle = tester.ensureSemantics();

    for (final entry in _expectedLabels.entries) {
      await _pump(tester, StatusChip(status: entry.key));

      expect(
        find.bySemanticsLabel('Status: ${entry.value}'),
        findsOneWidget,
        reason: 'status ${entry.key}',
      );
    }

    handle.dispose();
  });

  testWidgets('rendered foreground/background contrast is at least 4.5:1', (
    WidgetTester tester,
  ) async {
    for (final entry in _expectedLabels.entries) {
      await _pump(tester, StatusChip(status: entry.key));

      final container = tester.widget<Container>(_pillFinder());
      final decoration = container.decoration;
      expect(decoration, isA<BoxDecoration>());
      final background = (decoration! as BoxDecoration).color;
      expect(background, isNotNull);

      final text = tester.widget<Text>(find.text(entry.value));
      final foreground = text.style?.color;
      expect(foreground, isNotNull);

      expect(
        _contrastRatio(foreground!, background!),
        greaterThanOrEqualTo(4.5),
        reason: 'status ${entry.key}',
      );
    }
  });

  testWidgets('uses the design palette for Aberta and Em andamento (AC-3)', (
    WidgetTester tester,
  ) async {
    const prototypeColors = <StatusDemanda, (Color, Color)>{
      StatusDemanda.aberta: (Color(0xFFFCEFD6), Color(0xFF8A4B00)),
      StatusDemanda.emAndamento: (Color(0xFFE3ECFB), Color(0xFF1C4FA6)),
    };

    for (final entry in prototypeColors.entries) {
      await _pump(tester, StatusChip(status: entry.key));

      final container = tester.widget<Container>(_pillFinder());
      final decoration = container.decoration! as BoxDecoration;
      final text = tester.widget<Text>(find.text(_expectedLabels[entry.key]!));

      expect(
        decoration.color,
        entry.value.$1,
        reason: 'background ${entry.key}',
      );
      expect(
        text.style?.color,
        entry.value.$2,
        reason: 'foreground ${entry.key}',
      );
    }
  });

  testWidgets('draws a dot in the status foreground color before the label', (
    WidgetTester tester,
  ) async {
    await _pump(tester, const StatusChip(status: StatusDemanda.resolvida));

    final dot = tester.widget<Container>(
      find.descendant(
        of: find.byType(StatusChip),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Container &&
              widget.decoration is BoxDecoration &&
              (widget.decoration! as BoxDecoration).shape == BoxShape.circle,
        ),
      ),
    );
    final decoration = dot.decoration! as BoxDecoration;

    expect(decoration.color, ReparaColors.statusResolvedForeground);
    expect(
      tester.getSize(
        find.byWidgetPredicate(
          (widget) =>
              widget is Container &&
              widget.decoration is BoxDecoration &&
              (widget.decoration! as BoxDecoration).shape == BoxShape.circle,
        ),
      ),
      const Size.square(ReparaSizes.statusChipDot),
    );
  });

  testWidgets('keeps the 24 px minimum height', (WidgetTester tester) async {
    await _pump(tester, const StatusChip(status: StatusDemanda.aberta));

    expect(
      tester.getSize(find.byType(StatusChip)).height,
      greaterThanOrEqualTo(ReparaSizes.statusChipHeight),
    );
  });

  testWidgets('does not overflow at 2.0 text scale on a 360x640 screen', (
    WidgetTester tester,
  ) async {
    tester.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _pump(
      tester,
      const StatusChip(status: StatusDemanda.emAndamento),
      textScale: 2.0,
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('Em andamento'), findsOneWidget);
  });
}
