import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/map/data/map_tile_source.dart';
import 'package:repara/features/map/presentation/latlng.dart';
import 'package:repara/features/map/presentation/widgets/map_marker.dart';

/// Controle da câmera de um [ReparaMapView], para a página mover o mapa
/// (centralizar no usuário, mostrar uma demanda selecionada).
///
/// Quem cria também chama [dispose]. Sem um controle passado, a view cria e
/// descarta um próprio.
class ReparaMapController {
  ReparaMapController();

  final MapController _mapa = MapController();
  _ReparaMapViewState? _view;

  /// Câmera atual. Só vale depois do primeiro frame do mapa.
  MapCamera get camera => _mapa.camera;

  /// Leva a câmera até [alvo], deixando-o no centro da faixa visível (entre as
  /// áreas ocupadas do topo e da base). Mantém o zoom atual se [zoom] for nulo.
  /// Animação curta; sem [animado] o salto é imediato.
  void centralizarEm(Coordenada alvo, {double? zoom, bool animado = true}) {
    _view?._irPara(alvo.toLatLng(), zoom: zoom, animado: animado);
  }

  /// Leva a câmera até o pino de [alvo]: a ponta fica na coordenada e a caixa
  /// do pino inteira dentro da faixa visível, acima do sheet colapsado.
  void mostrarPino(Coordenada alvo, {bool animado = true}) {
    _view?._irPara(
      alvo.toLatLng(),
      animado: animado,
      extraY: MapMarker.boxSize.height / 2,
    );
  }

  void dispose() => _mapa.dispose();
}

/// Mapa de tiles reais da tela 01 (spec mapa real navegável, T6).
///
/// Recebe tudo por parâmetros (não lê localização nem providers de demandas):
/// - [origem]: centro inicial do mapa e das demandas;
/// - [ultimaLeitura] e [precisaoMetros]: ponto e halo do usuário, só com
///   leitura (privacidade: a coordenada nunca vai para semântica, log ou
///   `toString`);
/// - [demandas] e [selectedId]: pinos, o selecionado desenhado por último;
/// - [ocupado]: áreas cobertas por outros widgets (topo = pill, base = sheet
///   colapsado + CTA). A "faixa visível" é o que sobra entre elas: o centro
///   do enquadramento é o centro da faixa, e atribuição, controles e aviso
///   ficam sempre dentro dela, nunca sob o sheet ou o CTA.
///
/// A atribuição do provedor (AC-5) é sempre desenhada. O [TileLayer] é criado
/// uma única vez no `State` (cada criação abre um cliente HTTP).
class ReparaMapView extends StatefulWidget {
  const ReparaMapView({
    super.key,
    required this.tileSource,
    required this.origem,
    required this.demandas,
    required this.onMarkerTap,
    required this.onCentralizar,
    this.selectedId,
    this.ultimaLeitura,
    this.precisaoMetros,
    this.ocupado = EdgeInsets.zero,
    this.baseCoberta,
    this.onPronto,
    this.controller,
  });

  /// Zoom inicial do mapa (A-4).
  static const double zoomInicial = 16;

  /// Duração das animações de câmera.
  static const Duration duracaoAnimacao = Duration(milliseconds: 280);

  /// Texto do aviso de tiles indisponíveis (AC-6): não afirma só "sem
  /// internet", pois o servidor também pode responder com erro.
  static const String avisoTilesIndisponiveis =
      'Mapa indisponível. Verifique sua conexão';

  /// Largura reservada, à direita, à coluna de controles.
  static const double reservaControles =
      ReparaSpacing.md + ReparaSizes.minTouchTarget + ReparaSpacing.sm;

  /// Altura que a atribuição ocupa acima da base da faixa visível (texto
  /// quebrado na largura que sobra, mais o preenchimento e a folga sob ela),
  /// para a página reservar esse espaço quando o sheet expandido deixa só o
  /// CTA entre o pill e ele.
  static double alturaDaAtribuicao(
    BuildContext context, {
    required String texto,
    required double largura,
  }) {
    final disponivel = math.max(
      0.0,
      largura - ReparaSpacing.sm - reservaControles - 2 * ReparaSpacing.xs,
    );
    final painter = TextPainter(
      text: TextSpan(text: texto, style: ReparaTypography.caption),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: disponivel);
    final altura = painter.height;
    painter.dispose();
    return altura + 3 * ReparaSpacing.xxs;
  }

  final MapTileSource tileSource;
  final Coordenada origem;
  final List<DemandaProxima> demandas;
  final String? selectedId;
  final Coordenada? ultimaLeitura;

