import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/core/formatting/data_hora.dart';
import 'package:repara/core/formatting/plural.dart';
import 'package:repara/core/widgets/primary_button.dart';
import 'package:repara/core/widgets/status_chip.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/domain/entities/demanda_detalhe.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/mudanca_status.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/map/presentation/widgets/category_icon.dart';

/// Ficha da demanda selecionada (design m03): sheet com raio 28 no topo, com
/// glifo e categoria, endereço de demonstração, "Fechar", os blocos "N relatos
/// de cidadãos" e "N dias desde o primeiro relato", a linha do tempo de status,
/// o protocolo da prefeitura, "Também vi este problema" e a nota de
/// privacidade (AC-14).
///
/// Só apresenta: quem a monta (a `MapPage`) decide quando abrir, o que
/// "Fechar" limpa e o que "Também vi" faz. Os dados são do mock, sem selo
/// visual; o endereço é o `enderecoFormatado` da demanda, sem geocodificação, ou
/// "Local aproximado · N m" quando não há (Q2). Histórico e protocolo vêm do
/// detalhe (`demandaDetalheProvider`), com loading, erro e "Tentar novamente";
/// um 404 mostra "Esta demanda não está mais disponível" (AC-17).
///
/// O conteúdo rola dentro de [maxHeight] (texto grande, tela baixa); o cabeçalho
/// (alça e título) e o botão ficam fora do trecho que rola para o gesto de
/// arrastar para baixo (AC-15) nunca brigar com a rolagem. A entrada anima, a
/// menos que `MediaQuery.disableAnimations`.
class DemandSheet extends ConsumerWidget {
  const DemandSheet({
    required this.demanda,
    required this.agora,
    required this.onFechar,
    required this.onTambemVi,
    this.maxHeight,
    super.key,
  });

  static const Key fecharKey = ValueKey('demand-sheet-close');
  static const Key tambemViKey = ValueKey('demand-sheet-also-saw');
  static const Key relatosKey = ValueKey('demand-sheet-reports');
  static const Key diasKey = ValueKey('demand-sheet-days');
  static const Key protocoloKey = ValueKey('demand-sheet-protocol');
  static const Key linhaDoTempoKey = ValueKey('demand-sheet-timeline');
  static const Key arrastarKey = ValueKey('demand-sheet-drag');
  static const Key carregandoKey = ValueKey('demand-sheet-loading');
  static const Key erroKey = ValueKey('demand-sheet-error');
  static const Key indisponivelKey = ValueKey('demand-sheet-unavailable');
  static const Key tentarNovamenteKey = ValueKey('demand-sheet-retry');

  static const String fecharRotulo = 'Fechar';
  static const String carregandoRotulo = 'Carregando detalhes';
  static const String tentarNovamenteRotulo = 'Tentar novamente';
  static const String indisponivelRotulo =
      'Esta demanda não está mais disponível';
  static const String erroGenerico =
      'Não foi possível carregar os detalhes da demanda.';
  static const String tambemViRotulo = 'Também vi este problema';
  static const String notaFotos = 'As fotos enviadas não ficam públicas.';
  static const String protocoloRotulo = 'Protocolo da prefeitura';
  static const String protocoloAusente = 'Ainda não emitido';

  final DemandaProxima demanda;

  /// "Agora", para os dias desde o primeiro relato (relógio injetável).
  final DateTime agora;
  final VoidCallback onFechar;
  final VoidCallback onTambemVi;

  /// Altura máxima da ficha; acima disso o conteúdo rola.
  final double? maxHeight;

  /// Texto do bloco de relatos: valor e legenda.
  static (String valor, String legenda) textoRelatos(int relatos) =>
      ('$relatos', relatos == 1 ? 'relato de cidadão' : 'relatos de cidadãos');

  /// Texto do bloco de dias: valor e legenda. Zero dias é "Hoje".
  static (String valor, String legenda) textoDias(int dias) => dias == 0
      ? ('Hoje', 'primeiro relato')
      : (pluralDias(dias), 'desde o primeiro relato');

