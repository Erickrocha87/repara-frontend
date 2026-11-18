import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/core/formatting/plural.dart';
import 'package:repara/core/widgets/app_empty_view.dart';
import 'package:repara/core/widgets/app_error_view.dart';
import 'package:repara/core/widgets/app_skeleton.dart';
import 'package:repara/core/widgets/demo_badge.dart';
import 'package:repara/core/widgets/primary_button.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/application/nearby_demands_state.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/map/presentation/widgets/demand_card.dart';

/// Bottom sheet de demandas próximas, fixado na parte inferior do mapa.
///
/// Abre em ~30% da altura da tela e expande para ~85% via "Ver lista".
/// O conteúdo reage ao estado do [NearbyDemandsController] (loading,
/// sucesso, vazio, erro) e permite selecionar uma demanda (ativa o pino no
/// mapa) ou recarregar em caso de erro.
class NearbyDemandsSheet extends StatelessWidget {
  const NearbyDemandsSheet({
    super.key,
    required this.isExpanded,
    required this.onToggleExpanded,
    required this.onDemandTap,
    required this.onRetry,
    required this.onRegister,
  });

  /// Se o sheet está expandido (~85%) ou colapsado (~30%).
  final bool isExpanded;

  /// Acionado para alternar entre colapsado e expandido.
  final VoidCallback onToggleExpanded;

  /// Acionado quando o usuário toca em uma demanda da lista.
  final void Function(DemandaProxima demand) onDemandTap;

  /// Acionado quando o usuário tenta novamente após um erro.
  final VoidCallback onRetry;

  /// Acionado pelo CTA "Registrar" do estado vazio.
  final VoidCallback onRegister;

  /// Chave da superfície (fundo, raio e sombra) do sheet.
  static const surfaceKey = ValueKey('nearby-sheet-surface');

  /// Tamanho natural do `DemoBadge` (texto + padding), com o `TextScaler` do
  /// sistema.
  static Size _badgeSize(TextScaler scaler, TextDirection direction) {
    final painter = TextPainter(
      text: TextSpan(text: DemoBadge.label, style: ReparaTypography.label),
      textDirection: direction,
      textScaler: scaler,
    )..layout();
    final size = Size(
      painter.width + 2 * ReparaSpacing.xs,
      painter.height + ReparaSpacing.xxs,
    );
    painter.dispose();
    return size;
  }

  /// Altura da linha do handle: o alvo de toque de 48 dp, ou o selo
  /// "Demonstração" se, com texto muito grande, ele for mais alto.
  static double _handleHeight(TextScaler scaler, TextDirection direction) =>
      math.max(
        ReparaSizes.minTouchTarget,
        _badgeSize(scaler, direction).height,
      );

  /// Se a barrinha do handle cabe, centralizada, ao lado do selo
  /// "Demonstração" (que fica à esquerda) na largura [width] do sheet. Sem
  /// espaço, a barrinha some e só o selo e o alvo de toque ficam.
  static bool _handleBarFits(
    double width,
    TextScaler scaler,
    TextDirection direction,
  ) {
    final room =
        (width - ReparaSizes.sheetHandleWidth) / 2 -
        ReparaSpacing.md -
        ReparaSpacing.xs;
    return _badgeSize(scaler, direction).width <= room;
  }

  /// Altura mínima do sheet colapsado para mostrar handle, cabeçalho, divisor
  /// e o primeiro card inteiro, para a largura [width].
  ///
  /// É derivada do conteúdo: usa os mesmos estilos, o `TextScaler` do sistema
  /// e a quebra de linha do texto real (fonte incluída), em vez de uma altura
  /// fixa calibrada para uma fonte e uma escala. Considera o card típico (uma
  /// linha de título e de endereço); a política de altura (pisos, teto e
  /// "peek" em telas curtas) fica em quem posiciona o sheet.
  static double collapsedMinHeight(
    BuildContext context, {
    required double width,
  }) {
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.maybeOf(context) ?? TextDirection.ltr;

    TextPainter paint(String text, TextStyle style, double maxWidth) {
      return TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: direction,
        textScaler: scaler,
      )..layout(maxWidth: maxWidth < 0 ? 0 : maxWidth);
    }

