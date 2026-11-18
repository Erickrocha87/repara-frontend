// Integração do fluxo de registro (AC-22, AC-24): app real com câmera, GPS e
// galeria substituídos por fakes via override de provider. Os cenários vivem em
// `test/helpers/report_flow_scenarios.dart`, compartilhados com o espelho
// `test/integration_like/report_flow_test.dart`.
//
// Rodar: `flutter test integration_test/report_flow_test.dart -d windows`
// (ou um dispositivo/emulador Android/iOS).
import 'package:integration_test/integration_test.dart';

import '../test/helpers/report_flow_scenarios.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  defineReportFlowScenarios();
}
