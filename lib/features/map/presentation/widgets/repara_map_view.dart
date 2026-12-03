import 'dart:math' as math;
import 'dart:ui' as ui show Path;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/map/data/map_tile_source.dart';
import 'package:repara/features/map/domain/agrupamento.dart';
import 'package:repara/features/map/domain/geocoding_source.dart';
import 'package:repara/features/map/domain/resumo_de_grupo.dart';
import 'package:repara/features/map/presentation/latlng.dart';
import 'package:repara/features/map/presentation/widgets/cluster_marker.dart';
import 'package:repara/features/map/presentation/widgets/demand_marker.dart';
import 'package:repara/features/map/presentation/widgets/fan_overlay.dart';
import 'package:repara/features/map/presentation/widgets/user_location_puck.dart';

/// Toque num cluster do mapa.
///
/// Contrato (AC-7): é chamado uma vez por toque, com os [ids] dos membros
/// (ordem crescente), sempre que o mapa está pronto e algum membro ainda
/// existe em `demandas`. Fora disso o toque é ignorado (sem chamada): um
/// cluster só é desenhado depois de o mapa ficar pronto, então isso só vale
/// para um cluster velho cujos membros saíram das demandas antes do próximo
/// agrupamento.
/// - `zoomMaximo == false`: a view já está levando a câmera (animada, ou
///   instantânea com `MediaQuery.disableAnimations`) até enquadrar todos os
///   membros na faixa visível. A página normalmente não faz nada.
/// - `zoomMaximo == true`: aproximar não separa os membros (mesmo no zoom
///   máximo do provedor, ou porque o enquadramento não ganha zoom) e há mais
///   de [ReparaMapView.maximoNoLeque]: a view NÃO move a câmera e a página
///   deve abrir o modo lista com os [ids].
///
/// Aproximar não separa e há até [ReparaMapView.maximoNoLeque] membros: a
/// view abre o leque e NÃO chama este callback (ver
/// [ReparaMapView.onLequeMudou]).
typedef ClusterTapCallback = void Function(
  List<String> ids, {
  required bool zoomMaximo,
});

/// Função de agrupamento (injetável para testes; padrão [agruparPinos]).
typedef AgrupadorDePinos = List<ItemAgrupado> Function(
  List<PontoParaAgrupar> pontos, {
  ConfigAgrupamento config,
});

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
  /// Animação curta; sem [animado] (ou com `disableAnimations`) o salto é
  /// imediato.
  void centralizarEm(Coordenada alvo, {double? zoom, bool animado = true}) {
    _view?._irPara(alvo.toLatLng(), zoom: zoom, animado: animado);
  }

  /// Leva a câmera até o pino de [alvo]: a ponta fica na coordenada e a caixa
  /// do pino inteira dentro da faixa visível, acima do sheet colapsado.
  void mostrarPino(Coordenada alvo, {bool animado = true}) {
    _view?._irPara(
      alvo.toLatLng(),
      animado: animado,
      extraY: DemandMarker.boxSize.height / 2,
    );
  }

  void dispose() => _mapa.dispose();

  /// Centro da câmera (a área que a pessoa está vendo), ou `null` antes de o
  /// mapa ficar pronto. Usado como proximidade da busca de endereço. A
  /// longitude é normalizada para [-180, 180].
  Coordenada? get centroVisivel {
    final view = _view;
    if (view == null || !view._pronto) return null;
    final centro = _mapa.camera.center;
    return Coordenada(
      latitude: centro.latitude.clamp(-90.0, 90.0),
      longitude: _ReparaMapViewState._normalizarLongitude(centro.longitude),
    );
  }

  /// Leva a câmera até um lugar da busca: enquadra os [limites], quando há, ou
  /// aproxima do ponto [alvo] (zoom [ReparaMapView.zoomLugar]). Animado, salvo
  /// com `disableAnimations`.
  void mostrarLugar(Coordenada alvo, {LimitesDoLugar? limites}) {
    _view?._mostrarLugar(alvo, limites);
  }

  /// Fecha o leque, se aberto (voltar do sistema, troca de filtro, "Fechar"
  /// do cartão da página).
  void fecharLeque() => _view?._fecharLeque();
}