  /// Precisão da última leitura, em metros (raio do halo).
  final double? precisaoMetros;

  /// Áreas cobertas por widgets sobre o mapa (topo e base); ver a doc da classe.
  /// Mudar este valor reenquadra a câmera sem animar (o que estava no centro da
  /// faixa continua no centro dela).
  final EdgeInsets ocupado;

  /// Altura, a partir da base, coberta agora pelo sheet (e pelo CTA, se
  /// visível). Só a atribuição e o aviso de tiles a usam, para ficarem sempre
  /// acima do sheet, mesmo expandido (AC-5); não move a câmera. Se nula, vale
  /// `ocupado.bottom`.
  final double? baseCoberta;

  /// Chamado quando o mapa fica pronto (câmera utilizável), depois de qualquer
  /// movimento pendente.
  final VoidCallback? onPronto;

  final ValueChanged<String> onMarkerTap;

  /// Toque em "Centralizar no meu local". A página lê o GPS e move a câmera.
  final VoidCallback onCentralizar;

  final ReparaMapController? controller;

  @override
  State<ReparaMapView> createState() => _ReparaMapViewState();
}

class _ReparaMapViewState extends State<ReparaMapView>
    with SingleTickerProviderStateMixin {
  static const Crs _crs = Epsg3857();

  late final AnimationController _animacao =
      AnimationController(vsync: this, duration: ReparaMapView.duracaoAnimacao)
        ..addListener(_aoAnimar)
        ..addStatusListener(_aoMudarStatus);

  ReparaMapController? _proprio;
  late final MapOptions _opcoes;
  late TileLayer _tileLayer;
  int _geracaoTiles = 0;
  bool _avisoTiles = false;
  bool _pronto = false;
  VoidCallback? _pendente;

  /// Deslocamento do centro da faixa com que a câmera está enquadrada agora
  /// (ver [_deslocamento]); muda quando `ocupado` muda.
  Offset _deslocAplicado = Offset.zero;

  LatLng _de = const LatLng(0, 0);
  LatLng _para = const LatLng(0, 0);
  double _zoomDe = ReparaMapView.zoomInicial;
  double _zoomPara = ReparaMapView.zoomInicial;

  /// Zoom-alvo e ponto fixo (centro da faixa) de uma animação de zoom em
  /// andamento: toques rápidos em Aproximar/Afastar somam sobre o alvo, não
  /// sobre o zoom intermediário.
  double? _zoomPendente;
  LatLng? _pivoZoom;

  // Invariante: sem `widget.controller`, `_proprio` existe (initState e
  // didUpdateWidget o criam).
  ReparaMapController get _controle => widget.controller ?? _proprio!;

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) _proprio = ReparaMapController();
    _controle._view = this;
    _tileLayer = _criarTileLayer();
    _deslocAplicado = _deslocamento();
    _opcoes = MapOptions(
      initialCenter: _centroPara(
        widget.origem.toLatLng(),
        ReparaMapView.zoomInicial,
        _deslocamento(),
      ),
      initialZoom: ReparaMapView.zoomInicial,
      minZoom: widget.tileSource.minZoom,
      maxZoom: widget.tileSource.maxZoom,
      // Fundo neutro nas áreas sem tile (AC-6).
      backgroundColor: ReparaColors.mapCanvas,
      interactionOptions: InteractionOptions(
        // Pan, pinça e duplo toque ligados; rotação desligada (AC-2).
        flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
        cursorKeyboardRotationOptions: CursorKeyboardRotationOptions.disabled(),
      ),
      onMapReady: _aoFicarPronto,
      onPointerDown: _aoTocarNoMapa,
    );
  }

  @override
  void didUpdateWidget(ReparaMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      if (oldWidget.controller?._view == this) {
        oldWidget.controller?._view = null;
      }
      if (widget.controller == null) {
        _proprio ??= ReparaMapController();
      }
      _controle._view = this;
    }
    if (oldWidget.tileSource != widget.tileSource) {
      // Camada nova (o provedor antigo é descartado pelo TileLayer antigo).
      _geracaoTiles++;
      _tileLayer = _criarTileLayer();
    }
    // Faixa visível mudou (altura do cabeçalho medida, texto maior...): o que
    // estava no centro da faixa continua nele, sem animar.
    _reenquadrar();
    if (oldWidget.origem != widget.origem) {
      // Origem nova (troca de estado ou "centralizar" muito longe): salta, em
      // vez de animar pelo caminho inteiro e pedir tiles intermediários.
      _irPara(
        widget.origem.toLatLng(),
        zoom: ReparaMapView.zoomInicial,
        animado: false,
      );
    }
  }

  @override
  void dispose() {
    if (_controle._view == this) _controle._view = null;
    _animacao.dispose();
    _proprio?.dispose();
    super.dispose();
  }

  TileLayer _criarTileLayer() =>
      widget.tileSource.criarTileLayer(onTileFailure: _aoFalharTile);

  void _aoFalharTile() {
    if (!mounted || _avisoTiles) return;
    setState(() => _avisoTiles = true);
  }

  void _dispensarAviso() => setState(() => _avisoTiles = false);

  void _aoFicarPronto() {
    _pronto = true;
    // A faixa pode ter mudado entre o `initState` e o primeiro frame do mapa.
    _reenquadrar();
    final pendente = _pendente;
    _pendente = null;
    pendente?.call();
    widget.onPronto?.call();
  }

  void _aoTocarNoMapa(Object _, LatLng _) => _pararAnimacao();

  void _pararAnimacao() {
    _animacao.stop();
    _zoomPendente = null;
    _pivoZoom = null;
  }

  void _aoMudarStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _zoomPendente = null;
      _pivoZoom = null;
    }
  }

  /// Deslocamento, em pixels, do centro da faixa visível em relação ao centro
  /// do widget (para baixo se o topo é mais ocupado que a base).
  Offset _deslocamento({double extraY = 0}) {
    final o = widget.ocupado;
    return Offset((o.left - o.right) / 2, (o.top - o.bottom) / 2 + extraY);
  }

  /// Centro da câmera que deixa [alvo] no ponto [deslocamento] do centro.
  LatLng _centroPara(LatLng alvo, double zoom, Offset deslocamento) {
    final ponto = _crs.latLngToOffset(alvo, zoom);
    return _crs.offsetToLatLng(ponto - deslocamento, zoom);
  }

  double _limitarZoom(double zoom) =>
      zoom.clamp(widget.tileSource.minZoom, widget.tileSource.maxZoom);

  /// Centro da câmera depois de a faixa visível passar do deslocamento [velho]
  /// para [novo]: o ponto que estava no centro da faixa velha fica no da nova.
  LatLng _corrigirCentro(
    LatLng centro,
    double zoom,
    Offset velho,
    Offset novo,
  ) {
    final ponto = _crs.latLngToOffset(centro, zoom);
    return _crs.offsetToLatLng(ponto + (velho - novo), zoom);
  }

  /// Compensa uma mudança de `ocupado` movendo a câmera sem animar. Antes de o
  /// mapa ficar pronto só registra: [_aoFicarPronto] aplica.
  void _reenquadrar() {
    final novo = _deslocamento();
    final velho = _deslocAplicado;
    if (!_pronto || novo == velho) return;
    _deslocAplicado = novo;
    final camera = _controle._mapa.camera;
    if (_animacao.isAnimating) {
      // O destino e a origem da animação também mudam de referência.
      _de = _corrigirCentro(_de, _zoomDe, velho, novo);
      _para = _corrigirCentro(_para, _zoomPara, velho, novo);
    }
    _controle._mapa.move(
      _corrigirCentro(camera.center, camera.zoom, velho, novo),
      camera.zoom,
    );
  }

  /// Leva a câmera até [alvo]. Se [animado], só anima quando o alvo está a até
  /// uma tela de distância do destino: mais longe que isso salta, para a
  /// animação não varrer o caminho inteiro pedindo tiles intermediários ao
  /// provedor.
  void _irPara(
    LatLng alvo, {
    double? zoom,
    bool animado = true,
    double extraY = 0,
  }) {
    void executar() {
      final camera = _controle._mapa.camera;
      final zoomFinal = _limitarZoom(zoom ?? camera.zoom);
      final deslocamento = _deslocamento(extraY: extraY);
      final centro = _centroPara(alvo, zoomFinal, deslocamento);
      var animar = animado;
      if (animar) {
        final tamanho = camera.nonRotatedSize;
        final destino = tamanho.center(Offset.zero) + deslocamento;
        final distancia =
            (camera.latLngToScreenOffset(alvo) - destino).distance;
        animar = distancia <= math.max(tamanho.width, tamanho.height);
      }
      _mover(centro, zoomFinal, animado: animar);
    }

    if (_pronto) {
      executar();
    } else {
      _pendente = executar;
    }
  }

  void _mover(LatLng centro, double zoom, {required bool animado}) {
    _pararAnimacao();
    if (!animado) {
      _controle._mapa.move(centro, zoom);
      return;
    }
    final camera = _controle._mapa.camera;
    _de = camera.center;
    _zoomDe = camera.zoom;
    _para = centro;
    _zoomPara = zoom;
    _animacao.forward(from: 0);
  }

  void _aoAnimar() {
    final t = Curves.easeInOut.transform(_animacao.value);
    _controle._mapa.move(
      LatLng(
        _de.latitude + (_para.latitude - _de.latitude) * t,
        _de.longitude + (_para.longitude - _de.longitude) * t,
      ),
      _zoomDe + (_zoomPara - _zoomDe) * t,
    );
  }

  /// Zoom pelos botões: em torno do centro da faixa visível (o ponto que está
  /// nele não se move). Toques rápidos somam sobre o zoom-alvo pendente e
  /// mantêm o mesmo ponto fixo.
  void _zoomPor(double delta) {
    if (!_pronto) return;
    final camera = _controle._mapa.camera;
    final pendente = _zoomPendente;
    final pivoPendente = _pivoZoom;
    final emAndamento = pendente != null && pivoPendente != null;
    final zoom = _limitarZoom((emAndamento ? pendente : camera.zoom) + delta);
    final pivo = emAndamento
        ? pivoPendente
        : camera.screenOffsetToLatLng(
            camera.nonRotatedSize.center(Offset.zero) + _deslocamento(),
          );
    _mover(_centroPara(pivo, zoom, _deslocamento()), zoom, animado: true);
    _zoomPendente = zoom;
    _pivoZoom = pivo;
  }

  List<Marker> _marcadores() {
    final selecionada = widget.selectedId;
    // O selecionado vai por último: desenhado por cima dos demais.
    final ordenadas = <DemandaProxima>[
      for (final d in widget.demandas)
        if (d.id != selecionada) d,
      for (final d in widget.demandas)
        if (d.id == selecionada) d,
    ];
    return [
      for (final d in ordenadas)
        Marker(
          key: ValueKey('pino-${d.id}'),
          point: d.posicaoMapa.toLatLng(),
          width: MapMarker.boxSize.width,
          height: MapMarker.boxSize.height,
          // A ponta do pino é a base central da caixa.
          alignment: Alignment.topCenter,
          child: MapMarker(
            demand: d,
            selected: d.id == selecionada,
            onTap: () => widget.onMarkerTap(d.id),
          ),
        ),
    ];
  }

  List<CircleMarker> _circulosDoUsuario(LatLng ponto, double? precisaoMetros) {
    return [
      if (precisaoMetros != null && precisaoMetros > 0)
        CircleMarker(
          point: ponto,
          radius: precisaoMetros,
          useRadiusInMeter: true,
          color: ReparaColors.mapUserDotHalo,
          borderColor: ReparaColors.brandPrimary.withValues(alpha: 0.4),
          borderStrokeWidth: 1,
        ),
      CircleMarker(
        point: ponto,
        radius: ReparaSizes.mapUserDotHaloRadius,
        color: ReparaColors.mapUserDotHalo,
      ),
      CircleMarker(
        point: ponto,
        radius: ReparaSizes.mapUserDotRingRadius,
        color: ReparaColors.onBrand,
      ),
      CircleMarker(
        point: ponto,
        radius: ReparaSizes.mapUserDotRadius,
        color: ReparaColors.brandPrimary,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final leitura = widget.ultimaLeitura;
    return LayoutBuilder(
      builder: (context, constraints) {
        final altura = constraints.maxHeight;
        final topo = widget.ocupado.top.clamp(0.0, altura);
        final base = widget.ocupado.bottom.clamp(0.0, altura - topo);
        final inferior = math.min(
          base + ReparaSpacing.sm,
          math.max(0.0, altura - topo - ReparaSpacing.sm),
        );

        return Stack(
          fit: StackFit.expand,
          children: [
            FlutterMap(
              mapController: _controle._mapa,
              options: _opcoes,
              children: [
                KeyedSubtree(
                  key: ValueKey<int>(_geracaoTiles),
                  child: _tileLayer,
                ),
                if (leitura != null)
                  CircleLayer(
                    circles: _circulosDoUsuario(
                      leitura.toLatLng(),
                      widget.precisaoMetros,
                    ),
                  ),
                MarkerLayer(markers: _marcadores()),
              ],
            ),

            // Atribuição e aviso de tiles (AC-5, AC-6): coluna na base da
            // faixa visível, à esquerda da coluna de controles. A atribuição
            // fica sempre na base (nunca sob sheet, CTA ou controles); o aviso
            // fica acima dela. Sem `top`: a coluna cresce para cima conforme o
            // texto (escala grande, faixa curta) em vez de estourar uma caixa
            // fixa. Com o sheet expandido, `baseCoberta` a sobe junto: ela fica
            // acima da altura ATUAL do sheet.
            AnimatedPositioned(
              duration: ReparaDurations.standard,
              left: ReparaSpacing.sm,
              right: ReparaMapView.reservaControles,
              bottom: math.min(
                (widget.baseCoberta ?? base).clamp(0.0, altura - topo) +
                    ReparaSpacing.xxs,
                math.max(0.0, altura - topo - ReparaSpacing.sm),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_avisoTiles)
                    Flexible(child: _AvisoTiles(onDispensar: _dispensarAviso)),
                  if (_avisoTiles) const SizedBox(height: ReparaSpacing.xs),
                  IgnorePointer(
                    child: _Atribuicao(texto: widget.tileSource.attribution),
                  ),
                ],
              ),
            ),

            // Controles de zoom e "centralizar".
            Positioned(
              top: topo + ReparaSpacing.sm,
              right: ReparaSpacing.md,
              bottom: inferior,
              child: Align(
                alignment: Alignment.topRight,
                // Faixa muito curta: os alvos continuam com 48 dp e a coluna
                // rola, em vez de encolher.
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _ControleDoMapa(
                        icone: Icons.add,
                        tooltip: 'Aproximar',
                        onPressed: () => _zoomPor(1),
                      ),
                      const SizedBox(height: ReparaSpacing.xs),
                      _ControleDoMapa(
                        icone: Icons.remove,
                        tooltip: 'Afastar',
                        onPressed: () => _zoomPor(-1),
                      ),
                      const SizedBox(height: ReparaSpacing.xs),
                      _ControleDoMapa(
                        icone: Icons.my_location,
                        tooltip: 'Centralizar no meu local',
                        onPressed: widget.onCentralizar,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Botão redondo de 48 dp sobre o mapa, com tooltip (e semântica) em pt-BR.
class _ControleDoMapa extends StatelessWidget {
  const _ControleDoMapa({
    required this.icone,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icone;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    // O rótulo semântico é explícito (pt-BR) e o Tooltip não o repete.
    return Tooltip(
      message: tooltip,
      excludeFromSemantics: true,
      child: Semantics(
        label: tooltip,
        child: Material(
          color: ReparaColors.surface,
          elevation: 2,
          shape: const CircleBorder(),
          child: IconButton(
            onPressed: onPressed,
            icon: Icon(icone, color: ReparaColors.ink),
            style: IconButton.styleFrom(
              fixedSize: const Size.square(ReparaSizes.minTouchTarget),
              minimumSize: const Size.square(ReparaSizes.minTouchTarget),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ),
      ),
    );
  }
}

/// Atribuição do provedor de tiles (licença dos dados), sobre o mapa.
class _Atribuicao extends StatelessWidget {
  const _Atribuicao({required this.texto});

  final String texto;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: ReparaColors.surface.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(ReparaRadii.sm),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: ReparaSpacing.xs,
          vertical: ReparaSpacing.xxs,
        ),
        child: Text(
          texto,
          style: ReparaTypography.caption.copyWith(color: ReparaColors.ink),
        ),
      ),
    );
  }
}

/// Aviso discreto de tiles indisponíveis; um toque o dispensa.
class _AvisoTiles extends StatelessWidget {
  const _AvisoTiles({required this.onDispensar});

  final VoidCallback onDispensar;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      container: true,
      hint: 'Toque para dispensar',
      child: Material(
        color: ReparaColors.surface,
        elevation: 2,
        borderRadius: BorderRadius.circular(ReparaRadii.md),
        child: InkWell(
          borderRadius: BorderRadius.circular(ReparaRadii.md),
          onTap: onDispensar,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: ReparaSizes.minTouchTarget,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: ReparaSpacing.sm,
                vertical: ReparaSpacing.xs,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const ExcludeSemantics(
                    child: Icon(
                      Icons.cloud_off_outlined,
                      size: 18,
                      color: ReparaColors.inkMuted,
                    ),
                  ),
                  const SizedBox(width: ReparaSpacing.xs),
                  Flexible(
                    child: Text(
                      ReparaMapView.avisoTilesIndisponiveis,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: ReparaTypography.caption.copyWith(
                        color: ReparaColors.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
