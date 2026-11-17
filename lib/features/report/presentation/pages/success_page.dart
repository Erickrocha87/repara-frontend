import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:repara/app/router/app_routes.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/core/widgets/demo_badge.dart';
import 'package:repara/core/widgets/primary_button.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';

/// Tela 05 do fluxo de registro: Protocolo (sucesso do envio).
///
/// - Sem seta de voltar e sem back automático (M-2): o voltar do sistema leva
///   ao mapa, exatamente como "Voltar ao mapa".
/// - Mostra a frase da variante (somado a uma demanda existente ou nova), o
///   código mock `REP-DEMO-NNNNNN` e o aviso de registro anônimo. Os números e
///   o código vêm do mock (A-3): a frase leva `DemoBadge` (R-2). Não há opt-in
///   de e-mail (A-4).
/// - O resultado é lido UMA vez ao entrar: limpar o envio ao sair não pode
///   trocar o conteúdo da tela durante a transição. Sem resultado (AC-19) a
///   tela só leva ao mapa, sem exibir nada.
/// - O rascunho (foto e coordenadas) e o resultado são limpos ao sair por
///   qualquer caminho: "Voltar ao mapa", voltar do sistema, "Acompanhar
///   demanda" e, por segurança, no `dispose`.
/// - A limpeza também roda ao INICIAR um novo fluxo (os botões "Registrar" do
///   mapa descartam rascunho e envio antes da captura), então um resultado ou
///   rascunho velho nunca vaza para o fluxo seguinte. Não se limpa no
///   `initState` desta tela: a Detalhes empilhada abaixo reconstruiria vazia e
///   redirecionaria.
/// - "Acompanhar demanda" usa `go`: a pilha do registro é substituída e voltar
///   do acompanhamento cai em Meus protocolos (ADR-004).
/// - Privacidade: nada é logado; o código só vai ao clipboard por ação
///   explícita do usuário ("Copiar código"). O clipboard não é marcado como
///   sensível (ADR-004).
class SuccessPage extends ConsumerStatefulWidget {
  const SuccessPage({super.key});

  static const codeKey = Key('success-code');
  static const copyKey = Key('success-copy');
  static const trackKey = Key('success-track');
  static const backToMapKey = Key('success-back-to-map');

  static const String title = 'Registro enviado';
  static const String sentenceNew = 'Seu relato abriu uma nova demanda.';
  static const String protocolLabel = 'Protocolo de acompanhamento';
  static const String copyLabel = 'Copiar código';
  static const String copiedLabel = 'Código copiado';
  static const String copyFailedMessage =
      'Não foi possível copiar. Anote o código acima.';
  static const String anonymousNotice =
      'Como o registro foi anônimo, este código é a única forma de '
      'acompanhar a demanda. ';
  static const String anonymousEmphasis = 'Guarde-o.';
  static const String trackLabel = 'Acompanhar demanda';
  static const String backToMapLabel = 'Voltar ao mapa';

  /// Tempo em que o botão mostra "Código copiado".
  static const Duration copiedDuration = Duration(milliseconds: 2200);

  /// Frase de quem somou o relato a uma demanda existente ([relatos] é o total
  /// depois deste envio).
  static String sentenceJoined(int relatos) {
    final total = relatos == 1
        ? 'Agora há 1 relato.'
        : 'Agora são $relatos relatos.';
    return 'Seu relato foi somado a uma demanda que já existia. $total';
  }

  /// Rótulo lido por leitores de tela: caractere a caractere, para o código
  /// não ser lido como uma palavra.
  static String codeSemanticLabel(String codigo) {
    final partes = codigo
        .split('')
        .map((c) => c == '-' ? 'traço' : c)
        .join(' ');
    return 'Código do protocolo: $partes';
  }

  @override
  ConsumerState<SuccessPage> createState() => _SuccessPageState();
}

class _SuccessPageState extends ConsumerState<SuccessPage> {
  late final ResultadoEnvio? _resultado;
  late final ProviderContainer _container;

  Timer? _timer;
  bool _copiado = false;
  bool _falhaAoCopiar = false;
  bool _limpo = false;

