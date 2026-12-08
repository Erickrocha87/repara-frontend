import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:repara/app/router/app_routes.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/core/config/app_config_providers.dart';
import 'package:repara/core/widgets/app_error_view.dart';
import 'package:repara/core/widgets/primary_button.dart';
import 'package:repara/core/widgets/surface_card.dart';
import 'package:repara/features/account/application/account_providers.dart';
import 'package:repara/features/account/application/acesso_controller.dart';
import 'package:repara/features/account/application/conta_controller.dart';
import 'package:repara/features/account/application/conta_providers.dart';
import 'package:repara/features/account/presentation/widgets/google_button.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/tracking/application/tracking_providers.dart';
import 'package:repara/features/tracking/presentation/widgets/espera_builder.dart';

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

  // Textos do modo real (sem a palavra "demonstração").
  static const String anonymousHelpReal =
      'Seus registros ficam ligados a este aparelho.';
  static const String benefitsRealComGoogle =
      'Entrar com uma conta Google vincula esta sessão à sua conta. '
      'Continuar sem conta segue sendo possível.';
  static const String benefitsRealSemGoogle =
      'Você pode registrar e acompanhar ocorrências sem conta.';
  static const String unavailableReal =
      'Entrar com Google está indisponível nesta versão.';
  static const String carryHelpReal = 'Ainda não disponível nesta versão.';

  static const Key googleAvisoKey = Key('conta-google-aviso');
  static const Key googleEsperaKey = Key('conta-google-espera');
  static const Key saidaKey = Key('conta-sair');
  static const Key saidaAvisoKey = Key('conta-saida-aviso');
  static const Key saidaRepetirKey = Key('conta-saida-repetir');
  static const Key carregandoKey = Key('conta-carregando');
  static const Key erroKey = Key('conta-erro');

  static const String loadingLabel = 'Carregando sua conta';
  static const String errorTitle = 'Não foi possível carregar sua conta';
  static const String linkedHelp = 'Sua sessão está vinculada a esta conta.';
  static const String signOutLabel = 'Sair da conta';
  static const String signOutNoServer =
      'Você saiu neste aparelho, mas não foi possível encerrar a sessão no '
      'servidor. Ela expira sozinha.';
  static const String signOutIncomplete =
      'Você saiu, mas não foi possível apagar os dados da sessão deste '
      'aparelho.';
  static const String signOutRetryLabel = 'Tentar apagar de novo';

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
    // Contagem vinda do repositório (nunca da lista local da sessão): sem dados
    // carregados, em erro ou com mais páginas, o rótulo fica genérico.
    final carregados = ref.watch(meusRegistrosProvider).value;
    final registros = carregados == null || carregados.temMais
        ? 0
        : carregados.itens.length;
    final textTheme = Theme.of(context).textTheme;
    final real = !ref.watch(appConfigProvider).mockMode;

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
              AcessoSessao.anonimo when real => _ContaReal(
                registros: registros,
              ),
              AcessoSessao.anonimo => _CartaoAnonimo(
                registros: registros,
                real: false,
              ),
              AcessoSessao.naoIniciado => const _CartaoNaoIniciado(),
            },
          ],
        ),
      ),
    );
  }
}

/// Aba Conta no modo real: carrega `GET /me` (só se a sessão está vinculada).
class _ContaReal extends ConsumerWidget {
  const _ContaReal({required this.registros});

