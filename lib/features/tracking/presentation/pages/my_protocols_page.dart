import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:repara/app/router/app_routes.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/core/formatting/codigo_protocolo.dart';
import 'package:repara/core/widgets/app_empty_view.dart';
import 'package:repara/core/widgets/primary_button.dart';
import 'package:repara/core/widgets/surface_card.dart';
import 'package:repara/features/map/application/map_origin_controller.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/tracking/application/tracking_providers.dart';

/// Aba "Meus protocolos": os códigos enviados NESTA sessão, do mais recente
/// para o mais antigo (AC-20).
///
/// - A lista é só em memória (A-7): some ao fechar o app. A tela avisa isso, e
///   o estado vazio explica que, sem cadastro, o código é a única forma de
///   acompanhar uma ocorrência.
/// - O código é do próprio usuário, então aparece inteiro (fonte tabular); o
///   leitor de tela o soletra caractere a caractere.
/// - Tocar num código abre o Acompanhamento em tela cheia (`push` no navigator
///   raiz): voltar retorna a esta lista.
class MyProtocolsPage extends ConsumerWidget {
  const MyProtocolsPage({super.key});

  static const registerKey = Key('protocols-register');
  static const noticeKey = Key('protocols-session-notice');

  static const String title = 'Meus protocolos';
  static const String emptyTitle = 'Nenhum protocolo ainda';
  static const String emptyMessage =
      'Como o registro é anônimo, o código do protocolo é a única forma de '
      'acompanhar uma ocorrência. Os códigos ficam guardados só nesta sessão '
      'e somem quando você fecha o app.';
  static const String registerLabel = 'Registrar ocorrência';
  static const String sessionNotice =
      'Esta lista some quando você fecha o app. Anote os códigos que quiser '
      'acompanhar depois.';
  static const String protocolLabel = 'Protocolo';

  /// Chave do card do protocolo [codigo].
  static Key itemKey(String codigo) => ValueKey('protocol-item-$codigo');

  /// Começa um NOVO registro, como o "Registrar" do mapa: descarta rascunho e
  /// envio velhos antes da captura. Suspende também a leitura do mapa: o `go`
  /// ativa a aba do mapa por baixo do fluxo, que assina a sua localização
  /// (AC-12).
  void _registrar(BuildContext context, WidgetRef ref) {
    ref.read(mapOriginControllerProvider.notifier).suspenderParaRegistro();
    ref.read(reportDraftControllerProvider.notifier).descartar();
    ref.read(reportSubmissionControllerProvider.notifier).reiniciar();
    context.go(AppRoutes.reportCapture);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final codigos = ref.watch(meusProtocolosProvider);

    if (codigos.isEmpty) {
      return Scaffold(
        backgroundColor: ReparaColors.canvas,
        body: AppEmptyView(
          icon: Icons.receipt_long_outlined,
          title: emptyTitle,
          message: emptyMessage,
          action: PrimaryButton(
            key: registerKey,
            variant: PrimaryButtonVariant.flow,
            label: registerLabel,
            icon: Icons.add,
            onPressed: () => _registrar(context, ref),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: ReparaColors.canvas,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(ReparaSpacing.md),
          children: [
            Semantics(
              header: true,
              child: Text(
                title,
                style: Theme.of(context).textTheme.headlineLarge,
              ),
            ),
            const SizedBox(height: ReparaSpacing.xs),
            const _SessionNotice(),
            const SizedBox(height: ReparaSpacing.md),
            for (final codigo in codigos) ...[
              _ProtocolTile(
                key: itemKey(codigo),
                codigo: codigo,
                onTap: () => context.push(AppRoutes.protocolo(codigo)),
              ),
              const SizedBox(height: ReparaSpacing.sm),
            ],
          ],
        ),
      ),
    );
  }
}

class _SessionNotice extends StatelessWidget {
  const _SessionNotice();

  @override
  Widget build(BuildContext context) {
    return Row(
      key: MyProtocolsPage.noticeKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: ReparaSizes.inlineIconTopInset),
          child: Icon(
            Icons.info_outline,
            size: ReparaSizes.iconXs,
            color: ReparaColors.inkMuted,
          ),
        ),
        const SizedBox(width: ReparaSpacing.xs),
        Expanded(
          child: Text(
            MyProtocolsPage.sessionNotice,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: ReparaColors.inkMuted),
          ),
        ),
      ],
    );
  }
}

class _ProtocolTile extends StatelessWidget {
  const _ProtocolTile({super.key, required this.codigo, required this.onTap});

  final String codigo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      label: rotuloSemanticoCodigo(codigo),
      hint: 'Abre o acompanhamento',
      onTap: onTap,
      excludeSemantics: true,
      child: SurfaceCard(
        onTap: onTap,
        child: Row(
          children: [
            const Icon(
              Icons.receipt_long_outlined,
              color: ReparaColors.brandPrimary,
            ),
            const SizedBox(width: ReparaSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    MyProtocolsPage.protocolLabel.toUpperCase(),
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: ReparaColors.inkMuted,
                      letterSpacing: ReparaSizes.sectionLabelLetterSpacing,
                    ),
                  ),
                  Text(
                    codigo,
                    style: ReparaTypography.title.copyWith(
                      color: ReparaColors.brandInk,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: ReparaColors.inkMuted),
          ],
        ),
      ),
    );
  }
}