  /// Texto do local: o endereço, quando existe; senão a distância aproximada
  /// (Q2), sem inventar endereço.
  static String textoDoLocal(DemandaProxima d) =>
      d.enderecoFormatado ??
      'Local aproximado · ${d.distanciaMetros.round()} m';

  /// Mudanças de status da mais recente para a mais antiga; sem histórico, o
  /// status atual desde a criação (e nada, se o status é desconhecido).
  static List<MudancaStatus> entradasDaLinhaDoTempo(DemandaDetalhe d) {
    if (d.historico.isEmpty) {
      final status = d.status;
      if (status == null) return const [];
      return [MudancaStatus(statusNovo: status, alteradoEm: d.criadoEm)];
    }
    return d.historico.reversed.toList(growable: false);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = demanda;
    final local = textoDoLocal(d);
    final detalhe = ref.watch(demandaDetalheProvider(d.id));
    final estilo = categoriaEstilo(d.categoria.codigo);
    final relatos = textoRelatos(d.relatos);
    final dias = textoDias(diasDesde(d.criadoEm, agora));
    final bigText = MediaQuery.textScalerOf(context).scale(1) > 1.5;
    final blocoRelatos = _Bloco(
      key: relatosKey,
      valor: relatos.$1,
      legenda: relatos.$2,
      rotuloSemantico: '${relatos.$1} ${relatos.$2}',
    );
    final blocoDias = _Bloco(
      key: diasKey,
      valor: dias.$1,
      legenda: dias.$2,
      rotuloSemantico: '${dias.$1} ${dias.$2}',
    );

    return _SheetFrame(
      semanticLabel: 'Demanda: ${d.categoria.nome}, $local',
      maxHeight: maxHeight,
      onFechar: onFechar,
      header: _CabecalhoDaFicha(
        codigo: d.categoria.codigo,
        estilo: estilo,
        titulo: d.categoria.nome,
        endereco: local,
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (bigText) ...[
            blocoRelatos,
            const SizedBox(height: ReparaSpacing.xs),
            blocoDias,
          ] else
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: blocoRelatos),
                  const SizedBox(width: ReparaSpacing.xs),
                  Expanded(child: blocoDias),
                ],
              ),
            ),
          const SizedBox(height: ReparaSpacing.lg),
          ...detalhe.when(
            loading: () => const [_Carregando()],
            error: (erro, _) => [
              if (erro is ReparaFailure && erro.ehNaoEncontrado)
                const _Indisponivel()
              else
                _ErroNoDetalhe(
                  mensagem: erro is ReparaFailure
                      ? erro.message
                      : DemandSheet.erroGenerico,
                  onTentar: () => ref.invalidate(demandaDetalheProvider(d.id)),
                ),
            ],
            data: (det) => [
              _LinhaDoTempo(
                key: linhaDoTempoKey,
                entradas: entradasDaLinhaDoTempo(det),
              ),
              const SizedBox(height: ReparaSpacing.md),
              _LinhaDoProtocolo(numero: det.numeroProtocolo),
            ],
          ),
          const SizedBox(height: ReparaSpacing.lg),
          PrimaryButton(
            key: tambemViKey,
            variant: PrimaryButtonVariant.flow,
            label: tambemViRotulo,
            icon: Icons.photo_camera_outlined,
            expand: true,
            onPressed: onTambemVi,
          ),
          const SizedBox(height: ReparaSpacing.xs),
          const _NotaDeFotos(),
        ],
      ),
    );
  }
}

/// Modo lista (AC-7): os membros de um cluster que no zoom máximo ainda se
/// sobrepõem. Tocar num item abre a ficha dele.
class DemandListSheet extends StatelessWidget {
  const DemandListSheet({
    required this.membros,
    required this.onAbrir,
    required this.onFechar,
    this.maxHeight,
    super.key,
  });

  static const Key fecharKey = DemandSheet.fecharKey;
  static const Key arrastarKey = DemandSheet.arrastarKey;

  /// Chave do item da demanda [id].
  static Key itemKey(String id) => ValueKey('demand-list-item-$id');

