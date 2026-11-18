// Espelho de `integration_test/report_flow_test.dart` como widget test: os
// mesmos cenários (AC-22, AC-24) rodam em `flutter test`, portanto nos gates,
// sem depender de plataforma de integration_test.
import '../helpers/report_flow_scenarios.dart';

void main() => defineReportFlowScenarios();
