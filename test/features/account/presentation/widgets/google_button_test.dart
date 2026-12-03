// Tests for GoogleButton: official G logo, white background and states.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/features/account/presentation/widgets/google_button.dart';
import 'package:repara/features/account/presentation/widgets/google_g_logo.dart';

Widget _host(Widget child) => MaterialApp(
  home: Scaffold(body: Center(child: child)),
);

void main() {
  testWidgets('shows the official G logo instead of a Material icon', (
    tester,
  ) async {
    await tester.pumpWidget(_host(GoogleButton(onPressed: () {})));
    expect(find.byType(GoogleGLogo), findsOneWidget);
    expect(find.byIcon(Icons.login), findsNothing);
    expect(find.text(GoogleButton.label), findsOneWidget);
  });

  testWidgets('button background is white', (tester) async {
    await tester.pumpWidget(_host(GoogleButton(onPressed: () {})));
    final button = tester.widget<OutlinedButton>(find.byType(OutlinedButton));
    final bg = button.style!.backgroundColor!.resolve(<WidgetState>{});
    expect(bg, ReparaColors.surface);
  });

  testWidgets('logo is excluded from semantics; label still announced', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_host(GoogleButton(onPressed: () {})));
    expect(find.bySemanticsLabel(GoogleButton.label), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(GoogleGLogo),
        matching: find.byType(ExcludeSemantics),
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('disabled button keeps the logo, dimmed but not recolored', (
    tester,
  ) async {
    await tester.pumpWidget(_host(const GoogleButton(onPressed: null)));
    final logo = tester.widget<GoogleGLogo>(find.byType(GoogleGLogo));
    expect(logo.opacity, lessThan(1));
  });

  testWidgets('in progress shows the indicator in place of the logo', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(GoogleButton(onPressed: () {}, emAndamento: true)),
    );
    expect(find.byType(GoogleGLogo), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text(GoogleButton.loadingLabel), findsOneWidget);
  });
}