  final List<DemandaProxima> membros;
  final ValueChanged<String> onAbrir;
  final VoidCallback onFechar;
  final double? maxHeight;

  @override
  Widget build(BuildContext context) {
    final titulo = '${pluralDemandas(membros.length)} nesta região';
    return _SheetFrame(
      semanticLabel: titulo,
      maxHeight: maxHeight,
      onFechar: onFechar,
      header: Padding(
        padding: _paddingDoCabecalho,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                titulo,
                style: _estiloTitulo.copyWith(
                  color: ReparaColors.ink,
                  fontSize: 20,
                ),
              ),
            ),
            const SizedBox(height: ReparaSpacing.xxs),
            Text(
              'Escolha uma para ver os detalhes',
              style: ReparaTypography.body.copyWith(
                color: ReparaColors.inkMuted,
              ),
            ),
          ],
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < membros.length; i++) ...[
            if (i > 0) const Divider(height: ReparaSizes.hairline),
            _ItemDaLista(
              key: itemKey(membros[i].id),
              demanda: membros[i],
              onTap: () => onAbrir(membros[i].id),
            ),
          ],
        ],
      ),
    );
  }
}

/// Margem do cabeçalho: à direita reserva o espaço do "Fechar", preso ao canto
/// da moldura (fora da rolagem).
const EdgeInsets _paddingDoCabecalho = EdgeInsets.fromLTRB(
  ReparaSpacing.lg,
  ReparaSpacing.xxs,
  ReparaSizes.minTouchTarget + ReparaSpacing.sm,
  ReparaSpacing.sm,
);

TextStyle get _estiloTitulo => ReparaTypography.h1.copyWith(
  fontWeight: FontWeight.w800,
  fontVariations: const [FontVariation('wght', 800)],
);

/// Moldura comum: sheet com raio no topo, alça, entrada animada, arrastar para
/// baixo para fechar e conteúdo que rola.
class _SheetFrame extends StatefulWidget {
  const _SheetFrame({
    required this.semanticLabel,
    required this.header,
    required this.body,
    required this.onFechar,
    this.maxHeight,
  });

  final String semanticLabel;
  final Widget header;
  final Widget body;
  final VoidCallback onFechar;
  final double? maxHeight;

  @override
  State<_SheetFrame> createState() => _SheetFrameState();
}