  final int registros;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conta = ref.watch(contaControllerProvider);
    final saida = ref.watch(saidaControllerProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (saida is SaidaSemConfirmacaoDoServidor ||
            saida is SaidaIncompleta) ...[
          _AvisoSaida(incompleta: saida is SaidaIncompleta),
          const SizedBox(height: ReparaSpacing.md),
        ],
        conta.when(
          loading: () => Semantics(
            label: AccountPage.loadingLabel,
            child: const Center(
              child: Padding(
                padding: EdgeInsets.all(ReparaSpacing.xl),
                child: CircularProgressIndicator(
                  key: AccountPage.carregandoKey,
                ),
              ),
            ),
          ),
          error: (erro, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppErrorView(
                key: AccountPage.erroKey,
                title: AccountPage.errorTitle,
                message: erro is ReparaFailure
                    ? erro.message
                    : 'Algo deu errado. Tente novamente.',
                onRetry: () => unawaited(
                  ref.read(contaControllerProvider.notifier).recarregar(),
                ),
              ),
              // Conta sem carregar (offline, 429...): quem tem sessão
              // vinculada (ou não sabemos) ainda pode sair.
              if (ref.watch(contaVinculadaNoAparelhoProvider).value != false)
                _SairSemPerfil(saida: saida),
            ],
          ),
          data: (estado) => switch (estado) {
            ContaAnonima() => _CartaoAnonimo(registros: registros, real: true),
            ContaVinculada(:final usuario) => _CartaoVinculado(
              nome: usuario.nome,
              email: usuario.email,
              saida: saida,
            ),
          },
        ),
      ],
    );
  }
}

class _AvisoSaida extends ConsumerWidget {
  const _AvisoSaida({required this.incompleta});

  final bool incompleta;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saindo = ref.watch(saidaControllerProvider) is SaidaEmAndamento;
    return SurfaceCard(
      padding: const EdgeInsets.all(ReparaSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              incompleta
                  ? AccountPage.signOutIncomplete
                  : AccountPage.signOutNoServer,
              key: AccountPage.saidaAvisoKey,
              style: ReparaTypography.bodySmall.copyWith(
                color: ReparaColors.inkMuted,
              ),
            ),
          ),
          if (incompleta) ...[
            const SizedBox(height: ReparaSpacing.md),
            PrimaryButton(
              key: AccountPage.saidaRepetirKey,
              variant: PrimaryButtonVariant.outline,
              label: AccountPage.signOutRetryLabel,
              expand: true,
              isLoading: saindo,
              onPressed: () =>
                  unawaited(ref.read(saidaControllerProvider.notifier).sair()),
            ),
          ],
        ],
      ),
    );
  }
}

/// "Sair da conta" no estado de erro (o perfil não carregou).
class _SairSemPerfil extends ConsumerWidget {
  const _SairSemPerfil({required this.saida});

  final SaidaEstado saida;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final falha = saida is SaidaFalhou ? (saida as SaidaFalhou).falha : null;
    return Padding(
      padding: const EdgeInsets.only(top: ReparaSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (falha != null) ...[
            Semantics(
              liveRegion: true,
              child: Text(
                falha.message,
                key: AccountPage.saidaAvisoKey,
                style: ReparaTypography.bodySmall.copyWith(
                  color: ReparaColors.error,
                ),
              ),
            ),
            const SizedBox(height: ReparaSpacing.sm),
          ],
          PrimaryButton(
            key: AccountPage.saidaKey,
            variant: PrimaryButtonVariant.outline,
            label: AccountPage.signOutLabel,
            expand: true,
            isLoading: saida is SaidaEmAndamento,
            onPressed: () =>
                unawaited(ref.read(saidaControllerProvider.notifier).sair()),
          ),
        ],
      ),
    );
  }
}

class _CartaoVinculado extends ConsumerWidget {
  const _CartaoVinculado({
    required this.nome,
    required this.email,
    required this.saida,
  });

