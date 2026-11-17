import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:repara/app/router/app_routes.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/core/widgets/app_error_view.dart';
import 'package:repara/core/widgets/app_skeleton.dart';
import 'package:repara/core/widgets/flow_top_bar.dart';
import 'package:repara/core/widgets/primary_button.dart';
import 'package:repara/core/widgets/step_badge.dart';
import 'package:repara/core/widgets/step_progress.dart';
import 'package:repara/features/demands/domain/entities/demanda_semelhante.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/application/report_submission_controller.dart';
import 'package:repara/features/report/application/report_submission_state.dart';
import 'package:repara/features/report/presentation/widgets/similar_demand_card.dart';

/// Tela 04 do fluxo de registro: possível duplicidade (etapa 3 de 3).
///
/// - Ao entrar pede `carregarSemelhantesOuRegistrar()` UMA vez (pós-frame, não
///   no `build`). Com 0 semelhantes o controller já registra como nova e esta
///   tela só mostra "Enviando…" até ir ao sucesso, sem exibir lista vazia.
/// - As semelhantes e os números (relatos, idade, semelhança) são MOCK (A-2):
///   cada card leva `DemoBadge` (R-2).
/// - "É o mesmo problema" (verde) soma o relato à demanda; "Nenhum destes —
///   registrar novo" (âmbar, A-12) abre uma nova. Durante o envio tudo fica
///   desabilitado, inclusive o voltar do sistema (`PopScope`); o repositório é
///   chamado uma única vez (guarda do controller).
/// - Sair (botão, voltar do sistema ou qualquer outro caminho) durante a busca
///   a CANCELA (`cancelarBusca(geração)`), mas só a busca que ESTA instância
///   iniciou: a busca abandonada não registra nada e a de uma visita nova não é
///   afetada. Durante o envio a saída é bloqueada.
/// - Falha ao buscar: erro com "Tentar novamente". Falha ao enviar: banner com
///   "Tentar novamente" sobre a lista; o rascunho fica preservado. Só mensagens
///   curadas de `ReparaFailure` são exibidas.
/// - Sucesso: `pushReplacement` para `/report/success`. A tela de duplicidade
///   sai da pilha (não há "voltar" a um envio já feito; M-2: a Protocolo não
///   tem seta de voltar e volta ao mapa explicitamente).
/// - Guarda (AC-19): rascunho incompleto troca a tela por Detalhes (ou pela
///   captura, se faltar foto ou local). Foto e coordenadas nunca são logadas.
class SimilarDemandsPage extends ConsumerStatefulWidget {
  const SimilarDemandsPage({super.key});

  static const registerNewKey = Key('similar-register-new');
  static const retryKey = Key('similar-retry');
  static const sendingKey = Key('similar-sending');
  static const loadingKey = Key('similar-loading');

  static const String title = 'Possível duplicidade';
  static const String headline = 'Alguém já registrou isto?';
  static const String registerNewLabel = 'Nenhum destes — registrar novo';
  static const String loadingMessage = 'Procurando registros parecidos…';
  static const String sendingMessage = 'Enviando…';
  static const String retryLabel = 'Tentar novamente';
  static const String doubtLead = 'Na dúvida, registre como novo.';
  static const String doubtBody =
      ' Separar dois problemas iguais é melhor do que juntar dois diferentes.';

  @override
  ConsumerState<SimilarDemandsPage> createState() => _SimilarDemandsPageState();
}

class _SimilarDemandsPageState extends ConsumerState<SimilarDemandsPage> {
  /// Rascunho incompleto: a tela foi trocada por Detalhes/captura.
  late final bool _redirecting;

  /// A busca de semelhantes já foi pedida por esta instância. Antes disso o
  /// estado do controller pode ser de uma visita anterior e não é mostrado.
  bool _requested = false;

  bool _navigatedToSuccess = false;

  /// Última lista de semelhantes: o estado do controller não a carrega durante
  /// o envio nem numa falha de envio, mas a tela precisa dela para continuar
  /// exibindo os cards (e permitir "Tentar novamente"). Guardada pelo
  /// `ref.listen` do `build`, não dentro dele.
  List<DemandaSemelhante>? _lista;

  /// Guardado no `initState` para a limpeza pós-dispose, quando o `ref` do
  /// widget já não vale.
  late final ProviderContainer _container;