class _SheetFrameState extends State<_SheetFrame>
    with SingleTickerProviderStateMixin {
  /// Fração da altura arrastada que fecha a ficha.
  static const double _limiteArrasto = 0.3;

  /// Velocidade (dp/s) de um arremesso para baixo que fecha a ficha.
  static const double _limiteVelocidade = 700;

  late final AnimationController _entrada = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
  );
  late final Animation<Offset> _posicao = Tween<Offset>(
    begin: const Offset(0, 1),
    end: Offset.zero,
  ).animate(CurvedAnimation(parent: _entrada, curve: Curves.easeOutCubic));

  bool _iniciada = false;
  double _arrasto = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_iniciada) return;
    _iniciada = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _entrada.value = 1;
    } else {
      _entrada.forward();
    }
  }

  @override
  void dispose() {
    _entrada.dispose();
    super.dispose();
  }

  void _aoArrastar(DragUpdateDetails details) {
    setState(() => _arrasto = math.max(0, _arrasto + details.delta.dy));
  }

  void _aoSoltar(DragEndDetails details) {
    final altura = context.size?.height ?? 0;
    final fecha =
        _arrasto > altura * _limiteArrasto ||
        (details.primaryVelocity ?? 0) > _limiteVelocidade;
    if (fecha) {
      widget.onFechar();
    } else {
      setState(() => _arrasto = 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    const raio = BorderRadius.vertical(top: Radius.circular(ReparaRadii.sheet));
    return SlideTransition(
      position: _posicao,
      child: Transform.translate(
        offset: Offset(0, _arrasto),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: widget.maxHeight ?? double.infinity,
          ),
          child: Semantics(
            container: true,
            explicitChildNodes: true,
            label: widget.semanticLabel,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                borderRadius: raio,
                boxShadow: ReparaShadows.sheet,
              ),
              child: Material(
                color: ReparaColors.surface,
                shape: const RoundedRectangleBorder(borderRadius: raio),
                clipBehavior: Clip.antiAlias,
                // O cabeçalho rola com o corpo (texto grande em tela baixa); só a
                // alça (arrastar) e o "Fechar" ficam fixos.
                child: Stack(
                  children: [
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        GestureDetector(
                          key: DemandSheet.arrastarKey,
                          behavior: HitTestBehavior.opaque,
                          onVerticalDragUpdate: _aoArrastar,
                          onVerticalDragEnd: _aoSoltar,
                          onVerticalDragCancel: () =>
                              setState(() => _arrasto = 0),
                          child: const ExcludeSemantics(child: _Alca()),
                        ),
                        Flexible(
                          child: SingleChildScrollView(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                widget.header,
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    ReparaSpacing.lg,
                                    ReparaSpacing.xxs,
                                    ReparaSpacing.lg,
                                    ReparaSpacing.xl,
                                  ),
                                  child: widget.body,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    Positioned(
                      top: ReparaSpacing.lg,
                      right: ReparaSpacing.xs,
                      child: _BotaoFechar(onFechar: widget.onFechar),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Alca extends StatelessWidget {
  const _Alca();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(top: ReparaSpacing.sm, bottom: ReparaSpacing.sm),
      child: Center(
        child: SizedBox(
          width: ReparaSizes.sheetHandleWidth,
          height: ReparaSizes.sheetHandleHeight,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: ReparaColors.borderStrong,
              borderRadius: BorderRadius.all(Radius.circular(ReparaRadii.pill)),
            ),
          ),
        ),
      ),
    );
  }
}

class _BotaoFechar extends StatelessWidget {
  const _BotaoFechar({required this.onFechar});

  final VoidCallback onFechar;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      key: DemandSheet.fecharKey,
      tooltip: DemandSheet.fecharRotulo,
      onPressed: onFechar,
      icon: const Icon(Icons.close, size: ReparaSizes.iconSm + 4),
      style: IconButton.styleFrom(
        foregroundColor: ReparaColors.ink,
        backgroundColor: ReparaColors.canvas,
        minimumSize: const Size.square(ReparaSizes.minTouchTarget),
        fixedSize: const Size.square(ReparaSizes.minTouchTarget),
      ),
    );
  }
}

class _CabecalhoDaFicha extends StatelessWidget {
  const _CabecalhoDaFicha({
    required this.codigo,
    required this.estilo,
    required this.titulo,
    required this.endereco,
  });

  final String codigo;
  final CategoriaEstilo estilo;
  final String titulo;
  final String endereco;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: _paddingDoCabecalho,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: estilo.tint,
              borderRadius: BorderRadius.circular(ReparaRadii.button),
            ),
            child: SizedBox.square(
              dimension: 52,
              child: Center(
                child: CategoriaGlyph(
                  codigo: codigo,
                  size: 28,
                  color: estilo.fg,
                ),
              ),
            ),
          ),
          const SizedBox(width: ReparaSpacing.sm),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: ReparaSpacing.xxs / 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      titulo,
                      style: _estiloTitulo.copyWith(
                        color: ReparaColors.ink,
                        fontSize: 22,
                        height: 1.1,
                      ),
                    ),
                  ),
                  const SizedBox(height: ReparaSpacing.xxs),
                  Text(
                    endereco,
                    style: ReparaTypography.body.copyWith(
                      color: ReparaColors.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bloco de número grande com legenda ("7" / "relatos de cidadãos").
class _Bloco extends StatelessWidget {
  const _Bloco({
    required this.valor,
    required this.legenda,
    required this.rotuloSemantico,
    super.key,
  });

  final String valor;
  final String legenda;
  final String rotuloSemantico;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: rotuloSemantico,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: ReparaColors.canvas,
          borderRadius: BorderRadius.circular(ReparaRadii.button),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: ReparaSpacing.md,
            vertical: ReparaSpacing.sm + 2,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                valor,
                style: _estiloTitulo.copyWith(
                  color: ReparaColors.ink,
                  fontSize: 26,
                  height: 1.15,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                legenda,
                style: ReparaTypography.bodySmall.copyWith(
                  color: ReparaColors.inkMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Linha do tempo do histórico de status, da mudança mais recente (pill) para
/// a mais antiga (rótulo com marca de feito).
class _LinhaDoTempo extends StatelessWidget {
  const _LinhaDoTempo({required this.entradas, super.key});

  final List<MudancaStatus> entradas;

  static const double _trilho = 28;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < entradas.length; i++)
          _Passo(
            key: ValueKey('demand-sheet-step-$i'),
            mudanca: entradas[i],
            atual: i == 0,
            ultimo: i == entradas.length - 1,
          ),
      ],
    );
  }
}

class _Passo extends StatelessWidget {
  const _Passo({
    required this.mudanca,
    required this.atual,
    required this.ultimo,
    super.key,
  });

  final MudancaStatus mudanca;
  final bool atual;
  final bool ultimo;

  @override
  Widget build(BuildContext context) {
    final rotulo = statusSemanticLabel(mudanca.statusNovo);
    final data = formatarDiaMes(mudanca.alteradoEm);
    final (fundo, frente) = statusColors(mudanca.statusNovo);
    final dataTexto = Text(
      data,
      style: ReparaTypography.caption.copyWith(color: ReparaColors.inkFaint),
    );
    return Semantics(
      container: true,
      label: '$rotulo, $data',
      excludeSemantics: true,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: _LinhaDoTempo._trilho,
              child: Column(
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: atual ? fundo : ReparaColors.canvas,
                      shape: BoxShape.circle,
                    ),
                    child: SizedBox.square(
                      dimension: _LinhaDoTempo._trilho,
                      child: Center(
                        child: atual
                            ? DecoratedBox(
                                decoration: BoxDecoration(
                                  color: frente,
                                  shape: BoxShape.circle,
                                ),
                                child: const SizedBox.square(dimension: 10),
                              )
                            : const Icon(
                                Icons.check,
                                size: 14,
                                color: ReparaColors.inkFaint,
                              ),
                      ),
                    ),
                  ),
                  if (!ultimo)
                    const Expanded(
                      child: SizedBox(
                        width: 2,
                        child: ColoredBox(color: ReparaColors.border),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: ReparaSpacing.sm),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(bottom: ultimo ? 0 : ReparaSpacing.sm),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: _LinhaDoTempo._trilho,
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: ReparaSpacing.xs,
                      runSpacing: ReparaSpacing.xxs,
                      children: [
                        if (atual)
                          ExcludeSemantics(
                            child: StatusChip(status: mudanca.statusNovo),
                          )
                        else
                          Text(
                            rotulo,
                            style: ReparaTypography.body.copyWith(
                              color: ReparaColors.inkMuted,
                              fontWeight: FontWeight.w600,
                              fontVariations: const [
                                FontVariation('wght', 600),
                              ],
                            ),
                          ),
                        dataTexto,
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Carregando extends StatelessWidget {
  const _Carregando();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      key: DemandSheet.carregandoKey,
      container: true,
      label: DemandSheet.carregandoRotulo,
      excludeSemantics: true,
      child: const Padding(
        padding: EdgeInsets.symmetric(vertical: ReparaSpacing.md),
        child: Center(
          child: SizedBox.square(
            dimension: 24,
            child: CircularProgressIndicator(strokeWidth: 3),
          ),
        ),
      ),
    );
  }
}

class _Indisponivel extends StatelessWidget {
  const _Indisponivel();

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: DemandSheet.indisponivelKey,
      padding: const EdgeInsets.symmetric(vertical: ReparaSpacing.xs),
      child: Text(
        DemandSheet.indisponivelRotulo,
        style: ReparaTypography.body.copyWith(color: ReparaColors.inkMuted),
      ),
    );
  }
}

class _ErroNoDetalhe extends StatelessWidget {
  const _ErroNoDetalhe({required this.mensagem, required this.onTentar});

  final String mensagem;
  final VoidCallback onTentar;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: DemandSheet.erroKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          mensagem,
          style: ReparaTypography.body.copyWith(color: ReparaColors.inkMuted),
        ),
        const SizedBox(height: ReparaSpacing.xs),
        TextButton(
          key: DemandSheet.tentarNovamenteKey,
          onPressed: onTentar,
          style: TextButton.styleFrom(
            minimumSize: const Size(0, ReparaSizes.minTouchTarget),
          ),
          child: const Text(DemandSheet.tentarNovamenteRotulo),
        ),
      ],
    );
  }
}