  final String nome;
  final String email;
  final SaidaEstado saida;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final falha = saida is SaidaFalhou ? (saida as SaidaFalhou).falha : null;
    return SurfaceCard(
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
                    Text(nome, style: textTheme.titleMedium),
                    const SizedBox(height: ReparaSpacing.xxs),
                    Text(
                      email,
                      style: ReparaTypography.bodySmall.copyWith(
                        color: ReparaColors.inkMuted,
                      ),
                    ),
                    const SizedBox(height: ReparaSpacing.xxs),
                    Text(
                      AccountPage.linkedHelp,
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
          if (falha != null) ...[
            Semantics(
              liveRegion: true,
              child: Text(
                falha.message,
                key: AccountPage.saidaAvisoKey,
                style: ReparaTypography.bodySmall.copyWith(
                  color: ReparaColors.error,
                ),
              ),
            ),
            const SizedBox(height: ReparaSpacing.sm),
          ],
          PrimaryButton(
            key: AccountPage.saidaKey,
            variant: PrimaryButtonVariant.outline,
            label: AccountPage.signOutLabel,
            expand: true,
            isLoading: saida is SaidaEmAndamento,
            onPressed: () =>
                unawaited(ref.read(saidaControllerProvider.notifier).sair()),
          ),
        ],
      ),
    );
  }
}

class _CartaoAnonimo extends ConsumerWidget {
  const _CartaoAnonimo({required this.registros, required this.real});

  final int registros;
  final bool real;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final googleOk = real && ref.watch(googleDisponivelProvider);
    final acaoGoogle = googleOk ? ref.watch(vincularGoogleProvider) : null;
    final vinculo = ref.watch(vinculoGoogleControllerProvider);
    final falhaGoogle = vinculo is VinculoGoogleFalhou ? vinculo.falha : null;
    final help = real
        ? AccountPage.anonymousHelpReal
        : AccountPage.anonymousHelp;
    final benefits = !real
        ? AccountPage.benefits
        : (googleOk
              ? AccountPage.benefitsRealComGoogle
              : AccountPage.benefitsRealSemGoogle);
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
                          help,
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
                benefits,
                style: ReparaTypography.body.copyWith(
                  color: ReparaColors.inkMuted,
                ),
              ),
              const SizedBox(height: ReparaSpacing.md),
              // Desabilitado salvo no modo real com client id e fluxo de
              // vínculo: nunca finge entrar.
              EsperaBuilder(
                ate: ref.watch(vinculoGoogleEsperaProvider),
                builder: (context, restante) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    GoogleButton(
                      key: AccountPage.googleKey,
                      onPressed: acaoGoogle == null || restante != null
                          ? null
                          : () => unawaited(acaoGoogle()),
                      emAndamento: vinculo is VinculoGoogleEmAndamento,
                    ),
                    if (restante != null) ...[
                      const SizedBox(height: ReparaSpacing.sm),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          textoEspera(restante),
                          key: AccountPage.googleEsperaKey,
                          style: ReparaTypography.bodySmall.copyWith(
                            color: ReparaColors.inkMuted,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (falhaGoogle != null) ...[
                const SizedBox(height: ReparaSpacing.sm),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    falhaGoogle.message,
                    key: AccountPage.googleAvisoKey,
                    style: ReparaTypography.bodySmall.copyWith(
                      color: ReparaColors.error,
                    ),
                  ),
                ),
              ],
              if (acaoGoogle == null) ...[
                const SizedBox(height: ReparaSpacing.sm),
                Text(
                  real ? AccountPage.unavailableReal : AccountPage.unavailable,
                  style: ReparaTypography.bodySmall.copyWith(
                    color: ReparaColors.inkFaint,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: ReparaSpacing.md),
        // Desabilitado também na aparência: sem o fundo branco dos cartões
        // ativos e com o título apagado, para não parecer que dá para tocar.
        DecoratedBox(
          decoration: BoxDecoration(
            color: ReparaColors.surfaceMuted,
            borderRadius: BorderRadius.circular(ReparaRadii.lg),
            border: Border.all(color: ReparaColors.border),
          ),
          child: Padding(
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
                style: textTheme.titleMedium?.copyWith(
                  color: ReparaColors.inkFaint,
                ),
              ),
              subtitle: Text(
                real ? AccountPage.carryHelpReal : AccountPage.carryHelp,
                style: ReparaTypography.bodySmall.copyWith(
                  color: ReparaColors.inkFaint,
                ),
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
