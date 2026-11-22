import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/features/account/application/account_providers.dart';
import 'package:repara/features/account/application/acesso_controller.dart';

void main() {
  test(
    'começa não iniciado e "continuar sem entrar" libera o acesso anônimo',
    () {
      final container = ProviderContainer.test();

      expect(
        container.read(acessoControllerProvider),
        AcessoSessao.naoIniciado,
      );

      container.read(acessoControllerProvider.notifier).continuarSemEntrar();
      expect(container.read(acessoControllerProvider), AcessoSessao.anonimo);

      // Idempotente.
      container.read(acessoControllerProvider.notifier).continuarSemEntrar();
      expect(container.read(acessoControllerProvider), AcessoSessao.anonimo);
    },
  );

  test('é só em memória: um novo container volta a não iniciado', () {
    final primeiro = ProviderContainer.test();
    primeiro.read(acessoControllerProvider.notifier).continuarSemEntrar();

    final segundo = ProviderContainer.test();
    expect(segundo.read(acessoControllerProvider), AcessoSessao.naoIniciado);
  });
}
