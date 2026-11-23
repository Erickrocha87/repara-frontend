import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:repara/app/router/app_routes.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/core/formatting/codigo_protocolo.dart';
import 'package:repara/core/formatting/data_hora.dart';
import 'package:repara/core/widgets/app_empty_view.dart';
import 'package:repara/core/widgets/app_error_view.dart';
import 'package:repara/core/widgets/app_skeleton.dart';
import 'package:repara/core/widgets/primary_button.dart';
import 'package:repara/core/widgets/surface_card.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/map/application/map_origin_controller.dart';
import 'package:repara/features/map/presentation/widgets/category_icon.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/tracking/application/espera_requisicao.dart';
import 'package:repara/features/tracking/application/meus_registros_controller.dart';
import 'package:repara/features/tracking/application/tracking_providers.dart';
import 'package:repara/features/tracking/domain/ocorrencia_resumo.dart';
import 'package:repara/features/tracking/presentation/etapa_textos.dart';
import 'package:repara/features/tracking/presentation/widgets/espera_builder.dart';

/// Aba "Meus protocolos": os registros do próprio usuário (`GET
/// /me/ocorrencias`, paginado) e o campo "Consultar código".
///
/// - Os registros vêm só do repositório (no modo real nunca há dados de
///   demonstração). Estados: carregando, vazio, erro com "Tentar novamente",
///   sucesso, carregando mais e erro ao carregar mais (a lista fica). Puxar
///   para baixo atualiza; "Carregar mais" também é chamado ao chegar perto do
///   fim da rolagem.
/// - "Consultar código" valida localmente (`normalizarCodigo`) antes de abrir o
///   Acompanhamento e fica desabilitado enquanto o Acompanhamento está aberto,
///   para não disparar consultas em sequência (o servidor bloqueia depois de
///   5 códigos desconhecidos).
/// - O código é do próprio usuário, então aparece inteiro (fonte tabular); o
///   leitor de tela o soletra caractere a caractere.
/// - Tocar num registro abre o Acompanhamento em tela cheia (`push` no
///   navigator raiz): voltar retorna a esta lista.
class MyProtocolsPage extends ConsumerWidget {
  const MyProtocolsPage({super.key});

  static const registerKey = Key('protocols-register');
  static const lookupFieldKey = Key('protocols-lookup-field');
  static const lookupButtonKey = Key('protocols-lookup-button');
  static const loadingKey = Key('protocols-loading');
  static const loadMoreKey = Key('protocols-load-more');
  static const loadMoreErrorKey = Key('protocols-load-more-error');
  static const loadingMoreKey = Key('protocols-loading-more');
  static const loadMoreWaitKey = Key('protocols-load-more-wait');
  static const lookupWaitKey = Key('protocols-lookup-wait');
  static const lookupWarningKey = Key('protocols-lookup-warning');

  static const String title = 'Meus protocolos';
  static const String emptyTitle = 'Nenhum protocolo ainda';
  static const String emptyMessage =
      'Os registros feitos neste aparelho aparecem aqui. Se você tem o código '
      'de um registro, consulte-o no campo acima.';
  static const String registerLabel = 'Registrar ocorrência';
  static const String protocolLabel = 'Protocolo';
  static const String loadingLabel = 'Carregando seus registros';
  static const String errorTitle = 'Não foi possível carregar seus registros';
  static const String genericError =
      'Não foi possível carregar seus registros. Tente novamente.';
  static const String lookupTitle = 'Consultar código';
  static const String lookupHint = 'Código do protocolo';
  static const String lookupButton = 'Consultar';
  static const String lookupInvalid =
      'Confira o código: são 8 letras e números, como RPR-7K2M-Q9XT.';
  static const String lookupWarning =
      'Alguns códigos seguidos não foram encontrados. Confira o código antes '
      'de tentar de novo: muitas tentativas erradas bloqueiam a consulta por '
      'alguns minutos.';
  static const String loadMoreLabel = 'Carregar mais';
  static const String loadingMoreLabel = 'Carregando mais registros';
  static const String loadMoreError =
      'Não foi possível carregar mais registros.';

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
    final async = ref.watch(meusRegistrosProvider);
    final controller = ref.read(meusRegistrosProvider.notifier);
    final espera = ref.watch(esperaListaProvider);

