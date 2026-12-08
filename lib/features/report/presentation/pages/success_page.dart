import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:repara/app/router/app_routes.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/core/formatting/codigo_protocolo.dart';
import 'package:repara/core/widgets/copy_code_button.dart';
import 'package:repara/core/widgets/primary_button.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/domain/entities/status_ocorrencia.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';

/// Tela 05 do fluxo de registro: Protocolo (sucesso do envio).
///
/// - Sem seta de voltar e sem back automático (M-2): o voltar do sistema leva
///   ao mapa, exatamente como "Voltar ao mapa".
/// - Mostra a frase escolhida pelo status devolvido no envio, o código
///   (`RPR-XXXX-XXXX`) e "O que acontece agora" (recebido, verificação de
///   demanda igual, atendimento). Nunca mostra "somado" por número de relatos.
///   Não há opt-in de e-mail (A-4).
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
  static const String sentenceReceived =
      'Recebemos seu registro. Vamos verificar se já existe uma demanda igual.';
  static const String sentenceJoined = 'Somado a uma demanda existente.';
  static const String sentenceNew = 'Nova demanda aberta.';
  static const String sentenceReview = 'Em análise pela equipe.';
  static const String protocolLabel = 'Seu código de acompanhamento';
  static const String copyLabel = CopyCodeButton.copyLabel;
  static const String copiedLabel = CopyCodeButton.copiedLabel;
  static const String copyFailedMessage = CopyCodeButton.defaultFailureMessage;
  static const String nextStepsTitle = 'O que acontece agora';
  static const String stepReceivedTitle = 'Recebido';
  static const String stepReceivedText =
      'Fotos e local guardados, sem dados pessoais.';
  static const String stepCheckingTitle =
      'Verificando se já existe uma demanda igual';
  static const String stepCheckingText =
      'Se existir, seu registro soma à demanda e reforça a prioridade.';
  static const String stepCityTitle = 'A prefeitura atende';
  static const String stepCityText =
      'Você acompanha a situação e o protocolo oficial pelo código.';
  static const String trackLabel = 'Acompanhar demanda';
  static const String backToMapLabel = 'Voltar ao mapa';

  /// Tempo em que o botão mostra "Código copiado".
  static const Duration copiedDuration = CopyCodeButton.copiedDuration;

  /// Frase escolhida pelo [status] devolvido no envio. `RECEBIDA`,
  /// `PROCESSANDO` e um valor desconhecido (o servidor pode acrescentar
  /// status) dizem que a verificação ainda vai acontecer.
  static String sentenceFor(StatusOcorrencia status) => switch (status) {
    StatusOcorrencia.associada => sentenceJoined,
    StatusOcorrencia.novaDemanda => sentenceNew,
    StatusOcorrencia.emRevisao => sentenceReview,
    StatusOcorrencia.recebida ||
    StatusOcorrencia.processando ||
    StatusOcorrencia.desconhecido => sentenceReceived,
  };

  /// Rótulo lido por leitores de tela: caractere a caractere, para o código
  /// não ser lido como uma palavra.
  static String codeSemanticLabel(String codigo) =>
      rotuloSemanticoCodigo(codigo);

  @override
  ConsumerState<SuccessPage> createState() => _SuccessPageState();
}

class _SuccessPageState extends ConsumerState<SuccessPage> {
  late final ResultadoEnvio? _resultado;
  late final ProviderContainer _container;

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
    // O backend transforma o relato em demanda de forma assíncrona, depois do
    // 201: o mapa, carregado antes do envio, recarrega ao sair desta tela para
    // mostrar a demanda nova (ou o relato somado). Mantém o filtro ativo.
    // Se o matching ainda não tinha decidido no 201, o mapa volta a atualizar
    // quando ele decidir (a demanda pode não existir ainda neste recarregamento).
    final mapa = _container.read(nearbyDemandsControllerProvider.notifier);
    unawaited(mapa.reload());
    final resultado = _resultado;
    if (resultado != null) {
      unawaited(
        mapa.acompanharEnvio(
          codigo: resultado.codigoRastreio,
          status: resultado.statusOcorrencia,
        ),
      );
    }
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
        backgroundColor: ReparaColors.canvas,
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  // Espaço maior em cima: o conteúdo fica mais perto dos
                  // botões.
                  padding: const EdgeInsets.fromLTRB(
                    ReparaSpacing.lg,
                    ReparaSpacing.xxxl + ReparaSpacing.xl,
                    ReparaSpacing.lg,
                    ReparaSpacing.md,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _SuccessIcon(),
                      const SizedBox(height: ReparaSpacing.md),
                      _Headline(resultado: resultado),
                      const SizedBox(height: ReparaSpacing.xl),
                      _CodeCard(codigo: resultado.codigoRastreio),
                      const SizedBox(height: ReparaSpacing.xl),
                      _ProximosPassos(
                        verificado: switch (resultado.statusOcorrencia) {
                          StatusOcorrencia.associada ||
                          StatusOcorrencia.novaDemanda ||
                          StatusOcorrencia.emRevisao => true,
                          StatusOcorrencia.recebida ||
                          StatusOcorrencia.processando ||
                          StatusOcorrencia.desconhecido => false,
                        },
                      ),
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
                    const SizedBox(height: ReparaSpacing.xxs),
                    // Ação secundária como texto: "Acompanhar demanda" é a
                    // principal.
                    TextButton(
                      key: SuccessPage.backToMapKey,
                      onPressed: _voltarAoMapa,
                      style: TextButton.styleFrom(
                        minimumSize: const Size.fromHeight(
                          ReparaSizes.minTouchTarget,
                        ),
                        foregroundColor: ReparaColors.brandInk,
                      ),
                      child: const Text(SuccessPage.backToMapLabel),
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
    final frase = SuccessPage.sentenceFor(resultado.statusOcorrencia);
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
      ],
    );
  }
}