    double heightOf(String text, TextStyle style, double maxWidth) {
      final painter = paint(text, style, maxWidth);
      final height = painter.height;
      painter.dispose();
      return height;
    }

    double widthOf(String text, TextStyle style) {
      final painter = paint(text, style, double.infinity);
      final textWidth = painter.width;
      painter.dispose();
      return textWidth;
    }

    // Cabeçalho (mesma estrutura de `_Header`).
    final innerWidth = width - 2 * ReparaSpacing.md;
    final stacked = scaler.scale(1) > _Header._stackToggleTextScale;
    final toggleWidth =
        math.max(
          widthOf('Ver lista', ReparaTypography.labelLarge),
          widthOf('Ver menos', ReparaTypography.labelLarge),
        ) +
        2 * ReparaSpacing.sm;
    final titlesWidth = stacked ? innerWidth : innerWidth - toggleWidth;
    final titlesHeight =
        heightOf(
          '${pluralDemandas(99)} por perto',
          ReparaTypography.h3,
          titlesWidth,
        ) +
        ReparaSpacing.xxs +
        heightOf(_Header._collapsedHint, ReparaTypography.caption, titlesWidth);
    final headerHeight = stacked
        ? ReparaSizes.minTouchTarget + titlesHeight
        : math.max(ReparaSizes.minTouchTarget, titlesHeight);

    // Primeiro card: título e endereço numa linha cada; relatos e chip numa
    // linha, ou em duas quando a largura não comporta os dois.
    final textWidth =
        width -
        2 * ReparaSpacing.md -
        2 * ReparaSizes.hairline -
        2 * ReparaSpacing.md -
        ReparaSizes.demandThumbnail -
        ReparaSpacing.md;
    final titleLine = heightOf('Título', ReparaTypography.title, 1e6);
    final addressLine = heightOf('Endereço', ReparaTypography.bodySmall, 1e6);
    final captionLine = heightOf('Relatos', ReparaTypography.caption, 1e6);
    final chipLine = math.max(
      ReparaSizes.statusChipHeight,
      heightOf('Encaminhada', ReparaTypography.label, 1e6) +
          2 * ReparaSpacing.xxs,
    );
    final chipWidth =
        widthOf('Encaminhada', ReparaTypography.label) + 2 * ReparaSpacing.xs;
    final relatosWidth = widthOf(pluralRelatos(10), ReparaTypography.caption);
    final statusRows = relatosWidth + ReparaSpacing.sm + chipWidth <= textWidth
        ? math.max(captionLine, chipLine)
        : captionLine + ReparaSpacing.xxs + chipLine;
    final textColumn =
        titleLine +
        ReparaSpacing.xxs +
        addressLine +
        ReparaSpacing.xs +
        statusRows;
    final cardHeight =
        2 * ReparaSizes.hairline +
        2 * ReparaSpacing.sm +
        math.max(ReparaSizes.demandThumbnail, textColumn);

    return _handleHeight(scaler, direction) + // handle (e selo)
        headerHeight +
        2 * ReparaSpacing.sm +
        ReparaSizes.hairline + // espaços e divisor
        cardHeight;
  }

  @override
  Widget build(BuildContext context) {
    return Consumer(
      builder: (context, ref, child) {
        final state = ref.watch(nearbyDemandsControllerProvider);

        // Falhas chegam como AsyncData(NearbyDemandsError), já traduzidas
        // para mensagens amigáveis pelo controller.
        return _SheetContent(
          asyncState: state.value,
          isExpanded: isExpanded,
          onToggleExpanded: onToggleExpanded,
          onDemandTap: onDemandTap,
          onRetry: onRetry,
          onRegister: onRegister,
          isLoading: state.isLoading,
        );
      },
    );
  }
}

