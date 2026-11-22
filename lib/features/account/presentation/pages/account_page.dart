import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:repara/app/router/app_routes.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/core/widgets/primary_button.dart';
import 'package:repara/core/widgets/surface_card.dart';
import 'package:repara/features/account/application/account_providers.dart';
import 'package:repara/features/account/application/acesso_controller.dart';
import 'package:repara/features/account/presentation/widgets/google_button.dart';
import 'package:repara/features/tracking/application/tracking_providers.dart';

/// Aba "Conta" (design m10, "Conta (sem cadastro)").
///
/// Mostra o estado anônimo: o que existe sem conta e o que uma conta traria.
/// Nada aqui é funcional além de informar: o login com Google e "levar os
/// registros" dependem de autenticação, que não existe (contrato UNKNOWN), então
/// os controles aparecem DESABILITADOS e o texto diz que ainda não estão
/// disponíveis. Não coleta nem guarda dado pessoal.
///
/// Dentro do app o estado é sempre [AcessoSessao.anonimo] (a entrada o
/// define antes do mapa); [AcessoSessao.naoIniciado] só aparece se a rota for
/// montada sem o redirecionamento de entrada, e oferece voltar a ela.
class AccountPage extends ConsumerWidget {
  const AccountPage({super.key});

  static const googleKey = Key('conta-google');
  static const carryKey = Key('conta-levar-registros');
  static const backToEntryKey = Key('conta-voltar-entrada');

  static const String title = 'Conta';
  static const String anonymousTitle = 'Você está sem conta';
  static const String anonymousHelp =
      'Seus protocolos ficam só neste aparelho, enquanto o app estiver aberto.';
  static const String benefits =
      'Com uma conta, seus registros ficariam com você mesmo se trocar de '
      'celular. Continuar sem conta segue sendo possível.';
  static const String googleLabel = GoogleButton.label;
  static const String unavailable =
      'Entrar com Google e criar conta ainda não estão disponíveis nesta '
      'versão de demonstração.';
  static const String carryHelp =
      'Eles passam a aparecer na sua conta. Os códigos continuam valendo.';
  static const String notStartedTitle = 'Você ainda não escolheu como entrar';
  static const String backToEntryLabel = 'Voltar para a entrada';

  /// Rótulo de "levar registros" com o plural certo (design: "Levar os 4
  /// registros deste aparelho").
  static String carryLabel(int registros) => switch (registros) {
    0 => 'Levar os registros deste aparelho',
    1 => 'Levar o registro deste aparelho',
    _ => 'Levar os $registros registros deste aparelho',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final acesso = ref.watch(acessoControllerProvider);
    final registros = ref.watch(meusProtocolosProvider).length;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: ReparaColors.canvas,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(ReparaSpacing.lg),
          children: [
            Semantics(
              header: true,
              child: Text(title, style: textTheme.displayLarge),
            ),
            const SizedBox(height: ReparaSpacing.lg),
            switch (acesso) {
              AcessoSessao.anonimo => _CartaoAnonimo(registros: registros),
              AcessoSessao.naoIniciado => const _CartaoNaoIniciado(),
            },
          ],
        ),
      ),
    );
  }
}

class _CartaoAnonimo extends StatelessWidget {
  const _CartaoAnonimo({required this.registros});

  final int registros;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SurfaceCard(
          padding: const EdgeInsets.all(ReparaSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const ExcludeSemantics(
                    child: CircleAvatar(
                      radius: 26,
                      backgroundColor: ReparaColors.canvas,
                      foregroundColor: ReparaColors.inkFaint,
                      child: Icon(Icons.person_outline, size: 28),
                    ),
                  ),
                  const SizedBox(width: ReparaSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AccountPage.anonymousTitle,
                          style: textTheme.titleMedium,
                        ),
                        const SizedBox(height: ReparaSpacing.xxs),
                        Text(
                          AccountPage.anonymousHelp,
                          style: ReparaTypography.bodySmall.copyWith(
                            color: ReparaColors.inkFaint,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: ReparaSpacing.md),
              Text(
                AccountPage.benefits,
                style: ReparaTypography.body.copyWith(
                  color: ReparaColors.inkMuted,
                ),
              ),
              const SizedBox(height: ReparaSpacing.md),
              // Sem fluxo de login: desabilitado, nunca finge entrar.
              const GoogleButton(key: AccountPage.googleKey, onPressed: null),
              const SizedBox(height: ReparaSpacing.sm),
              Text(
                AccountPage.unavailable,
                style: ReparaTypography.bodySmall.copyWith(
                  color: ReparaColors.inkFaint,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: ReparaSpacing.md),
        SurfaceCard(
          padding: const EdgeInsets.symmetric(
            horizontal: ReparaSpacing.sm,
            vertical: ReparaSpacing.xs,
          ),
          child: CheckboxListTile(
            key: AccountPage.carryKey,
            value: false,
            // Desabilitado: levar registros exige uma conta, que não existe.
            onChanged: null,
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: Text(
              AccountPage.carryLabel(registros),
              style: textTheme.titleMedium,
            ),
            subtitle: Text(
              AccountPage.carryHelp,
              style: ReparaTypography.bodySmall.copyWith(
                color: ReparaColors.inkFaint,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CartaoNaoIniciado extends StatelessWidget {
  const _CartaoNaoIniciado();

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      padding: const EdgeInsets.all(ReparaSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            AccountPage.notStartedTitle,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: ReparaSpacing.md),
          PrimaryButton(
            key: AccountPage.backToEntryKey,
            variant: PrimaryButtonVariant.outline,
            label: AccountPage.backToEntryLabel,
            expand: true,
            onPressed: () => context.go(AppRoutes.entrar),
          ),
        ],
      ),
    );
  }
}