  @override
  void initState() {
    super.initState();
    _container = ProviderScope.containerOf(context, listen: false);
    final draft = ref.read(reportDraftControllerProvider);
    _redirecting = !draft.completo;
    if (_redirecting) {
      final destino = draft.foto == null || !draft.temLocalizacao
          ? AppRoutes.reportCapture
          : AppRoutes.reportDetails;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          context.pushReplacement(destino);
        }
      });
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      setState(() => _requested = true);
      final atual = ref.read(reportSubmissionControllerProvider);
      if (atual is Enviado) {
        _goToSuccess();
        return;
      }
      _iniciar((controller) => controller.carregarSemelhantesOuRegistrar());
    });
  }

  /// Geração da busca que ESTA instância iniciou (e só dela); nula enquanto
  /// não iniciou nenhuma. Só com ela a saída cancela: o estado
  /// `CarregandoSemelhantes` é igual em todas as visitas, então olhar o estado
  /// sozinho cancelaria a busca de uma visita nova (corrida do dispose da tela
  /// antiga, que roda ao fim da transição de saída).
  int? _geracao;

  /// Dispara [operacao] no controller e guarda a geração que ela iniciou. O
  /// `++_gen` do controller é síncrono, antes do primeiro `await`, então a
  /// diferença antes/depois diz se a operação começou (e não foi ignorada por
  /// já haver outra em andamento, que não é desta instância).
  void _iniciar(Future<void> Function(ReportSubmissionController) operacao) {
    final controller = ref.read(reportSubmissionControllerProvider.notifier);
    final antes = controller.geracao;
    unawaited(operacao(controller));
    final depois = controller.geracao;
    if (depois != antes) {
      _geracao = depois;
    }
  }

  @override
  void dispose() {
    // Rede de segurança: sair por QUALQUER caminho (botão, voltar do sistema,
    // `go` externo, troca de ramo do shell, deep link) durante a busca a
    // cancela. Providers não podem ser alterados durante o ciclo de vida de um
    // widget (o `dispose` roda dentro do build/finalização da árvore), então
    // roda logo depois, num microtask.
    _agendarCancelamento();
    super.dispose();
  }

  /// Agenda o cancelamento da busca que esta instância iniciou, para depois do
  /// frame/dispose atual. Sem busca iniciada (`_geracao` nula: redirecionando
  /// ou antes do pedido pós-frame), não agenda nada. Idempotente: o
  /// `cancelarBusca` ignora geração que já não é a vigente.
  ///
  /// Por que não direto: o `PopScope` pode ser notificado durante o build (ex.:
  /// `go` externo) e o `dispose` nunca pode mutar providers; os dois usam este
  /// caminho único. O pop do `PopScope` cancela já, sem esperar a transição de
  /// saída (o `dispose` só roda ao fim dela, e a busca poderia terminar e
  /// registrar nesse intervalo).
  ///
  /// Usa o container guardado, pois o `ref` do widget já não vale após o
  /// dispose. O Riverpod lança `StateError` ao ler de um `ProviderContainer`
  /// já descartado (encerramento do app), quando não há o que cancelar; o
  /// `catch` envolve só as leituras e só captura `StateError`.
  void _agendarCancelamento() {
    final geracao = _geracao;
    if (geracao == null) {
      return;
    }
    scheduleMicrotask(() {
      try {
        _container
            .read(reportSubmissionControllerProvider.notifier)
            .cancelarBusca(geracao);
      } on StateError {
        // Container já descartado: nada a cancelar.
      }
    });
  }

  bool get _busy {
    final estado = ref.read(reportSubmissionControllerProvider);
    return estado is Enviando || estado is Enviado;
  }

  void _goToSuccess() {
    if (_navigatedToSuccess || !mounted) {
      return;
    }
    _navigatedToSuccess = true;
    context.pushReplacement(AppRoutes.reportSuccess);
  }

  /// Sair durante a busca a cancela: sem isso a operação abandonada terminaria
  /// com 0 semelhantes e registraria a ocorrência sozinha. Durante o envio a
  /// saída é bloqueada (`PopScope`), então só a busca precisa disto. Aqui (toque
  /// do usuário, fora do build) o cancelamento é síncrono.
  void _cancelarBusca() {
    final geracao = _geracao;
    if (geracao == null) {
      return;
    }
    ref
        .read(reportSubmissionControllerProvider.notifier)
        .cancelarBusca(geracao);
  }

  /// Volta a Detalhes, logo abaixo na pilha (push/pop entre etapas).
  void _back() {
    if (_busy) {
      return;
    }
    _cancelarBusca();
    if (context.canPop()) {
      context.pop();
    } else {
      context.pushReplacement(AppRoutes.reportDetails);
    }
  }

  void _sameProblem(String id) {
    unawaited(
      ref
          .read(reportSubmissionControllerProvider.notifier)
          .enviar(demandaExistenteId: id),
    );
  }

  void _registerNew() {
    unawaited(
      ref.read(reportSubmissionControllerProvider.notifier).registrarComoNovo(),
    );
  }

  /// A regra "0 semelhantes registra como novo" vive no controller
  /// (`tentarNovamente` a aplica também ao repetir a busca).
  ///
  /// Repetir a busca é uma operação nova (geração nova): [_iniciar] guarda a
  /// geração para que sair durante o retry também a cancele.
  void _retry() {
    _iniciar((controller) => controller.tentarNovamente());
  }

  @override
  Widget build(BuildContext context) {
    if (_redirecting) {
      return const Scaffold(backgroundColor: ReparaColors.surface);
    }
    ref.listen<ReportSubmissionState>(reportSubmissionControllerProvider, (
      _,
      next,
    ) {
      if (next is Enviado) {
        _goToSuccess();
        return;
      }
      // Antes do primeiro pedido desta tela o estado pode ser de uma visita
      // anterior e não vale.
      if (_requested && next is SemelhantesProntos) {
        _lista = next.semelhantes;
        if (next.semelhantes.isEmpty) {
          // Defesa: o controller já registra como nova com 0 semelhantes. Se
          // um estado vazio chegar aqui sem isso, nunca fica spinner eterno:
          // a guarda do controller ignora a chamada se já está enviando.
          unawaited(
            ref
                .read(reportSubmissionControllerProvider.notifier)
                .registrarComoNovo(),
          );
        }
      }
    });
    final estado = ref.watch(reportSubmissionControllerProvider);
    final categoria = ref.watch(
      reportDraftControllerProvider.select((d) => d.categoria),
    );
    final busy = estado is Enviando || estado is Enviado;

    return PopScope(
      canPop: !busy,
      onPopInvokedWithResult: (didPop, _) {
        // Voltar do sistema (gesto/botão) durante a busca também a cancela, sem
        // esperar a transição de saída. Pode ser chamado durante o build (ex.:
        // `go` externo), onde alterar providers é proibido: adia para um
        // microtask (ver `_agendarCancelamento`).
        if (didPop) {
          _agendarCancelamento();
        }
      },
      child: Scaffold(
        backgroundColor: ReparaColors.surface,
        body: SafeArea(
          child: Column(
            children: [
              FlowTopBar(
                onBack: _back,
                title: SimilarDemandsPage.title,
                trailing: const StepBadge(
                  current: 3,
                  total: 3,
                  tone: StepBadgeTone.light,
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(
                  ReparaSpacing.lg,
                  ReparaSpacing.xxs,
                  ReparaSpacing.lg,
                  ReparaSpacing.sm,
                ),
                child: StepProgress(current: 3),
              ),
              const Divider(),
              Expanded(
                child: _body(estado, categoria?.nome ?? 'Demanda semelhante'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(ReportSubmissionState estado, String titulo) {
    if (!_requested ||
        estado is EnvioOcioso ||
        estado is CarregandoSemelhantes) {
      return const _LoadingView();
    }
    if (estado is Enviado) {
      return const _SendingView();
    }
    final lista = _lista;
    final temLista = lista != null && lista.isNotEmpty;
    if (estado is FalhaEnvio &&
        (estado.etapa == EtapaEnvio.carregandoSemelhantes || !temLista)) {
      return AppErrorView(
        title: estado.etapa == EtapaEnvio.enviando
            ? 'Não foi possível enviar'
            : 'Não foi possível buscar registros parecidos',
        message: estado.falha.message,
        onRetry: _retry,
      );
    }
    if (!temLista) {
      // Semelhantes vazias: o registro como nova já foi disparado (controller
      // ou a defesa do `ref.listen`).
      return const _SendingView();
    }
    return _ListView(
      semelhantes: lista,
      titulo: titulo,
      enviando: estado is Enviando,
      falha: estado is FalhaEnvio ? estado : null,
      onSameProblem: _sameProblem,
      onRegisterNew: _registerNew,
      onRetry: _retry,
    );
  }
}

class _LoadingView extends StatelessWidget {
  const _LoadingView();

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: SimilarDemandsPage.loadingKey,
      padding: const EdgeInsets.all(ReparaSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Os blocos são decorativos: o anúncio fica só no texto (região viva),
          // para o leitor de tela não ler a mesma mensagem duas vezes.
          const AppSkeleton(height: ReparaSizes.demandThumbnail),
          const SizedBox(height: ReparaSpacing.md),
          const AppSkeleton(height: ReparaSizes.demandThumbnail),
          const SizedBox(height: ReparaSpacing.md),
          Semantics(
            liveRegion: true,
            child: Text(
              SimilarDemandsPage.loadingMessage,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: ReparaColors.inkMuted),
            ),
          ),
        ],
      ),
    );
  }
}

class _SendingView extends StatelessWidget {
  const _SendingView();

  @override
  Widget build(BuildContext context) {
    return Center(
      key: SimilarDemandsPage.sendingKey,
      child: Semantics(
        container: true,
        liveRegion: true,
        label: SimilarDemandsPage.sendingMessage,
        excludeSemantics: true,
        child: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: ReparaSpacing.md),
            Text(SimilarDemandsPage.sendingMessage),
          ],
        ),
      ),
    );
  }
}

class _ListView extends StatelessWidget {
  const _ListView({
    required this.semelhantes,
    required this.titulo,
    required this.enviando,
    required this.falha,
    required this.onSameProblem,
    required this.onRegisterNew,
    required this.onRetry,
  });

  final List<DemandaSemelhante> semelhantes;
  final String titulo;
  final bool enviando;
  final FalhaEnvio? falha;
  final ValueChanged<String> onSameProblem;
  final VoidCallback onRegisterNew;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final falhaAtual = falha;
    final encontrados = semelhantes.length == 1
        ? '1 registro parecido'
        : '${semelhantes.length} registros parecidos';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(ReparaSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (enviando) ...[
            const _SendingBanner(),
            const SizedBox(height: ReparaSpacing.md),
          ],
          if (falhaAtual != null) ...[
            _FailureBanner(message: falhaAtual.falha.message, onRetry: onRetry),
            const SizedBox(height: ReparaSpacing.md),
          ],
          Semantics(
            header: true,
            child: Text(
              SimilarDemandsPage.headline,
              style: textTheme.headlineSmall,
            ),
          ),
          const SizedBox(height: ReparaSpacing.xs),
          Text(
            'Encontramos $encontrados perto daqui. Confirmar um existente dá '
            'mais peso à demanda do que abrir outra.',
            style: textTheme.bodySmall?.copyWith(color: ReparaColors.inkMuted),
          ),
          const SizedBox(height: ReparaSpacing.md),
          for (final demanda in semelhantes) ...[
            SimilarDemandCard(
              demanda: demanda,
              titulo: titulo,
              onSameProblem: enviando ? null : () => onSameProblem(demanda.id),
            ),
            const SizedBox(height: ReparaSpacing.sm),
          ],
          const SizedBox(height: ReparaSpacing.xs),
          Row(
            children: [
              const Expanded(child: Divider()),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: ReparaSpacing.sm,
                ),
                child: Text(
                  'ou',
                  style: textTheme.labelMedium?.copyWith(
                    color: ReparaColors.inkMuted,
                  ),
                ),
              ),
              const Expanded(child: Divider()),
            ],
          ),
          const SizedBox(height: ReparaSpacing.md),
          PrimaryButton(
            key: SimilarDemandsPage.registerNewKey,
            label: SimilarDemandsPage.registerNewLabel,
            icon: Icons.add,
            expand: true,
            onPressed: enviando ? null : onRegisterNew,
          ),
          const SizedBox(height: ReparaSpacing.md),
          const _DoubtNotice(),
        ],
      ),
    );
  }
}