/// Conteúdo do sheet, renderizado conforme o estado de demanda.
class _SheetContent extends StatelessWidget {
  const _SheetContent({
    required this.asyncState,
    required this.isExpanded,
    required this.onToggleExpanded,
    required this.onDemandTap,
    required this.onRetry,
    required this.onRegister,
    required this.isLoading,
  });

  final NearbyDemandsState? asyncState;
  final bool isExpanded;
  final VoidCallback onToggleExpanded;
  final void Function(DemandaProxima demand) onDemandTap;
  final VoidCallback onRetry;
  final VoidCallback onRegister;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return DecoratedBox(
      key: NearbyDemandsSheet.surfaceKey,
      decoration: const BoxDecoration(
        color: ReparaColors.surface,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(ReparaRadii.xl),
        ),
        boxShadow: ReparaShadows.sheet,
      ),
      child: _buildBody(context, scheme),
    );
  }

  Widget _buildBody(BuildContext context, ColorScheme scheme) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Com texto muito grande o cabeçalho pode passar da altura do sheet:
        // limita a fração que ele ocupa e deixa-o rolar, para o conteúdo
        // sempre ter espaço e nada estourar.
        final scaler = MediaQuery.textScalerOf(context);
        final direction = Directionality.maybeOf(context) ?? TextDirection.ltr;
        final handleHeight = NearbyDemandsSheet._handleHeight(
          scaler,
          direction,
        );
        final headerMaxHeight =
            (constraints.maxHeight - handleHeight) * _headerMaxShare;

        return Column(
          children: [
            // Handle (arrastar para recolher / expandir). O selo
            // "Demonstração" (AC-15) fica nesta linha, à esquerda da barrinha;
            // em erro/vazio (sem demandas) não há selo.
            _SheetHandle(
              isExpanded: isExpanded,
              onToggleExpanded: onToggleExpanded,
              color: scheme.outlineVariant,
              height: handleHeight,
              showBadge: !_needsRoom,
              showBar: NearbyDemandsSheet._handleBarFits(
                constraints.maxWidth,
                scaler,
                direction,
              ),
            ),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: headerMaxHeight < 0 ? 0 : headerMaxHeight,
              ),
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    // Cabeçalho: título, contagem e "Ver lista".
                    _Header(
                      isExpanded: isExpanded,
                      onToggleExpanded: onToggleExpanded,
                      demandCount: _demandCount(asyncState),
                      compact: _needsRoom,
                    ),
                    const SizedBox(height: ReparaSpacing.sm),
                    // Divider fino.
                    Container(
                      height: ReparaSizes.hairline,
                      width: double.infinity,
                      color: ReparaColors.border,
                      margin: const EdgeInsets.symmetric(
                        horizontal: ReparaSpacing.md,
                      ),
                    ),
                    const SizedBox(height: ReparaSpacing.sm),
                  ],
                ),
              ),
            ),
            // Conteúdo rolável.
            Expanded(child: _buildContent(context)),
          ],
        );
      },
    );
  }

  /// Fração máxima do sheet (abaixo do handle) que o cabeçalho pode ocupar.
  static const double _headerMaxShare = 0.6;

  /// Erro e vazio: o cabeçalho encolhe (sem contagem nem dica) para a
  /// mensagem e a ação ficarem com o espaço do sheet.
  bool get _needsRoom =>
      !isLoading &&
      (asyncState is NearbyDemandsError || asyncState is NearbyDemandsEmpty);

  Widget _buildContent(BuildContext context) {
    if (isLoading) {
      return const _SheetLoading();
    }

    switch (asyncState) {
      case null:
      case NearbyDemandsLoading():
        return const _SheetLoading();
      case final NearbyDemandsSuccess s:
        return _DemandList(
          demands: s.demands,
          selectedId: s.selectedId,
          onDemandTap: onDemandTap,
        );
      case NearbyDemandsEmpty():
        return _SheetEmpty(onRegister: onRegister);
      case final NearbyDemandsError s:
        return _SheetError(failure: s.failure, onRetry: onRetry);
    }
  }

  int _demandCount(NearbyDemandsState? state) {
    if (state is NearbyDemandsSuccess) return state.demands.length;
    return 0;
  }
}