/// Mapa de tiles reais da tela 01 (v2: pinos novos, agrupamento e controles
/// flutuantes).
///
/// Recebe tudo por parâmetros (não lê localização nem providers de demandas):
/// - [origem]: centro inicial do mapa;
/// - [ultimaLeitura] e [precisaoMetros]: ponto (`UserLocationPuck`) e círculo de
///   precisão (em metros) do usuário, só com leitura (privacidade: a
///   coordenada nunca vai para semântica, log ou `toString`);
/// - [demandas] (JÁ filtradas pela página) e [selectedId]: pinos
///   (`DemandMarker`) e clusters (`ClusterMarker`). O selecionado nunca entra
///   num cluster: é sempre desenhado como pino, por último (por cima);
/// - [ocupado]: áreas cobertas por outros widgets (topo e base). A "faixa
///   visível" é o que sobra entre elas: o centro do enquadramento é o centro da
///   faixa e os enquadramentos (toque em cluster) cabem nela.
///
/// Agrupamento: as âncoras (pontas) são projetadas na tela com a câmera, só as
/// da área visível mais uma margem entram em [agruparPinos], e o resultado só é
/// recalculado no FIM de um movimento (arrasto, fling, pinça, zoom por duplo
/// toque ou botões, animação de câmera), quando o zoom inteiro muda, quando as
/// demandas, o selecionado ou o tamanho mudam, no máximo uma vez por frame;
/// entre recálculos o resultado anterior segue o mapa (posições geográficas).
/// Nunca recalcula no `build`.
///
/// Leque (AC-14, AC-15, AC-17): o toque num cluster cujos membros não se
/// separam ao aproximar, com até [maximoNoLeque] membros, abre o leque em volta
/// dele ([FanOverlay]): véu branco sobre o mapa, demais marcadores apagados e
/// sem toque, controles flutuantes ocultos. Fecha por: botão central, toque
/// fora das pílulas (véu, que também deixa o gesto seguir para o mapa),
/// qualquer movimento da câmera, [ReparaMapController.fecharLeque], uma
/// seleção, um membro que some de [demandas] e a aba oculta (`TickerMode`).
/// Uma pílula fecha o leque e chama [onDemandTap]. Cada abertura e
/// fechamento é informado em [onLequeMudou].
///
/// A atribuição do provedor (ADR-005) é sempre desenhada, na base da faixa
/// visível, e nunca coberta por controles. O [TileLayer] é criado uma única vez
/// (recriado só se a fonte ou `disableAnimations` mudarem): cada criação abre
/// um cliente HTTP.
class ReparaMapView extends StatefulWidget {
  const ReparaMapView({
    super.key,
    required this.tileSource,
    required this.origem,
    required this.demandas,
    required this.onDemandTap,
    required this.onClusterTap,
    required this.onCentralizar,
    this.selectedId,
    this.ultimaLeitura,
    this.precisaoMetros,
    this.ocupado = EdgeInsets.zero,
    this.baseCoberta,
    this.onPronto,
    this.controller,
    this.agrupador = agruparPinos,
    this.rotuloDoCentralizar,
    this.onLequeMudou,
  }) : zoom = zoomInicial,
       modoSelecao = false,
       onCentroMudou = null;

  /// Modo seleção (tela "Ajustar local"): pino fixo no centro da view, a pessoa
  /// arrasta o mapa. Sem pinos de demanda, sem agrupamento, sem seleção.
  ///
  /// - [centroInicial]: centro inicial da câmera (o pino fica sobre ele);
  /// - [onCentroMudou]: chamado com o centro da câmera a cada movimento (arrasto,
  ///   fling, zoom, animação do [controller]); não é chamado só pela montagem;
  /// - [ultimaLeitura] e [precisaoMetros]: leitura de referência do GPS, desenhada
  ///   como ponto rotulado "GPS" e círculo de precisão em metros.
  ///
  /// Privacidade: nenhuma coordenada vai para semântica, log ou `toString`. A
  /// atribuição do provedor continua sempre visível; o botão "centralizar" não
  /// existe neste modo (a página oferece o seu).
  const ReparaMapView.selecao({
    super.key,
    required this.tileSource,
    required Coordenada centroInicial,
    required ValueChanged<Coordenada> this.onCentroMudou,
    this.ultimaLeitura,
    this.precisaoMetros,
    this.onPronto,
    this.controller,
    this.zoom = zoomSelecao,
  }) : origem = centroInicial,
       demandas = const [],
       selectedId = null,
       ocupado = EdgeInsets.zero,
       baseCoberta = null,
       agrupador = agruparPinos,
       onDemandTap = _ignorarId,
       onClusterTap = _ignorarCluster,
       onCentralizar = _ignorar,
       rotuloDoCentralizar = null,
       onLequeMudou = null,
       modoSelecao = true;

  static void _ignorarId(String _) {}
  static void _ignorarCluster(List<String> _, {required bool zoomMaximo}) {}
  static void _ignorar() {}

  /// Zoom inicial do mapa (A-4).
  static const double zoomInicial = 16;

  /// Zoom ao ir até um lugar da busca sem limites (nível de rua).
  static const double zoomLugar = 16;

  /// Zoom máximo ao enquadrar os limites de um lugar da busca.
  static const double zoomMaximoLugar = 17;

  /// Zoom inicial do modo seleção: perto o bastante para o limite de 100 m
  /// caber na tela e o pino ser posicionado com precisão.
  static const double zoomSelecao = 18;

  /// Rótulo do ponto da leitura do GPS no modo seleção.
  static const String rotuloGps = 'GPS';

  /// Rótulo semântico do pino central do modo seleção (sem coordenada).
  static const String rotuloPinoCentral =
      'Pino da ocorrência, no centro do mapa';

  /// Máximo de membros inseparáveis que abrem em leque; acima disso o toque
  /// abre o modo lista (AC-14).
  static const int maximoNoLeque = 8;

  /// Chave do véu do leque aberto.
  static const Key lequeVeuKey = ValueKey('leque-veu');

  /// Opacidade dos demais pinos e clusters com o leque aberto.
  static const double opacidadeSobLeque = 0.45;

  /// Duração das animações de câmera.
  static const Duration duracaoAnimacao = Duration(milliseconds: 280);

  /// Texto do aviso de tiles indisponíveis (AC-13): não afirma só "sem
  /// internet", pois o servidor também pode responder com erro.
  static const String avisoTilesIndisponiveis =
      'Mapa indisponível. Verifique sua conexão';

  /// Rótulos (tooltip e semântica) dos controles flutuantes.
  static const String rotuloCentralizar = 'Centralizar na minha localização';
  static const String rotuloAproximar = 'Aproximar';
  static const String rotuloAfastar = 'Afastar';

  /// Largura reservada, à direita, à coluna de controles.
  static const double reservaControles =
      ReparaSpacing.md + ReparaSizes.floatingControlSize + ReparaSpacing.sm;

  /// Altura que a atribuição ocupa acima da base da faixa visível (texto
  /// quebrado na largura que sobra, mais o preenchimento e a folga sob ela),
  /// para a página reservar esse espaço quando uma ficha deixa só o CTA entre o
  /// topo e ela.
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