class _SendingBanner extends StatelessWidget {
  const _SendingBanner();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      liveRegion: true,
      label: SimilarDemandsPage.sendingMessage,
      excludeSemantics: true,
      child: const Row(
        key: SimilarDemandsPage.sendingKey,
        children: [
          SizedBox.square(
            dimension: ReparaSizes.iconXs,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          SizedBox(width: ReparaSpacing.xs),
          Text(SimilarDemandsPage.sendingMessage),
        ],
      ),
    );
  }
}

class _FailureBanner extends StatelessWidget {
  const _FailureBanner({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: ReparaColors.statusRejectedBackground,
        borderRadius: BorderRadius.circular(ReparaRadii.md),
      ),
      child: Padding(
        padding: const EdgeInsets.all(ReparaSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                message,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: ReparaColors.statusRejectedForeground),
              ),
            ),
            const SizedBox(height: ReparaSpacing.sm),
            PrimaryButton(
              key: SimilarDemandsPage.retryKey,
              label: SimilarDemandsPage.retryLabel,
              variant: PrimaryButtonVariant.outline,
              expand: true,
              onPressed: onRetry,
            ),
          ],
        ),
      ),
    );
  }
}

class _DoubtNotice extends StatelessWidget {
  const _DoubtNotice();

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
              padding: EdgeInsets.only(top: ReparaSizes.inlineIconTopInset),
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
                    TextSpan(
                      text: SimilarDemandsPage.doubtLead,
                      style: ReparaTypography.label,
                    ),
                    const TextSpan(text: SimilarDemandsPage.doubtBody),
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