/// Handle do sheet: arrastar para cima expande e para baixo recolhe.
///
/// A área de toque tem altura mínima de 48 dp. Leitores de tela recebem um
/// botão com rótulo que alterna entre expandir e recolher.
class _SheetHandle extends StatefulWidget {
  const _SheetHandle({
    required this.isExpanded,
    required this.onToggleExpanded,
    required this.color,
    required this.height,
    required this.showBadge,
    required this.showBar,
  });

  final bool isExpanded;
  final VoidCallback onToggleExpanded;
  final Color color;

  /// Altura da linha (pelo menos 48 dp).
  final double height;

  /// Mostra o selo "Demonstração" à esquerda da barrinha (fora da semântica do
  /// botão do handle e sem capturar toques: o toque cai no handle).
  final bool showBadge;

  /// Se a barrinha cabe ao lado do selo (ver `_handleBarFits`).
  final bool showBar;

  @override
  State<_SheetHandle> createState() => _SheetHandleState();
}

class _SheetHandleState extends State<_SheetHandle> {
  /// Deslocamento vertical acumulado do arraste em curso (negativo = cima).
  double _dragDy = 0;

  /// Velocidade mínima (px/s) para considerar o arraste um gesto de "fling".
  static const double _flingVelocity = 300;

  /// Deslocamento mínimo (px) para considerar um arraste lento intencional.
  static const double _dragThreshold = 16;

  void _onDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final double direction;
    if (velocity.abs() >= _flingVelocity) {
      direction = velocity;
    } else if (_dragDy.abs() >= _dragThreshold) {
      direction = _dragDy;
    } else {
      direction = 0;
    }
    _dragDy = 0;

    final wantsExpand = direction < 0;
    final wantsCollapse = direction > 0;
    if ((wantsExpand && !widget.isExpanded) ||
        (wantsCollapse && widget.isExpanded)) {
      widget.onToggleExpanded();
    }
  }

  @override
  Widget build(BuildContext context) {
    final handle = Semantics(
      container: true,
      button: true,
      excludeSemantics: true,
      label: widget.isExpanded
          ? 'Recolher lista de demandas'
          : 'Expandir lista de demandas',
      hint: 'Arraste ou toque para alterar o tamanho da lista',
      onTap: widget.onToggleExpanded,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onToggleExpanded,
        onVerticalDragStart: (_) => _dragDy = 0,
        onVerticalDragUpdate: (details) => _dragDy += details.delta.dy,
        onVerticalDragEnd: _onDragEnd,
        child: SizedBox(
          key: const ValueKey('sheet-handle'),
          width: double.infinity,
          height: widget.height,
          child: Center(
            // Sem espaço ao lado do selo, a barrinha (só decoração) some.
            child: widget.showBar || !widget.showBadge
                ? Container(
                    width: ReparaSizes.sheetHandleWidth,
                    height: ReparaSizes.sheetHandleHeight,
                    decoration: BoxDecoration(
                      color: widget.color,
                      borderRadius: BorderRadius.circular(ReparaRadii.pill),
                    ),
                  )
                : null,
          ),
        ),
      ),
    );
    if (!widget.showBadge) return handle;
    return Stack(
      children: [
        handle,
        const Positioned(
          left: ReparaSpacing.md,
          top: 0,
          bottom: 0,
          child: IgnorePointer(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [DemoBadge()],
            ),
          ),
        ),
      ],
    );
  }
}

/// Cabeçalho do sheet: handle visual, título com contagem e "Ver lista".
class _Header extends StatelessWidget {
  const _Header({
    required this.isExpanded,
    required this.onToggleExpanded,
    required this.demandCount,
    required this.compact,
  });

