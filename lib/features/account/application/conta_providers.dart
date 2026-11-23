import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repara/core/config/app_config_providers.dart';
import 'package:repara/core/session/session_providers.dart';
import 'package:repara/features/account/application/conta_controller.dart';
import 'package:repara/features/account/data/google_sign_in_id_token_gateway.dart';
import 'package:repara/features/account/data/google_sign_in_plugin_gateway.dart';
import 'package:repara/features/account/data/http_conta_repository.dart';
import 'package:repara/features/account/domain/conta_repository.dart';
import 'package:repara/features/account/domain/google_id_token_gateway.dart';

/// Repositório da conta. `null` no modo mock: não há backend nem conta.
final contaRepositoryProvider = Provider<ContaRepository?>((ref) {
  if (ref.watch(appConfigProvider).mockMode) return null;
  return HttpContaRepository(
    cliente: ref.watch(authenticatedClientProvider),
    sessao: ref.watch(sessionManagerProvider),
  );
});

/// Flag local "sessão vinculada" (`null`: ilegível ou modo mock). Só a página
/// da conta em erro o observa, para oferecer "Sair da conta" mesmo sem o
/// perfil carregado.
final contaVinculadaNoAparelhoProvider = FutureProvider.autoDispose<bool?>((
  ref,
) async {
  final repositorio = ref.watch(contaRepositoryProvider);
  if (repositorio == null) return null;
  return repositorio.vinculadaNoAparelho();
});

/// Fonte do ID token do Google: o adapter real (`google_sign_in`) só no modo
/// real e com `GOOGLE_CLIENT_ID`; senão `null` e o botão Google fica
/// desabilitado, para nunca parecer funcional sem ser. Os testes o
/// sobrescrevem com um fake.
final googleIdTokenGatewayProvider = Provider<GoogleIdTokenGateway?>((ref) {
  final config = ref.watch(appConfigProvider);
  if (config.mockMode) return null;
  final clientId = config.googleClientId;
  if (clientId == null || clientId.isEmpty) return null;
  return GoogleSignInIdTokenGateway(
    plugin: const GoogleSignInPluginGatewayReal(),
    serverClientId: clientId,
  );
});

/// Ação do botão "Continuar com o Google". `null` (botão desabilitado) no modo
/// mock, sem `GOOGLE_CLIENT_ID` ou sem [googleIdTokenGatewayProvider]. O
/// progresso e as falhas ficam em `vinculoGoogleControllerProvider`.
final vincularGoogleProvider = Provider<Future<void> Function()?>((ref) {
  final config = ref.watch(appConfigProvider);
  if (config.mockMode) return null;
  final clientId = config.googleClientId;
  if (clientId == null || clientId.isEmpty) return null;
  if (ref.watch(googleIdTokenGatewayProvider) == null) return null;
  if (ref.watch(contaRepositoryProvider) == null) return null;
  return () => ref.read(vinculoGoogleControllerProvider.notifier).vincular();
});

/// O botão Google só é habilitado no modo real, com `GOOGLE_CLIENT_ID` e com
/// o fluxo de vínculo disponível.
final googleDisponivelProvider = Provider<bool>((ref) {
  final config = ref.watch(appConfigProvider);
  if (config.mockMode) return false;
  final clientId = config.googleClientId;
  if (clientId == null || clientId.isEmpty) return false;
  return ref.watch(vincularGoogleProvider) != null;
});
