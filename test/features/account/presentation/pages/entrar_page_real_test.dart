// Tela Entrar no modo real (T16): sem texto de demonstração.
import 'package:flutter_test/flutter_test.dart';
import 'package:repara/core/config/app_config.dart';
import 'package:repara/core/config/app_config_providers.dart';
import 'package:repara/features/account/application/acesso_controller.dart';
import 'package:repara/features/account/presentation/pages/entrar_page.dart';

import '../../../../helpers/pump_app.dart';
import '../../../../helpers/test_screen.dart';

void main() {
  testWidgets('modo real: ajuda e aviso do Google sem a palavra demonstração', (
    tester,
  ) async {
    useTestScreen(tester);
    await pumpApp(
      tester,
      acesso: AcessoSessao.naoIniciado,
      overrides: [
        appConfigProvider.overrideWithValue(
          const AppConfig(mockMode: false, mockScenario: MockScenario.success),
        ),
      ],
    );
    await tester.pumpAndSettle();

    expect(find.text(EntrarPage.helpReal), findsOneWidget);
    await tester.tap(find.byKey(EntrarPage.googleKey));
    await tester.pump();

    expect(find.text(EntrarPage.googleUnavailableReal), findsOneWidget);
    expect(find.textContaining('demonstração'), findsNothing);
    await unmountApp(tester);
  });
}
