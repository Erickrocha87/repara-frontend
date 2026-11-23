import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repara/core/config/app_config.dart';

/// Configuração compilada do app. O bootstrap e os testes a sobrescrevem; sem
/// override lê [AppConfig.fromEnvironment] (imutável em runtime).
final appConfigProvider = Provider<AppConfig>((ref) {
  return AppConfig.fromEnvironment();
});