  @override
  void initState() {
    super.initState();
    // Guardado para a limpeza pós-dispose, quando o `ref` do widget já não vale.
    _container = ProviderScope.containerOf(context, listen: false);
    _resultado = ref.read(resultadoEnvioProvider);
    if (_resultado == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          context.go(AppRoutes.map);
        }
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    // Rede de segurança: qualquer saída da tela descarta foto, coordenadas e o
    // resultado. Sem resultado a tela é só um redirect e não toca no rascunho.
    // Providers não podem ser alterados durante o ciclo de vida de um widget,
    // então a limpeza roda logo depois do frame.
    if (_resultado != null && !_limpo) {
      scheduleMicrotask(_limparAposDispose);
    }
    super.dispose();
  }

  void _limpar() {
    if (_limpo) {
      return;
    }
    _limpo = true;
    _container.read(reportSubmissionControllerProvider.notifier).reiniciar();
    _container.read(reportDraftControllerProvider.notifier).descartar();
  }

  /// Limpeza depois do dispose da tela (microtask).
  ///
  /// O Riverpod não expõe publicamente se o `ProviderContainer` já foi
  /// descartado (`disposed` é interno): ele lança `StateError` ao ler um
  /// provider depois disso. Isso só acontece no encerramento do app (ou ao
  /// desmontar o `ProviderScope` junto com a tela), quando já não há o que
  /// limpar. Por isso o `catch` envolve APENAS as duas leituras de provider de
  /// `_limpar` e só captura `StateError`; qualquer outro erro continua
  /// propagando. O fluxo normal limpa antes de sair (botões e map_page).
  void _limparAposDispose() {
    try {
      _limpar();
    } on StateError {
      // Container já descartado: nada a limpar.
    }
  }

  void _voltarAoMapa() {
    _limpar();
    context.go(AppRoutes.map);
  }

  void _acompanhar(String codigo) {
    _limpar();
    context.go(AppRoutes.protocolo(codigo));
  }