  final bool isExpanded;
  final VoidCallback onToggleExpanded;
  final int demandCount;

  /// Só o botão "Ver lista"/"Ver menos", sem título nem dica.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final titles = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '${pluralDemandas(demandCount)} por perto',
          style: ReparaTypography.h3.copyWith(
            color: ReparaColors.ink,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: ReparaSpacing.xxs),
        Text(
          isExpanded ? _expandedHint : _collapsedHint,
          style: ReparaTypography.caption.copyWith(
            color: ReparaColors.inkMuted,
          ),
        ),
      ],
    );
    final toggle = TextButton(
      onPressed: onToggleExpanded,
      child: Text(
        isExpanded ? 'Ver menos' : 'Ver lista',
        style: ReparaTypography.labelLarge.copyWith(
          color: ReparaColors.brandPrimary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
    if (compact) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: ReparaSpacing.md),
        child: Align(alignment: Alignment.centerRight, child: toggle),
      );
    }

    // Com texto muito grande o botão tomaria a largura dos títulos: ele desce
    // para baixo deles e continua alcançável.
    final stacked =
        MediaQuery.textScalerOf(context).scale(1) > _stackToggleTextScale;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: ReparaSpacing.md),
      child: stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Botão primeiro: nunca fica escondido se o cabeçalho rolar.
                Align(alignment: Alignment.centerRight, child: toggle),
                titles,
              ],
            )
          : Row(
              children: [
                Expanded(child: titles),
                toggle,
              ],
            ),
    );
  }

  /// Escala de texto acima da qual o botão sai da linha dos títulos.
  static const double _stackToggleTextScale = 1.5;

  static const _expandedHint = 'Toque num card para destacar o pino no mapa';
  static const _collapsedHint = 'Toque em “Ver lista” para ver todas';
}

/// Lista rolável de cards de demanda.
///
/// Rola o card selecionado para a área visível quando a seleção muda e quando
/// a altura do sheet muda (expandir/recolher), mantendo o card à vista.
class _DemandList extends StatefulWidget {
  const _DemandList({
    required this.demands,
    required this.selectedId,
    required this.onDemandTap,
  });

  final List<DemandaProxima> demands;
  final String? selectedId;
  final void Function(DemandaProxima demand) onDemandTap;

  @override
  State<_DemandList> createState() => _DemandListState();
}

class _DemandListState extends State<_DemandList> {
  /// Extensão (px) construída além da área visível da lista.
  static const double _prebuiltExtent = 5000;

  /// Uma chave por card, para localizar o card selecionado na árvore.
  final Map<String, GlobalKey> _cardKeys = {};
  double? _lastHeight;
  bool _scrollScheduled = false;

  @override
  void initState() {
    super.initState();
    _scheduleEnsureVisible(animate: false);
  }

  @override
  void didUpdateWidget(_DemandList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedId != widget.selectedId) {
      _scheduleEnsureVisible(animate: true);
    }
  }

  void _scheduleEnsureVisible({required bool animate}) {
    if (_scrollScheduled || widget.selectedId == null) return;
    _scrollScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollScheduled = false;
      if (!mounted) return;
      final cardContext = _cardKeys[widget.selectedId]?.currentContext;
      if (cardContext == null) return;
      Scrollable.ensureVisible(
        cardContext,
        alignment: 0.5,
        duration: animate ? ReparaDurations.standard : Duration.zero,
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Durante a animação de altura do sheet, mantém o card selecionado
        // visível sem animação própria.
        if (_lastHeight != null && _lastHeight != constraints.maxHeight) {
          _scheduleEnsureVisible(animate: false);
        }
        _lastHeight = constraints.maxHeight;

        return ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: ReparaSpacing.md),
          // A lista é limitada pelo raio da região (poucas dezenas de cards):
          // manter os cards construídos garante que o card selecionado
          // exista para a rolagem.
          scrollCacheExtent: const ScrollCacheExtent.pixels(_prebuiltExtent),
          itemCount: widget.demands.length,
          separatorBuilder: (_, _) => const SizedBox(height: ReparaSpacing.xs),
          itemBuilder: (context, index) {
            final demand = widget.demands[index];
            return KeyedSubtree(
              key: _cardKeys.putIfAbsent(demand.id, GlobalKey.new),
              child: DemandCard(
                demand: demand,
                selected: widget.selectedId == demand.id,
                onTap: () => widget.onDemandTap(demand),
              ),
            );
          },
        );
      },
    );
  }
}