    final corpo = async.when<List<Widget>>(
      skipLoadingOnReload: true,
      loading: () => const [_CarregandoSliver()],
      error: (error, _) => [
        SliverToBoxAdapter(
          // Durante a espera do 429 não há "Tentar novamente" e o tempo
          // restante aparece na mensagem.
          child: EsperaBuilder(
            ate: espera,
            builder: (context, restante) => AppErrorView(
              title: errorTitle,
              message: [
                error is ReparaFailure ? error.message : genericError,
                if (restante != null) textoEspera(restante),
              ].join(' '),
              isRetrying: async.isLoading,
              onRetry: restante == null ? controller.atualizar : null,
            ),
          ),
        ),
      ],
      data: (registros) {
        if (registros.vazio) {
          return [
            SliverToBoxAdapter(
              child: AppEmptyView(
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
            ),
          ];
        }
        return [
          SliverPadding(
            padding: _lateral,
            sliver: SliverList.separated(
              itemCount: registros.itens.length,
              separatorBuilder: (_, _) =>
                  const SizedBox(height: ReparaSpacing.sm),
              itemBuilder: (context, i) {
                final item = registros.itens[i];
                return _RegistroTile(
                  key: itemKey(item.codigo),
                  registro: item,
                  onTap: () => context.push(AppRoutes.protocolo(item.codigo)),
                );
              },
            ),
          ),
          SliverPadding(
            padding: _lateral,
            sliver: SliverToBoxAdapter(
              child: _Rodape(
                registros: registros,
                espera: espera,
                onCarregarMais: controller.carregarMais,
              ),
            ),
          ),
          const SliverPadding(
            padding: EdgeInsets.only(bottom: ReparaSpacing.md),
          ),
        ];
      },
    );

    return Scaffold(
      backgroundColor: ReparaColors.canvas,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: controller.atualizar,
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              // Não repete sozinho depois de uma falha: lá há o botão
              // "Tentar novamente" (senão a rolagem refaria o pedido em laço).
              final atual = async.value;
              if (atual != null &&
                  atual.falhaAoCarregarMais == null &&
                  n.metrics.extentAfter < ReparaSizes.demandThumbnail * 3) {
                unawaited(controller.carregarMais());
              }
              return false;
            },
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.all(ReparaSpacing.md),
                  sliver: SliverList.list(
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          title,
                          style: Theme.of(context).textTheme.headlineLarge,
                        ),
                      ),
                      const SizedBox(height: ReparaSpacing.md),
                      const _ConsultarCodigo(),
                      const SizedBox(height: ReparaSpacing.md),
                    ],
                  ),
                ),
                ...corpo,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const EdgeInsets _lateral = EdgeInsets.symmetric(horizontal: ReparaSpacing.md);

class _CarregandoSliver extends StatelessWidget {
  const _CarregandoSliver();

  @override
  Widget build(BuildContext context) {
    return const SliverPadding(
      padding: _lateral,
      sliver: SliverToBoxAdapter(
        key: MyProtocolsPage.loadingKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppSkeleton(
              height: ReparaSizes.demandThumbnail,
              semanticLabel: MyProtocolsPage.loadingLabel,
            ),
            SizedBox(height: ReparaSpacing.sm),
            AppSkeleton(height: ReparaSizes.demandThumbnail),
            SizedBox(height: ReparaSpacing.sm),
            AppSkeleton(height: ReparaSizes.demandThumbnail),
          ],
        ),
      ),
    );
  }
}

/// Campo "Consultar código": valida localmente e abre o Acompanhamento.
///
/// Evita o bloqueio do servidor (5 falhas bloqueiam o aparelho por até 15
/// min): avisa depois de [kAvisoNaoEncontrados] códigos seguidos não
/// encontrados e desabilita "Consultar" durante a espera de um 429.
class _ConsultarCodigo extends ConsumerStatefulWidget {
  const _ConsultarCodigo();

  @override
  ConsumerState<_ConsultarCodigo> createState() => _ConsultarCodigoState();
}

class _ConsultarCodigoState extends ConsumerState<_ConsultarCodigo> {
  final TextEditingController _controller = TextEditingController();
  bool _consultando = false;
  bool _invalido = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _consultar() async {
    if (_consultando) return;
    final bloqueadoAte = ref.read(consultaCodigoProvider).bloqueadoAte;
    if (bloqueadoAte != null &&
        bloqueadoAte.isAfter(ref.read(trackingClockProvider)())) {
      return;
    }
    final canonico = normalizarCodigo(_controller.text);
    if (canonico == null) {
      setState(() => _invalido = true);
      return;
    }
    setState(() {
      _invalido = false;
      _consultando = true;
    });
    try {
      // Desabilitado enquanto o Acompanhamento está aberto: nada de consultas
      // em sequência (5 códigos desconhecidos bloqueiam o aparelho).
      await context.push<void>(AppRoutes.protocolo(canonico));
    } finally {
      if (mounted) setState(() => _consultando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final consulta = ref.watch(consultaCodigoProvider);
    return EsperaBuilder(
      ate: consulta.bloqueadoAte,
      builder: (context, restante) =>
          _corpo(context, textTheme, consulta, restante),
    );
  }

  Widget _corpo(
    BuildContext context,
    TextTheme textTheme,
    ConsultaCodigoEstado consulta,
    Duration? restante,
  ) {
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              MyProtocolsPage.lookupTitle.toUpperCase(),
              style: textTheme.labelMedium?.copyWith(
                color: ReparaColors.inkMuted,
                letterSpacing: ReparaSizes.sectionLabelLetterSpacing,
              ),
            ),
          ),
          const SizedBox(height: ReparaSpacing.sm),
          TextField(
            key: MyProtocolsPage.lookupFieldKey,
            controller: _controller,
            enabled: !_consultando,
            textInputAction: TextInputAction.search,
            textCapitalization: TextCapitalization.characters,
            autocorrect: false,
            enableSuggestions: false,
            inputFormatters: [LengthLimitingTextInputFormatter(32)],
            onChanged: (_) {
              if (_invalido) setState(() => _invalido = false);
            },
            // `_consultar` ignora o envio durante a espera do 429.
            onSubmitted: (_) => unawaited(_consultar()),
            decoration: InputDecoration(
              labelText: MyProtocolsPage.lookupHint,
              errorText: _invalido ? MyProtocolsPage.lookupInvalid : null,
              errorMaxLines: 3,
            ),
          ),
          if (consulta.deveAvisar) ...[
            const SizedBox(height: ReparaSpacing.sm),
            Semantics(
              liveRegion: true,
              child: Text(
                MyProtocolsPage.lookupWarning,
                key: MyProtocolsPage.lookupWarningKey,
                style: ReparaTypography.bodySmall.copyWith(
                  color: ReparaColors.inkMuted,
                ),
              ),
            ),
          ],
          if (restante != null) ...[
            const SizedBox(height: ReparaSpacing.sm),
            Semantics(
              liveRegion: true,
              child: Text(
                textoEspera(restante),
                key: MyProtocolsPage.lookupWaitKey,
                style: ReparaTypography.bodySmall.copyWith(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
          ],
          const SizedBox(height: ReparaSpacing.sm),
          PrimaryButton(
            key: MyProtocolsPage.lookupButtonKey,
            variant: PrimaryButtonVariant.outline,
            label: MyProtocolsPage.lookupButton,
            icon: Icons.search,
            expand: true,
            isLoading: _consultando,
            onPressed: _consultando || restante != null
                ? null
                : () => unawaited(_consultar()),
          ),
        ],
      ),
    );
  }
}