  Future<void> _copiar(String codigo) async {
    try {
      await Clipboard.setData(ClipboardData(text: codigo));
      // Qualquer falha (não só PlatformException: canal ausente, plugin em
      // outra plataforma) vira a mensagem curada; o erro cru não é exibido.
    } on Object {
      if (mounted) {
        _timer?.cancel();
        setState(() {
          _copiado = false;
          _falhaAoCopiar = true;
        });
      }
      return;
    }
    if (!mounted) {
      return;
    }
    _timer?.cancel();
    setState(() {
      _copiado = true;
      _falhaAoCopiar = false;
    });
    _timer = Timer(SuccessPage.copiedDuration, () {
      if (mounted) {
        setState(() => _copiado = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final resultado = _resultado;
    if (resultado == null) {
      return const Scaffold(backgroundColor: ReparaColors.surface);
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _voltarAoMapa();
        }
      },
      child: Scaffold(
        backgroundColor: ReparaColors.surface,
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    ReparaSpacing.lg,
                    ReparaSpacing.xxl,
                    ReparaSpacing.lg,
                    ReparaSpacing.md,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _SuccessIcon(),
                      const SizedBox(height: ReparaSpacing.lg),
                      _Headline(resultado: resultado),
                      const SizedBox(height: ReparaSpacing.lg),
                      _CodeCard(
                        codigo: resultado.codigoRastreio,
                        copiado: _copiado,
                        onCopy: () =>
                            unawaited(_copiar(resultado.codigoRastreio)),
                        falhaAoCopiar: _falhaAoCopiar,
                      ),
                      const SizedBox(height: ReparaSpacing.md),
                      const _AnonymousNotice(),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  ReparaSpacing.lg,
                  ReparaSpacing.sm,
                  ReparaSpacing.lg,
                  ReparaSpacing.lg,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PrimaryButton(
                      key: SuccessPage.trackKey,
                      variant: PrimaryButtonVariant.flow,
                      label: SuccessPage.trackLabel,
                      expand: true,
                      onPressed: () => _acompanhar(resultado.codigoRastreio),
                    ),
                    const SizedBox(height: ReparaSpacing.sm),
                    PrimaryButton(
                      key: SuccessPage.backToMapKey,
                      variant: PrimaryButtonVariant.outline,
                      label: SuccessPage.backToMapLabel,
                      expand: true,
                      onPressed: _voltarAoMapa,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SuccessIcon extends StatelessWidget {
  const _SuccessIcon();

  @override
  Widget build(BuildContext context) {
    return const ExcludeSemantics(
      child: Center(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: ReparaColors.brandSoft,
            shape: BoxShape.circle,
          ),
          child: Padding(
            padding: EdgeInsets.all(ReparaSpacing.sm),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: ReparaColors.success,
                shape: BoxShape.circle,
              ),
              child: Padding(
                padding: EdgeInsets.all(ReparaSpacing.md),
                child: Icon(
                  Icons.check,
                  size: ReparaSizes.iconSuccess,
                  color: ReparaColors.onBrand,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Headline extends StatelessWidget {
  const _Headline({required this.resultado});

  final ResultadoEnvio resultado;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final frase = resultado.somadoAExistente
        ? SuccessPage.sentenceJoined(resultado.relatosTotais)
        : SuccessPage.sentenceNew;
    return Column(
      children: [
        Semantics(
          header: true,
          child: Text(
            SuccessPage.title,
            textAlign: TextAlign.center,
            style: textTheme.headlineLarge,
          ),
        ),
        const SizedBox(height: ReparaSpacing.xs),
        Text(
          frase,
          textAlign: TextAlign.center,
          style: textTheme.bodyMedium?.copyWith(color: ReparaColors.inkMuted),
        ),
        const SizedBox(height: ReparaSpacing.xs),
        const DemoBadge(),
      ],
    );
  }
}

class _CodeCard extends StatelessWidget {
  const _CodeCard({
    required this.codigo,
    required this.copiado,
    required this.falhaAoCopiar,
    required this.onCopy,
  });

  final String codigo;
  final bool copiado;
  final bool falhaAoCopiar;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: ReparaColors.brandInk,
        borderRadius: BorderRadius.circular(ReparaRadii.lg),
      ),
      child: Padding(
        padding: const EdgeInsets.all(ReparaSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              SuccessPage.protocolLabel.toUpperCase(),
              textAlign: TextAlign.center,
              style: textTheme.labelMedium?.copyWith(
                color: ReparaColors.brandSoft,
                letterSpacing: ReparaSizes.sectionLabelLetterSpacing,
              ),
            ),
            const SizedBox(height: ReparaSpacing.sm),
            Semantics(
              container: true,
              label: SuccessPage.codeSemanticLabel(codigo),
              excludeSemantics: true,
              child: SelectableText(
                codigo,
                key: SuccessPage.codeKey,
                textAlign: TextAlign.center,
                style: ReparaTypography.h1.copyWith(
                  color: ReparaColors.onBrand,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(height: ReparaSpacing.md),
            OutlinedButton(
              key: SuccessPage.copyKey,
              onPressed: onCopy,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, ReparaSizes.minTouchTarget),
                foregroundColor: ReparaColors.onBrand,
                side: const BorderSide(color: ReparaColors.brandSoft),
              ),
              // O rótulo troca dentro do botão e a região viva faz o leitor de
              // tela anunciar "Código copiado".
              child: Semantics(
                liveRegion: true,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      copiado ? Icons.check : Icons.copy_outlined,
                      size: ReparaSizes.iconSm,
                    ),
                    const SizedBox(width: ReparaSpacing.xs),
                    Flexible(
                      child: Text(
                        copiado
                            ? SuccessPage.copiedLabel
                            : SuccessPage.copyLabel,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (falhaAoCopiar) ...[
              const SizedBox(height: ReparaSpacing.xs),
              Semantics(
                liveRegion: true,
                child: Text(
                  SuccessPage.copyFailedMessage,
                  textAlign: TextAlign.center,
                  style: textTheme.labelSmall?.copyWith(
                    color: ReparaColors.brandSoft,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AnonymousNotice extends StatelessWidget {
  const _AnonymousNotice();

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall
        ?.copyWith(color: ReparaColors.statusOpenForeground);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: ReparaColors.statusOpenBackground,
        borderRadius: BorderRadius.circular(ReparaRadii.md),
      ),
      child: Padding(
        padding: const EdgeInsets.all(ReparaSpacing.sm),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: ReparaSpacing.xxs / 2),
              child: Icon(
                Icons.warning_amber_outlined,
                size: ReparaSizes.iconXs,
                color: ReparaColors.statusOpenForeground,
              ),
            ),
            const SizedBox(width: ReparaSpacing.xs),
            Expanded(
              child: Text.rich(
                TextSpan(
                  style: style,
                  children: [
                    const TextSpan(text: SuccessPage.anonymousNotice),
                    TextSpan(
                      text: SuccessPage.anonymousEmphasis,
                      style: ReparaTypography.label,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