class _CodeCard extends StatelessWidget {
  const _CodeCard({required this.codigo});

  final String codigo;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: ReparaColors.brandInk,
        borderRadius: BorderRadius.circular(ReparaRadii.lg),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          ReparaSpacing.md,
          ReparaSpacing.md,
          ReparaSpacing.md,
          ReparaSpacing.md,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              SuccessPage.protocolLabel,
              style: textTheme.labelMedium?.copyWith(
                color: ReparaColors.brandSoft,
              ),
            ),
            const SizedBox(height: ReparaSpacing.xs),
            Semantics(
              container: true,
              label: SuccessPage.codeSemanticLabel(codigo),
              excludeSemantics: true,
              child: SelectableText(
                formatarCodigo(codigo),
                key: SuccessPage.codeKey,
                style: ReparaTypography.h1.copyWith(
                  color: ReparaColors.onBrand,
                  fontSize: 30,
                  height: 36 / 30,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(height: ReparaSpacing.sm),
            CopyCodeButton(
              codigo: codigo,
              buttonKey: SuccessPage.copyKey,
              foregroundColor: ReparaColors.brandInk,
              backgroundColor: ReparaColors.surface,
              borderColor: ReparaColors.surface,
              failureColor: ReparaColors.brandSoft,
            ),
          ],
        ),
      ),
    );
  }
}

/// "O que acontece agora": três passos, o primeiro já feito. A verificação de
/// demanda igual aparece feita quando o envio já voltou decidido.
class _ProximosPassos extends StatelessWidget {
  const _ProximosPassos({required this.verificado});

  final bool verificado;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            SuccessPage.nextStepsTitle,
            style: ReparaTypography.title.copyWith(
              color: ReparaColors.ink,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: ReparaSpacing.sm),
        const _Passo(
          estado: _EstadoPasso.feito,
          titulo: SuccessPage.stepReceivedTitle,
          texto: SuccessPage.stepReceivedText,
          linhaFeita: true,
        ),
        _Passo(
          estado: verificado ? _EstadoPasso.feito : _EstadoPasso.atual,
          titulo: SuccessPage.stepCheckingTitle,
          texto: SuccessPage.stepCheckingText,
          linhaFeita: verificado,
        ),
        const _Passo(
          estado: _EstadoPasso.depois,
          titulo: SuccessPage.stepCityTitle,
          texto: SuccessPage.stepCityText,
        ),
      ],
    );
  }
}

enum _EstadoPasso { feito, atual, depois }

class _Passo extends StatelessWidget {
  const _Passo({
    required this.estado,
    required this.titulo,
    required this.texto,
    this.linhaFeita,
  });

  final _EstadoPasso estado;
  final String titulo;
  final String texto;

  /// Cor da linha até o próximo passo; `null` = último passo, sem linha.
  final bool? linhaFeita;

  static const double _marca = 22;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final estadoLido = switch (estado) {
      _EstadoPasso.feito => 'concluído',
      _EstadoPasso.atual => 'em andamento',
      _EstadoPasso.depois => 'a seguir',
    };
    final linha = linhaFeita;
    return Semantics(
      label: '$titulo, $estadoLido. $texto',
      excludeSemantics: true,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Column(
              children: [
                _Marca(estado: estado),
                if (linha != null)
                  Expanded(
                    child: Container(
                      width: 2,
                      color: linha
                          ? ReparaColors.brandPrimary
                          : ReparaColors.borderStrong,
                    ),
                  ),
              ],
            ),
            const SizedBox(width: ReparaSpacing.sm),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  top: 1,
                  bottom: linha == null ? 0 : ReparaSpacing.md,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titulo,
                      style: ReparaTypography.title.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: estado == _EstadoPasso.depois
                            ? ReparaColors.inkMuted
                            : ReparaColors.ink,
                      ),
                    ),
                    const SizedBox(height: ReparaSpacing.xxs / 2),
                    Text(
                      texto,
                      style: textTheme.bodyMedium?.copyWith(
                        color: ReparaColors.inkMuted,
                      ),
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

class _Marca extends StatelessWidget {
  const _Marca({required this.estado});

  final _EstadoPasso estado;

  @override
  Widget build(BuildContext context) {
    const tamanho = _Passo._marca;
    return switch (estado) {
      _EstadoPasso.feito => const DecoratedBox(
        decoration: BoxDecoration(
          color: ReparaColors.brandPrimary,
          shape: BoxShape.circle,
        ),
        child: SizedBox.square(
          dimension: tamanho,
          child: Icon(Icons.check, size: 14, color: ReparaColors.onBrand),
        ),
      ),
      _EstadoPasso.atual => DecoratedBox(
        decoration: BoxDecoration(
          color: ReparaColors.brandSoft,
          shape: BoxShape.circle,
          border: Border.all(color: ReparaColors.brandPrimary, width: 2),
        ),
        child: const SizedBox.square(
          dimension: tamanho,
          child: Center(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: ReparaColors.brandPrimary,
                shape: BoxShape.circle,
              ),
              child: SizedBox.square(dimension: 8),
            ),
          ),
        ),
      ),
      _EstadoPasso.depois => DecoratedBox(
        decoration: BoxDecoration(
          color: ReparaColors.surface,
          shape: BoxShape.circle,
          border: Border.all(color: ReparaColors.borderStrong, width: 2),
        ),
        child: const SizedBox.square(dimension: tamanho),
      ),
    };
  }
}