class _Rodape extends StatelessWidget {
  const _Rodape({
    required this.registros,
    required this.espera,
    required this.onCarregarMais,
  });

  final MeusRegistros registros;

  /// Fim da espera do 429 (nulo sem espera).
  final DateTime? espera;
  final Future<void> Function() onCarregarMais;

  @override
  Widget build(BuildContext context) {
    if (!registros.temMais) return const SizedBox.shrink();
    final falha = registros.falhaAoCarregarMais;
    return Padding(
      padding: const EdgeInsets.only(top: ReparaSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (falha != null) ...[
            Semantics(
              liveRegion: true,
              child: Text(
                '${MyProtocolsPage.loadMoreError} ${falha.message}',
                key: MyProtocolsPage.loadMoreErrorKey,
                textAlign: TextAlign.center,
                style: ReparaTypography.bodySmall.copyWith(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
            const SizedBox(height: ReparaSpacing.sm),
          ],
          if (registros.carregandoMais)
            Center(
              key: MyProtocolsPage.loadingMoreKey,
              child: Semantics(
                label: MyProtocolsPage.loadingMoreLabel,
                liveRegion: true,
                child: const CircularProgressIndicator(),
              ),
            )
          else
            EsperaBuilder(
              ate: espera,
              builder: (context, restante) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (restante != null) ...[
                    Text(
                      textoEspera(restante),
                      key: MyProtocolsPage.loadMoreWaitKey,
                      textAlign: TextAlign.center,
                      style: ReparaTypography.bodySmall.copyWith(
                        color: ReparaColors.inkMuted,
                      ),
                    ),
                    const SizedBox(height: ReparaSpacing.sm),
                  ],
                  PrimaryButton(
                    key: MyProtocolsPage.loadMoreKey,
                    variant: PrimaryButtonVariant.outline,
                    label: falha == null
                        ? MyProtocolsPage.loadMoreLabel
                        : 'Tentar novamente',
                    expand: true,
                    // Desabilitado até o fim da espera do 429.
                    onPressed: restante == null
                        ? () => unawaited(onCarregarMais())
                        : null,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _RegistroTile extends StatelessWidget {
  const _RegistroTile({super.key, required this.registro, required this.onTap});

  final OcorrenciaResumo registro;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final etapa = rotuloEtapa(registro.etapa);
    final categoria = registro.categoria;
    return Semantics(
      container: true,
      button: true,
      label:
          '${rotuloSemanticoCodigo(registro.codigo)}, ${categoria.nome}, '
          'situação: $etapa, registrado em '
          '${formatarDataHora(registro.criadoEm)}',
      hint: 'Abre o acompanhamento',
      onTap: onTap,
      excludeSemantics: true,
      child: SurfaceCard(
        onTap: onTap,
        child: Row(
          children: [
            Icon(
              categoriaIcon(categoria.codigo),
              color: categoriaColor(categoria.codigo),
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
                    formatarCodigo(registro.codigo),
                    style: ReparaTypography.title.copyWith(
                      color: ReparaColors.brandInk,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    '${categoria.nome} · $etapa',
                    style: ReparaTypography.bodySmall.copyWith(
                      color: ReparaColors.inkMuted,
                    ),
                  ),
                  Text(
                    formatarDataHora(registro.criadoEm),
                    style: ReparaTypography.caption.copyWith(
                      color: ReparaColors.inkMuted,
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