  /// Demandas já filtradas (status e categoria) pela camada de aplicação.
  final List<DemandaProxima> demandas;
  final String? selectedId;
  final Coordenada? ultimaLeitura;

  /// Precisão da última leitura, em metros (raio do círculo de precisão).
  final double? precisaoMetros;

  /// Áreas cobertas por widgets sobre o mapa (topo e base); ver a doc da classe.
  /// Mudar este valor reenquadra a câmera sem animar (o que estava no centro da
  /// faixa continua no centro dela).
  final EdgeInsets ocupado;

  /// Altura, a partir da base, coberta agora por uma ficha (e pelo CTA, se
  /// visível). Só a atribuição e o aviso de tiles a usam, para ficarem sempre
  /// acima dela; não move a câmera. Se nula, vale `ocupado.bottom`.
  final double? baseCoberta;

  /// Chamado quando o mapa fica pronto (câmera utilizável), depois de qualquer
  /// movimento pendente.
  final VoidCallback? onPronto;

  /// Toque num pino de demanda, com o id dela.
  final ValueChanged<String> onDemandTap;

  /// Toque num cluster; ver o contrato em [ClusterTapCallback].
  final ClusterTapCallback onClusterTap;

  /// Toque em "Centralizar na minha localização". A página lê o GPS e move a
  /// câmera.
  final VoidCallback onCentralizar;

  /// Tooltip e rótulo do botão de centralizar; nulo vale [rotuloCentralizar].
  /// Num lugar escolhido, sem a posição do usuário, a página passa "Usar minha
  /// localização" (o toque faz a ação do motivo).
  final String? rotuloDoCentralizar;

  /// Leque aberto (com os ids dos membros, em ordem crescente) ou fechado
  /// (`null`), por qualquer caminho. A página troca o CTA pelo cartão do
  /// leque e trata o voltar do sistema.
  final ValueChanged<List<String>?>? onLequeMudou;

  final ReparaMapController? controller;

  /// Função de agrupamento. Só testes a trocam (contar chamadas).
  final AgrupadorDePinos agrupador;

  /// Zoom inicial (e o de um "pulo" por origem nova).
  final double zoom;

  /// Verdadeiro no modo seleção ([ReparaMapView.selecao]).
  final bool modoSelecao;

  /// Centro da câmera depois de um movimento (só no modo seleção).
  final ValueChanged<Coordenada>? onCentroMudou;

  @override
  State<ReparaMapView> createState() => _ReparaMapViewState();
}

/// O que é desenhado para um item agrupado: um pino ou um cluster, já na
/// posição GEOGRÁFICA em que é ancorado (o cluster, no centroide).
class _Desenho {
  const _Desenho({required this.ids, required this.ponto, this.abre = false});

  final List<String> ids;
  final LatLng ponto;

  /// Cluster cujos membros não se separam ao aproximar: o toque abre (leque
  /// ou lista) em vez de aproximar (AC-13, AC-14).
  final bool abre;

  bool get cluster => ids.length > 1;
}