class _LinhaDoProtocolo extends StatelessWidget {
  const _LinhaDoProtocolo({required this.numero});

  final String? numero;

  @override
  Widget build(BuildContext context) {
    final texto = numero ?? DemandSheet.protocoloAusente;
    return Semantics(
      key: DemandSheet.protocoloKey,
      container: true,
      label: '${DemandSheet.protocoloRotulo}: $texto',
      excludeSemantics: true,
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: ReparaSpacing.xs,
        runSpacing: ReparaSpacing.xxs,
        children: [
          Text(
            DemandSheet.protocoloRotulo,
            style: ReparaTypography.body.copyWith(color: ReparaColors.inkMuted),
          ),
          Text(
            texto,
            style: ReparaTypography.body.copyWith(
              color: numero == null ? ReparaColors.inkFaint : ReparaColors.ink,
              fontWeight: numero == null ? FontWeight.w600 : FontWeight.w700,
              fontVariations: [
                FontVariation('wght', numero == null ? 600 : 700),
              ],
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _NotaDeFotos extends StatelessWidget {
  const _NotaDeFotos();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 1),
          child: ExcludeSemantics(
            child: Icon(
              Icons.visibility_off_outlined,
              size: ReparaSizes.iconSm,
              color: ReparaColors.inkFaint,
            ),
          ),
        ),
        const SizedBox(width: ReparaSpacing.xxs + 2),
        Flexible(
          child: Text(
            DemandSheet.notaFotos,
            textAlign: TextAlign.center,
            style: ReparaTypography.caption.copyWith(
              color: ReparaColors.inkFaint,
            ),
          ),
        ),
      ],
    );
  }
}

class _ItemDaLista extends StatelessWidget {
  const _ItemDaLista({required this.demanda, required this.onTap, super.key});