/// Estado de carregamento do sheet (skeletons).
class _SheetLoading extends StatelessWidget {
  const _SheetLoading();

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: ReparaSpacing.md),
      itemCount: 6,
      separatorBuilder: (_, _) => const SizedBox(height: ReparaSpacing.xs),
      itemBuilder: (_, _) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppSkeleton(
            width: ReparaSizes.demandThumbnail,
            height: ReparaSizes.demandThumbnail,
            borderRadius: BorderRadius.circular(ReparaRadii.md),
          ),
          const SizedBox(height: ReparaSpacing.md),
          const AppSkeleton(width: double.infinity, height: ReparaSpacing.md),
          const SizedBox(height: ReparaSpacing.xxs),
          const AppSkeleton(
            width: ReparaSizes.skeletonLineWidth,
            height: ReparaSpacing.sm,
          ),
          const SizedBox(height: ReparaSpacing.sm),
          AppSkeleton(
            width: ReparaSizes.skeletonChipWidth,
            height: ReparaSizes.statusChipHeight,
            borderRadius: BorderRadius.circular(ReparaRadii.pill),
          ),
        ],
      ),
    );
  }
}

/// Estado vazio — nenhuma demanda encontrada na região.
///
/// A ação fica num rodapé fixo, fora da área rolável: com texto grande a
/// mensagem rola, mas o botão continua alcançável sem rolagem.
class _SheetEmpty extends StatelessWidget {
  const _SheetEmpty({required this.onRegister});

  final VoidCallback onRegister;

  @override
  Widget build(BuildContext context) {
    return _MessageWithFooter(
      message: const AppEmptyView(
        title: 'Nenhuma demanda por perto',
        message: 'Tente outra região ou registre uma nova ocorrência.',
        icon: Icons.inbox_outlined,
      ),
      action: PrimaryButton(
        key: const ValueKey('empty-register-cta'),
        label: 'Registrar',
        onPressed: onRegister,
      ),
    );
  }
}

/// Estado de erro com botão de retry (rodapé fixo, como em [_SheetEmpty]).
class _SheetError extends StatelessWidget {
  const _SheetError({required this.failure, required this.onRetry});

  final ReparaFailure failure;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return _MessageWithFooter(
      message: AppErrorView(
        title: 'Não foi possível carregar as demandas.',
        message: failure.message,
      ),
      action: PrimaryButton(label: 'Tentar novamente', onPressed: onRetry),
    );
  }
}

/// Mensagem rolável acima e [action] fixa no rodapé.
class _MessageWithFooter extends StatelessWidget {
  const _MessageWithFooter({required this.message, required this.action});

  final Widget message;
  final Widget action;

  /// Fração máxima da altura que o rodapé pode ocupar: o resto fica com a
  /// mensagem. Em faixas curtas o rodapé rola em vez de estourar.
  static const double _footerMaxShare = 0.75;

  @override
  Widget build(BuildContext context) {
    final footer = Padding(
      padding: const EdgeInsets.fromLTRB(
        ReparaSpacing.md,
        ReparaSpacing.xs,
        ReparaSpacing.md,
        ReparaSpacing.md,
      ),
      child: action,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        return Column(
          children: [
            Expanded(child: message),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: constraints.maxHeight * _footerMaxShare,
              ),
              child: SingleChildScrollView(child: footer),
            ),
          ],
        );
      },
    );
  }
}