class _ReparaMapViewState extends State<ReparaMapView>
    with SingleTickerProviderStateMixin {
  static const Crs _crs = Epsg3857();

  /// Margem, em pixels, além da tela dentro da qual os pinos entram no
  /// agrupamento (o custo do agrupamento é cúbico: não passar o mapa todo).
  static const double _margemViewport = 128;

  late final AnimationController _animacao =
      AnimationController(vsync: this, duration: ReparaMapView.duracaoAnimacao)
        ..addListener(_aoAnimar)
        ..addStatusListener(_aoMudarStatus);

  ReparaMapController? _proprio;
  late final MapOptions _opcoes;
  TileLayer? _tileLayer;
  bool? _reduzirTiles;
  bool _reduzirAnimacoes = false;
  bool? _retinaTiles;
  double _pixelRatio = 1.0;
  int _geracaoTiles = 0;
  bool _avisoTiles = false;
  bool _pronto = false;
  VoidCallback? _pendente;

  List<_Desenho> _itens = const [];
  Map<String, DemandaProxima> _porId = const {};
  int? _zoomAgrupado;
  bool _recalculoAgendado = false;

  /// Leque aberto: ids dos membros e o ponto geográfico do cluster; `null`
  /// com o leque fechado.
  List<String>? _lequeIds;
  LatLng? _lequeCentro;

  /// Leque fechado durante o build com o aviso à página ainda por vir (no
  /// callback pós-frame). Se o mapa for desmontado antes, o `dispose` avisa.
  bool _fechamentoPendente = false;

  /// Verdadeiro durante um movimento de câmera que não fecha o leque (o
  /// reenquadramento por mudança de `ocupado`).
  bool _movimentoNeutro = false;

  /// Último centro informado em [ReparaMapView.onCentroMudou].
  LatLng? _ultimoCentro;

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
    _indexar();
    _ultimoCentro = widget.origem.toLatLng();
    _deslocAplicado = _deslocamento();
    _opcoes = MapOptions(
      initialCenter: _centroPara(
        widget.origem.toLatLng(),
        widget.zoom,
        _deslocamento(),
      ),
      initialZoom: _limitarZoom(widget.zoom),
      minZoom: widget.tileSource.minZoom,
      maxZoom: widget.tileSource.maxZoom,
      // Fundo neutro nas áreas sem tile (AC-13).
      backgroundColor: ReparaColors.mapCanvas,
      interactionOptions: InteractionOptions(
        // Pan, pinça e duplo toque ligados; rotação desligada (AC-2).
        flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
        cursorKeyboardRotationOptions: CursorKeyboardRotationOptions.disabled(),
      ),
      onMapReady: _aoFicarPronto,
      onPointerDown: _aoTocarNoMapa,
      onMapEvent: _aoEventoDoMapa,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduzirAnimacoes = MediaQuery.disableAnimationsOf(context);
    _pixelRatio = MediaQuery.devicePixelRatioOf(context);
    // Aba oculta (troca de aba no shell): o leque não sobrevive (AC-17).
    if (!TickerMode.valuesOf(context).enabled) _fecharLeque();
    // A camada nasce aqui (precisa do contexto) e só é refeita se um flag mudar
    // (reduzir animações ou 1x/@2x pela densidade da tela).
    if (_tileLayer == null ||
        _reduzirTiles != _reduzirAnimacoes ||
        _retinaTiles != widget.tileSource.usaRetinaEm(_pixelRatio)) {
      _recriarTileLayer();
    }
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
      _recriarTileLayer();
    }
    // Faixa visível mudou (altura do cabeçalho medida, texto maior...): o que
    // estava no centro da faixa continua nele, sem animar.
    _reenquadrar();
    if (oldWidget.origem != widget.origem) {
      // Origem nova (troca de estado ou "centralizar" muito longe): salta, em
      // vez de animar pelo caminho inteiro e pedir tiles intermediários.
      _irPara(widget.origem.toLatLng(), zoom: widget.zoom, animado: false);
    }
    if (!_mesmasDemandas(oldWidget.demandas, widget.demandas)) {
      _indexar();
      // Recarga em que um membro do leque some (AC-17).
      final leque = _lequeIds;
      if (leque != null && leque.any((id) => _porId[id] == null)) {
        _fecharLeque();
      }
      _agendarRecalculo();
    } else if (oldWidget.selectedId != widget.selectedId) {
      _agendarRecalculo();
    }
    // Uma seleção (pino, pílula, "Ver no mapa") fecha o leque.
    if (widget.selectedId != null &&
        oldWidget.selectedId != widget.selectedId) {
      _fecharLeque();
    }
  }

  @override
  void dispose() {
    // Mapa desmontado com o leque aberto: a página é avisada depois do frame
    // (a árvore está travada agora).
    final aoMudarLeque = widget.onLequeMudou;
    if ((_lequeIds != null || _fechamentoPendente) && aoMudarLeque != null) {
      _fechamentoPendente = false;
      WidgetsBinding.instance.addPostFrameCallback((_) => aoMudarLeque(null));
    }
    if (_controle._view == this) _controle._view = null;
    _animacao.dispose();
    _proprio?.dispose();
    super.dispose();
  }

  static bool _mesmasDemandas(List<DemandaProxima> a, List<DemandaProxima> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _indexar() {
    _porId = {for (final d in widget.demandas) d.id: d};
  }

  void _recriarTileLayer() {
    _reduzirTiles = _reduzirAnimacoes;
    _retinaTiles = widget.tileSource.usaRetinaEm(_pixelRatio);
    _geracaoTiles++;
    _tileLayer = widget.tileSource.criarTileLayer(
      onTileFailure: _aoFalharTile,
      reduzirAnimacoes: _reduzirAnimacoes,
      pixelRatio: _pixelRatio,
    );
  }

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
    _agendarRecalculo();
    widget.onPronto?.call();
  }

  void _aoTocarNoMapa(Object _, LatLng _) {
    final animando = _animacao.isAnimating;
    _pararAnimacao();
    // A animação interrompida não chega ao status `completed`: o
    // reagrupamento do ponto onde a câmera parou é pedido aqui.
    if (animando) _agendarRecalculo();
  }

  void _pararAnimacao() {
    _animacao.stop();
    _zoomPendente = null;
    _pivoZoom = null;
  }

  void _aoMudarStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _zoomPendente = null;
      _pivoZoom = null;
      _agendarRecalculo();
    }
  }

  // --- Agrupamento --------------------------------------------------------

  /// Eventos que fecham um movimento (arrasto, fling, duplo toque, rolagem,
  /// mudança de tamanho) ou mudam o zoom inteiro pedem novo agrupamento. Os
  /// quadros intermediários de um arrasto não.
  void _aoEventoDoMapa(MapEvent evento) {
    if (!_pronto) return;
    if (widget.modoSelecao) {
      _notificarCentro(evento);
      return;
    }
    // Qualquer movimento da câmera (gesto, botões, animação, controle) fecha
    // o leque (AC-17); a mudança de tamanho e o reenquadramento não.
    if (evento is MapEventWithMove &&
        evento is! MapEventNonRotatedSizeChange &&
        !_movimentoNeutro) {
      _fecharLeque();
    }
    final fim =
        evento is MapEventMoveEnd ||
        evento is MapEventFlingAnimationEnd ||
        evento is MapEventDoubleTapZoomEnd ||
        evento is MapEventScrollWheelZoom ||
        evento is MapEventRotateEnd ||
        evento is MapEventNonRotatedSizeChange;
    if (fim || evento.camera.zoom.round() != _zoomAgrupado) {
      _agendarRecalculo();
    }
  }

  /// Modo seleção: informa o centro da câmera quando ele muda. A mudança de
  /// tamanho é ignorada (acontece durante o layout e não move o centro).
  void _notificarCentro(MapEvent evento) {
    if (evento is MapEventNonRotatedSizeChange) return;
    final centro = evento.camera.center;
    if (centro == _ultimoCentro) return;
    _ultimoCentro = centro;
    // O mapa se repete ao arrastar além do antimeridiano: o centro da câmera
    // pode passar de ±180, mas a coordenada informada fica no intervalo
    // válido.
    widget.onCentroMudou?.call(
      Coordenada(
        latitude: centro.latitude.clamp(-90.0, 90.0),
        longitude: _normalizarLongitude(centro.longitude),
      ),
    );
  }

  /// Leva [longitude] para o intervalo [-180, 180] (volta por múltiplos de
  /// 360); valores já dentro do intervalo não mudam.
  static double _normalizarLongitude(double longitude) {
    if (longitude >= -180 && longitude <= 180) return longitude;
    return ((longitude + 180) % 360 + 360) % 360 - 180;
  }

  /// No máximo um recálculo por frame, feito no início do próximo (nunca no
  /// `build`). Sem efeito no modo seleção (não há pinos nem clusters).
  void _agendarRecalculo() {
    if (widget.modoSelecao || _recalculoAgendado) return;
    _recalculoAgendado = true;
    WidgetsBinding.instance.scheduleFrameCallback((_) {
      _recalculoAgendado = false;
      if (mounted) _recalcular();
    });
  }

  void _recalcular() {
    if (!_pronto) return;
    final camera = _controle._mapa.camera;
    _zoomAgrupado = camera.zoom.round();
    final selecionada = widget.selectedId;
    final area = (Offset.zero & camera.nonRotatedSize).inflate(_margemViewport);
    final pontos = <PontoParaAgrupar>[];
    for (final d in widget.demandas) {
      // O selecionado fica fora dos clusters: sempre aparece como pino.
      if (d.id == selecionada) continue;
      final p = camera.latLngToScreenOffset(d.posicaoMapa.toLatLng());
      if (area.contains(p)) {
        pontos.add(PontoParaAgrupar(id: d.id, x: p.dx, y: p.dy));
      }
    }
    final itens = widget.agrupador(pontos);
    setState(() {
      _itens = [
        for (final item in itens)
          switch (item) {
            PinoIsolado(:final id) => _Desenho(
              ids: [id],
              ponto: _porId[id]!.posicaoMapa.toLatLng(),
            ),
            // A decisão "aproximar x abrir" é a mesma do toque, para o rótulo
            // (AC-13) e o toque (AC-14) concordarem. Custo limitado aos
            // clusters da área visível, só no fim do movimento.
            Cluster(:final ids, :final centroide) => _Desenho(
              ids: ids,
              ponto: camera.screenOffsetToLatLng(
                Offset(centroide.x, centroide.y),
              ),
              abre: _aproximacao(ids, camera)?.separa == false,
            ),
          },
      ];
    });
  }

  /// Enquadramento que aproxima dos membros [ids] a partir de [camera] e se
  /// ele os separa (reagrupados na câmera nova, não ficam num cluster só);
  /// `null` se nenhum membro existe mais.
  ({MapCamera alvo, bool separa})? _aproximacao(
    List<String> ids,
    MapCamera camera,
  ) {
    final membros = [
      for (final id in ids)
        if (_porId[id] case final d?) (id: id, ponto: d.posicaoMapa.toLatLng()),
    ];
    if (membros.isEmpty) return null;
    final alvo = CameraFit.bounds(
      bounds: LatLngBounds.fromPoints([for (final m in membros) m.ponto]),
      padding: _paddingDeEnquadramento(),
      maxZoom: widget.tileSource.maxZoom,
      // Nunca afasta: o ganho de zoom é o que separa os membros.
      minZoom: camera.zoom,
    ).fit(camera);
    final projetados = <PontoParaAgrupar>[];
    for (final m in membros) {
      final p = alvo.latLngToScreenOffset(m.ponto);
      projetados.add(PontoParaAgrupar(id: m.id, x: p.dx, y: p.dy));
    }
    final separados = widget.agrupador(projetados);
    final junto = separados.length == 1 && separados.single is Cluster;
    return (alvo: alvo, separa: !junto);
  }

  /// Toque no cluster [ids] (no ponto [ponto]): enquadra os membros na faixa
  /// visível; se não houver como separá-los, abre o leque (até
  /// [ReparaMapView.maximoNoLeque]) ou avisa a página para abrir a lista (ver
  /// [ClusterTapCallback]).
  void _aoTocarCluster(List<String> ids, LatLng ponto) {
    if (!_pronto) return;
    final decisao = _aproximacao(ids, _controle._mapa.camera);
    if (decisao == null) return;
    if (decisao.separa) {
      widget.onClusterTap(ids, zoomMaximo: false);
      _mover(decisao.alvo.center, decisao.alvo.zoom, animado: true);
      return;
    }
    final existentes = [
      for (final id in ids)
        if (_porId.containsKey(id)) id,
    ];
    if (existentes.length > ReparaMapView.maximoNoLeque) {
      widget.onClusterTap(ids, zoomMaximo: true);
      return;
    }
    _abrirLeque(existentes, ponto);
  }

  // --- Leque --------------------------------------------------------------

  void _abrirLeque(List<String> ids, LatLng ponto) {
    _pararAnimacao();
    // Reaberto antes do aviso de fechamento: o aviso de abertura o substitui.
    _fechamentoPendente = false;
    setState(() {
      _lequeIds = ids;
      _lequeCentro = ponto;
    });
    widget.onLequeMudou?.call(List.unmodifiable(ids));
  }

  /// Fecha o leque, se aberto. Durante o build (atualização do widget,
  /// dependências, eventos de layout) a página só é avisada depois do frame.
  void _fecharLeque() {
    if (_lequeIds == null) return;
    _lequeIds = null;
    _lequeCentro = null;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      _fechamentoPendente = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_fechamentoPendente) return;
        _fechamentoPendente = false;
        if (!mounted || _lequeIds != null) return;
        setState(() {});
        widget.onLequeMudou?.call(null);
      });
      return;
    }
    if (mounted) setState(() {});
    widget.onLequeMudou?.call(null);
  }

  /// Pílula do leque: fecha o leque e seleciona a demanda como um pino.
  void _escolherDoLeque(String id) {
    _fecharLeque();
    widget.onDemandTap(id);
  }

  /// Câmera até um lugar da busca (ver [ReparaMapController.mostrarLugar]).
  void _mostrarLugar(Coordenada alvo, LimitesDoLugar? limites) {
    void executar() {
      if (limites == null) {
        _irPara(alvo.toLatLng(), zoom: ReparaMapView.zoomLugar);
        return;
      }
      final camera = _controle._mapa.camera;
      final ajuste = CameraFit.bounds(
        bounds: LatLngBounds(
          LatLng(limites.sul, limites.oeste),
          LatLng(limites.norte, limites.leste),
        ),
        padding: _paddingDeEnquadramento(),
        maxZoom: math.min(
          ReparaMapView.zoomMaximoLugar,
          widget.tileSource.maxZoom,
        ),
        minZoom: widget.tileSource.minZoom,
      ).fit(camera);
      _mover(ajuste.center, ajuste.zoom, animado: true);
    }

    if (_pronto) {
      executar();
    } else {
      _pendente = executar;
    }
  }

  /// Folga, em pixels, entre os membros enquadrados e as bordas da faixa
  /// visível: a caixa do pino sobe acima da ponta e a coluna de controles fica
  /// à direita.
  EdgeInsets _paddingDeEnquadramento() {
    final o = widget.ocupado;
    return EdgeInsets.fromLTRB(
      o.left + DemandMarker.boxSize.width / 2 + ReparaSpacing.sm,
      o.top + DemandMarker.boxSize.height + ReparaSpacing.xs,
      o.right + ReparaMapView.reservaControles + DemandMarker.boxSize.width / 2,
      o.bottom + ReparaSpacing.xxxl + ReparaSpacing.xs,
    );
  }

  // --- Câmera -------------------------------------------------------------

  /// Deslocamento, em pixels, do centro da faixa visível em relação ao centro
  /// do widget (para baixo se o topo é mais ocupado que a base).
  Offset _deslocamento({double extraY = 0}) {
    final o = widget.ocupado;
    return Offset((o.left - o.right) / 2, (o.top - o.bottom) / 2 + extraY);
  }

  /// Centro da câmera que deixa [alvo] no ponto [deslocamento] do centro.
  LatLng _centroPara(LatLng alvo, double zoom, Offset deslocamento) {
    // Sem deslocamento o alvo já é o centro (evita a perda do ida e volta).
    if (deslocamento == Offset.zero) return alvo;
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
    // O que estava no centro da faixa continua nele: o leque (preso ao ponto
    // geográfico do cluster) não fecha.
    _movimentoNeutro = true;
    try {
      _controle._mapa.move(
        _corrigirCentro(camera.center, camera.zoom, velho, novo),
        camera.zoom,
      );
    } finally {
      _movimentoNeutro = false;
    }
    _agendarRecalculo();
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

  /// Move a câmera. Com `disableAnimations` o movimento é sempre instantâneo.
  /// Fecha o leque (a câmera vai mudar).
  void _mover(LatLng centro, double zoom, {required bool animado}) {
    _pararAnimacao();
    _fecharLeque();
    if (!animado || _reduzirAnimacoes) {
      _controle._mapa.move(centro, zoom);
      _agendarRecalculo();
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

  // --- Desenho ------------------------------------------------------------

  /// Categorias dos membros [ids] para o anel do cluster (AC-12). Membros
  /// que já saíram de `demandas` são ignorados.
  List<ParcelaDeCategoria> _resumoDoGrupo(List<String> ids) {
    final codigos = <String>[];
    final nomes = <String, String>{};
    for (final id in ids) {
      final d = _porId[id];
      if (d == null) continue;
      codigos.add(d.categoria.codigo);
      nomes[d.categoria.codigo] = d.categoria.nome;
    }
    return resumoDeCategorias(codigos, nomes: nomes);
  }

  /// Marcadores de demandas: pinos e clusters agrupados, e o selecionado por
  /// último (por cima de tudo).
  List<Marker> _marcadores() {
    final selecionada = widget.selectedId;
    final marcadores = <Marker>[];
    for (final item in _itens) {
      if (item.cluster) {
        final caixa = ClusterMarker.boxSizeFor(item.ids.length);
        marcadores.add(
          Marker(
            key: ValueKey('cluster-${item.ids.join(',')}'),
            point: item.ponto,
            width: caixa.width,
            height: caixa.height,
            child: ClusterMarker(
              count: item.ids.length,
              segmentos: _resumoDoGrupo(item.ids),
              abreLeque: item.abre,
              onTap: () => _aoTocarCluster(item.ids, item.ponto),
            ),
          ),
        );
      } else {
        final demanda = _porId[item.ids.single];
        // O selecionado é desenhado no fim; um agrupamento ainda sem a nova
        // seleção não pode repeti-lo (chave duplicada).
        if (demanda == null || demanda.id == selecionada) continue;
        marcadores.add(_marcadorDePino(demanda, selecionado: false));
      }
    }
    final demandaSelecionada = selecionada == null ? null : _porId[selecionada];
    if (demandaSelecionada != null) {
      marcadores.add(_marcadorDePino(demandaSelecionada, selecionado: true));
    }
    return marcadores;
  }

  Marker _marcadorDePino(DemandaProxima d, {required bool selecionado}) {
    return Marker(
      key: ValueKey('pino-${d.id}'),
      point: d.posicaoMapa.toLatLng(),
      width: DemandMarker.boxSize.width,
      height: DemandMarker.boxSize.height,
      // A ponta do pino é a base central da caixa.
      alignment: DemandMarker.markerAlignment,
      child: DemandMarker(
        codigoCategoria: d.categoria.codigo,
        nomeCategoria: d.categoria.nome,
        relatos: d.relatos,
        selected: selecionado,
        onTap: () => widget.onDemandTap(d.id),
      ),
    );
  }

  /// Leque aberto sobre a faixa visível (entre o topo ocupado e a atribuição
  /// acima da base coberta); `null` com o leque fechado.
  Widget? _leque(BuildContext context, BoxConstraints constraints) {
    final ids = _lequeIds;
    final ponto = _lequeCentro;
    if (ids == null || ponto == null || !_pronto) return null;
    final membros = [
      for (final id in ids)
        if (_porId[id] case final d?)
          MembroDoLeque(
            id: d.id,
            codigoCategoria: d.categoria.codigo,
            nomeCategoria: d.categoria.nome,
            relatos: d.relatos,
          ),
    ];
    if (membros.isEmpty) return null;
    final altura = constraints.maxHeight;
    final largura = constraints.maxWidth;
    final topo = widget.ocupado.top.clamp(0.0, altura);
    final coberta = math.max(widget.ocupado.bottom, widget.baseCoberta ?? 0);
    final atribuicao = ReparaMapView.alturaDaAtribuicao(
      context,
      texto: widget.tileSource.attribution,
      largura: largura,
    );
    final base = math.max(topo, altura - coberta - atribuicao);
    return FanOverlay(
      centro: _controle._mapa.camera.latLngToScreenOffset(ponto),
      membros: membros,
      areaVisivel: Rect.fromLTRB(0, topo, largura, base),
      onEscolher: _escolherDoLeque,
      onFechar: _fecharLeque,
    );
  }

  @override
  Widget build(BuildContext context) {
    final leitura = widget.ultimaLeitura;
    final precisao = widget.precisaoMetros;
    final tileLayer = _tileLayer;
    return LayoutBuilder(
      builder: (context, constraints) {
        final altura = constraints.maxHeight;
        final topo = widget.ocupado.top.clamp(0.0, altura);
        final base = widget.ocupado.bottom.clamp(0.0, altura - topo);
        final inferior = math.min(
          base + ReparaSpacing.sm,
          math.max(0.0, altura - topo - ReparaSpacing.sm),
        );
        final leque = widget.modoSelecao ? null : _leque(context, constraints);
        final lequeAberto = leque != null;

        return Stack(
          fit: StackFit.expand,
          children: [
            FlutterMap(
              mapController: _controle._mapa,
              options: _opcoes,
              children: [
                if (tileLayer != null)
                  KeyedSubtree(
                    key: ValueKey<int>(_geracaoTiles),
                    child: tileLayer,
                  ),
                if (leitura != null && precisao != null && precisao > 0)
                  CircleLayer(
                    circles: [
                      CircleMarker(
                        point: leitura.toLatLng(),
                        radius: precisao,
                        useRadiusInMeter: true,
                        color: ReparaColors.mapUserDotHalo,
                        borderColor: ReparaColors.userLocation.withValues(
                          alpha: 0.4,
                        ),
                        borderStrokeWidth: 1,
                      ),
                    ],
                  ),
                if (leitura != null)
                  MarkerLayer(
                    markers: [
                      Marker(
                        key: const ValueKey('usuario'),
                        point: leitura.toLatLng(),
                        width: UserLocationPuck.haloDiameter,
                        height: UserLocationPuck.haloDiameter,
                        child: IgnorePointer(
                          child: widget.modoSelecao
                              ? const _PontoGps()
                              : const UserLocationPuck(),
                        ),
                      ),
                    ],
                  ),
                // Com o leque aberto os demais pinos e clusters ficam apagados
                // e sem toque (AC-15).
                if (!widget.modoSelecao)
                  IgnorePointer(
                    ignoring: lequeAberto,
                    child: Opacity(
                      opacity: lequeAberto
                          ? ReparaMapView.opacidadeSobLeque
                          : 1,
                      child: MarkerLayer(markers: _marcadores()),
                    ),
                  ),
              ],
            ),

            // Modo seleção: pino fixo cuja ponta fica no centro exato da view.
            if (widget.modoSelecao)
              const IgnorePointer(child: Center(child: _PinoCentral())),

            // Leque: véu branco sobre o mapa (um toque nele fecha o leque e o
            // gesto segue para o mapa) e, por cima, o leque.
            if (leque != null) ...[
              Positioned.fill(
                child: Listener(
                  key: ReparaMapView.lequeVeuKey,
                  behavior: HitTestBehavior.translucent,
                  onPointerDown: (_) => _fecharLeque(),
                  child: IgnorePointer(
                    child: ColoredBox(
                      color: ReparaColors.surface.withValues(alpha: 0.38),
                    ),
                  ),
                ),
              ),
              Positioned.fill(child: leque),
            ],

            // Atribuição e aviso de tiles (ADR-005): coluna na base da faixa
            // visível, à esquerda da coluna de controles. A atribuição fica
            // sempre na base (nunca sob ficha, CTA ou controles); o aviso fica
            // acima dela. Sem `top`: a coluna cresce para cima conforme o
            // texto (escala grande, faixa curta) em vez de estourar uma caixa
            // fixa. Com uma ficha aberta, `baseCoberta` a sobe junto.
            AnimatedPositioned(
              duration: _reduzirAnimacoes
                  ? Duration.zero
                  : ReparaDurations.standard,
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

            // Controles flutuantes: zoom e "centralizar", no canto inferior
            // direito da faixa visível. Ocultos com o leque aberto (protótipo
            // m11): o leque usa a largura toda.
            if (!lequeAberto)
              Positioned(
                top: topo + ReparaSpacing.sm,
                right: ReparaSpacing.md,
                bottom: inferior,
                child: Align(
                  alignment: Alignment.bottomRight,
                  // Faixa muito curta: os alvos continuam com 48 dp ou mais e a
                  // coluna rola, em vez de encolher.
                  child: SingleChildScrollView(
                    reverse: true,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _CartaoFlutuante(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _BotaoDoMapa(
                                icone: Icons.add,
                                tooltip: ReparaMapView.rotuloAproximar,
                                onPressed: () => _zoomPor(1),
                              ),
                              const SizedBox(
                                width: ReparaSizes.floatingControlSize - 16,
                                child: Divider(
                                  height: ReparaSizes.hairline,
                                  thickness: ReparaSizes.hairline,
                                  color: ReparaColors.border,
                                ),
                              ),
                              _BotaoDoMapa(
                                icone: Icons.remove,
                                tooltip: ReparaMapView.rotuloAfastar,
                                onPressed: () => _zoomPor(-1),
                              ),
                            ],
                          ),
                        ),
                        if (!widget.modoSelecao) ...[
                          const SizedBox(height: ReparaSpacing.xs),
                          _CartaoFlutuante(
                            child: _BotaoDoMapa(
                              icone: Icons.my_location,
                              tooltip:
                                  widget.rotuloDoCentralizar ??
                                  ReparaMapView.rotuloCentralizar,
                              onPressed: widget.onCentralizar,
                              cor: ReparaColors.brandPrimary,
                            ),
                          ),
                        ],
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

/// Pino do modo seleção: gota na cor da marca com a ponta na base central da
/// caixa, posicionada acima do centro da view (a ponta é o centro exato).
class _PinoCentral extends StatelessWidget {
  const _PinoCentral();

  static const Size tamanho = Size(36, 48);

  @override
  Widget build(BuildContext context) {
    return Padding(
      // O dobro da altura, centralizado: a caixa ocupa a metade de cima e a
      // ponta toca o centro.
      padding: EdgeInsets.only(bottom: tamanho.height),
      child: Semantics(
        label: ReparaMapView.rotuloPinoCentral,
        image: true,
        excludeSemantics: true,
        child: SizedBox.fromSize(
          size: tamanho,
          child: const CustomPaint(painter: _PinoPainter()),
        ),
      ),
    );
  }
}

class _PinoPainter extends CustomPainter {
  const _PinoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final raio = size.width / 2;
    final centro = Offset(raio, raio);
    final ponta = Offset(raio, size.height);
    // Tangentes da ponta ao círculo da cabeça.
    final d = (ponta - centro).distance;
    final angulo = math.acos(raio / d);
    final base = math.atan2(ponta.dy - centro.dy, ponta.dx - centro.dx);
    final a = centro + Offset.fromDirection(base - angulo, raio);
    final b = centro + Offset.fromDirection(base + angulo, raio);
    final gota = ui.Path()
      ..addOval(Rect.fromCircle(center: centro, radius: raio))
      ..moveTo(a.dx, a.dy)
      ..lineTo(ponta.dx, ponta.dy)
      ..lineTo(b.dx, b.dy)
      ..close();
    canvas
      ..drawShadow(gota, const Color(0x66000000), 3, false)
      ..drawPath(gota, Paint()..color = ReparaColors.brandPrimary)
      ..drawCircle(centro, raio * 0.4, Paint()..color = ReparaColors.onBrand);
  }

  @override
  bool shouldRepaint(covariant _PinoPainter old) => false;
}

/// Ponto da leitura do GPS no modo seleção: o mesmo ponto do usuário, com o
/// rótulo "GPS" logo abaixo. Não recebe coordenada.
class _PontoGps extends StatelessWidget {
  const _PontoGps();

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        const UserLocationPuck(),
        Positioned(
          top: UserLocationPuck.haloDiameter - ReparaSpacing.xxs,
          left: 0,
          width: UserLocationPuck.haloDiameter,
          height: 24,
          child: OverflowBox(
            maxWidth: 96,
            maxHeight: 48,
            alignment: Alignment.topCenter,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: ReparaColors.surface.withValues(alpha: 0.9),
                borderRadius: BorderRadius.circular(ReparaRadii.sm),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: ReparaSpacing.xs,
                  vertical: 2,
                ),
                child: Text(
                  ReparaMapView.rotuloGps,
                  style: ReparaTypography.caption.copyWith(
                    color: ReparaColors.userLocation,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Superfície flutuante do design (raio 16, sombra `floating`).
class _CartaoFlutuante extends StatelessWidget {
  const _CartaoFlutuante({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    const raio = BorderRadius.all(Radius.circular(ReparaRadii.floating));
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: ReparaColors.surface,
        borderRadius: raio,
        boxShadow: ReparaShadows.floating,
      ),
      child: ClipRRect(
        borderRadius: raio,
        child: Material(type: MaterialType.transparency, child: child),
      ),
    );
  }
}

/// Botão de 52 dp sobre o mapa, com tooltip (e semântica) em pt-BR.
class _BotaoDoMapa extends StatelessWidget {
  const _BotaoDoMapa({
    required this.icone,
    required this.tooltip,
    required this.onPressed,
    this.cor = ReparaColors.ink,
  });

  final IconData icone;
  final String tooltip;
  final VoidCallback onPressed;
  final Color cor;

  @override
  Widget build(BuildContext context) {
    // O rótulo semântico é explícito (pt-BR) e o Tooltip não o repete.
    return Tooltip(
      message: tooltip,
      excludeFromSemantics: true,
      child: Semantics(
        label: tooltip,
        child: IconButton(
          onPressed: onPressed,
          icon: Icon(icone, color: cor),
          style: IconButton.styleFrom(
            fixedSize: const Size.square(ReparaSizes.floatingControlSize),
            minimumSize: const Size.square(ReparaSizes.floatingControlSize),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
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