  final DemandaProxima demanda;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final d = demanda;
    final estilo = categoriaEstilo(d.categoria.codigo);
    return Semantics(
      button: true,
      container: true,
      excludeSemantics: true,
      label:
          '${d.categoria.nome}, ${statusSemanticLabel(d.status)}, '
          '${pluralRelatos(d.relatos)}. Abrir detalhes',
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: ReparaSizes.minTouchTarget + ReparaSpacing.md,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: ReparaSpacing.xs),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: estilo.tint,
                    borderRadius: BorderRadius.circular(ReparaRadii.md),
                  ),
                  child: SizedBox.square(
                    dimension: ReparaSizes.clusterSize,
                    child: Center(
                      child: CategoriaGlyph(
                        codigo: d.categoria.codigo,
                        size: 24,
                        color: estilo.fg,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: ReparaSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        d.categoria.nome,
                        style: ReparaTypography.title.copyWith(
                          color: ReparaColors.ink,
                          fontWeight: FontWeight.w700,
                          fontVariations: const [FontVariation('wght', 700)],
                        ),
                      ),
                      const SizedBox(height: ReparaSpacing.xxs),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: ReparaSpacing.xs,
                        runSpacing: ReparaSpacing.xxs,
                        children: [
                          StatusChip(status: d.status),
                          Text(
                            pluralRelatos(d.relatos),
                            style: ReparaTypography.caption.copyWith(
                              color: ReparaColors.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const ExcludeSemantics(
                  child: Icon(
                    Icons.chevron_right,
                    color: ReparaColors.inkFaint,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
