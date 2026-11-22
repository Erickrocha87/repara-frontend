import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:repara/app/router/app_routes.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/application/nearby_demands_state.dart';
import 'package:repara/features/demands/data/mock/demo_layout.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/map/application/map_clock.dart';
import 'package:repara/features/map/application/map_origin_controller.dart';
import 'package:repara/features/map/application/map_origin_state.dart';
import 'package:repara/features/map/application/map_search_controller.dart';
import 'package:repara/features/map/data/map_tile_source.dart';
import 'package:repara/features/map/data/maptiler_geocoding_source.dart';
import 'package:repara/features/map/domain/geocoding_source.dart';
import 'package:repara/features/map/presentation/widgets/category_filter_chips.dart';
import 'package:repara/features/map/presentation/widgets/demand_sheet.dart';
import 'package:repara/features/map/presentation/widgets/map_location_states.dart';
import 'package:repara/features/map/presentation/widgets/map_search_field.dart';
import 'package:repara/features/map/presentation/widgets/map_search_results.dart';
import 'package:repara/features/map/presentation/widgets/repara_map_view.dart';
import 'package:repara/features/report/application/report_providers.dart';

/// Tela 01 — Mapa (design m02).
///
/// Mapa de tiles reais ([ReparaMapView]) em tela cheia, centrado na posição do
/// usuário, com o que flutua sobre ele:
/// - no topo, a busca de endereço (quando há chave) e os chips de filtro por
///   categoria ([CategoryFilterChips]);
/// - na base, o CTA "Registrar problema" (pill com ícone de câmera);
/// - cartões flutuantes ([MapFloatingCard]) logo abaixo do topo para os
///   estados: permissão/região de demonstração, "Obtendo sua localização…",
///   carregamento, vazio, erro das demandas e filtro sem resultado.
///
/// Consome `mapOriginControllerProvider` (origem e leitura da localização) e
/// `nearbyDemandsControllerProvider` (demandas ao redor da origem e filtro de
/// categoria); não faz chamadas de repositório nem de GPS diretamente. Não há
/// lista de demandas na tela (Q4); os pinos e clusters do mapa são os botões.
///
/// Localização (AC-7 a AC-12): ao abrir, a leitura começa sem abrir o diálogo
/// do SO. Sem permissão, o mapa mostra a região de demonstração com um cartão
/// ([MapLocationCard]); só "Permitir localização" abre o diálogo. A leitura é
/// única por ação e é encerrada ao abrir o registro (e retomada na volta), ao
/// sair da aba do mapa (ver `AppShell`) e no dispose.
///
/// Layout: o mapa ocupa a tela toda, atrás do topo e do CTA. `ocupado` diz ao
/// mapa quanto do topo (busca + chips, medido) e da base (CTA, medido) está
/// coberto, para o "centro" ser o centro da faixa visível. A atribuição do
/// provedor fica acima do CTA (AC-13).
///
/// Ficha (AC-14, AC-15, AC-7): com uma demanda selecionada (toque no pino ou
/// "Ver no mapa" do acompanhamento, ambos via `selectDemanda`) a página abre a
/// [DemandSheet] sobre um véu; o toque num cluster que no zoom máximo ainda se
/// sobrepõe abre a [DemandListSheet] com os membros. Fechar (botão, véu,
/// arrastar para baixo ou voltar do sistema) limpa a seleção. Com a ficha
/// aberta o CTA some (a ficha tem o seu) e o mapa reserva a base dela
/// (`ocupado`), então a câmera deixa o pino acima da ficha.
class MapPage extends ConsumerStatefulWidget {
  const MapPage({super.key, this.bottomInset = 0});

  /// Altura de elementos fixos na base a descontar da área útil, além do que o
  /// pai já retirou. Dentro do shell a bottom nav NÃO entra aqui: o `Scaffold`
  /// do shell já a remove do corpo (altura e `MediaQuery`), então o valor
  /// padrão é 0 e descontar de novo subtrairia a nav duas vezes. O mapa e o
  /// CTA terminam acima dela.
  final double bottomInset;

  /// Chave do CTA "Registrar problema".
  static const registerCtaKey = ValueKey('map-register-cta');

  /// Chave da ação "Registrar" do cartão de "nenhuma demanda por perto".
  static const emptyRegisterKey = ValueKey('empty-register-cta');

  /// Chave da ação do cartão de erro das demandas.
  static const retryKey = ValueKey('map-demands-retry');

  /// Chave da ação "Ver todas" do cartão de filtro sem resultado.
  static const verTodasKey = ValueKey('map-filter-clear');

  /// Chave do véu sobre o mapa com a ficha aberta.
  static const scrimKey = ValueKey('map-sheet-scrim');

  /// Texto do CTA.
  static const String ctaLabel = 'Registrar problema';

  /// Quanto tempo "Tentar de novo" mostra "Tentando…" se o estado do mapa não
  /// mudar (falhar de novo não muda o estado).
  static const Duration feedbackTentarDeNovo = Duration(seconds: 3);

  /// Quanto tempo "Centralizar" espera a leitura nova para levar a câmera até
  /// ela. Acima do prazo da leitura (20 s): depois disso a falha é silenciosa
  /// (o estado do mapa não muda) e a câmera não deve pular numa leitura
  /// tardia.
  static const Duration prazoCentralizar = Duration(seconds: 25);

  @override
  ConsumerState<MapPage> createState() => _MapPageState();
}

class _MapPageState extends ConsumerState<MapPage> {
  /// Folga entre o CTA e a base da área útil (design: 20).
  static const double _margemCta = ReparaSpacing.lg;

  /// Folga entre o CTA e a atribuição / os controles do mapa.
  static const double _folgaSobreCta = ReparaSpacing.xs;

  /// Largura reservada, à direita, à coluna de controles do mapa.
  static const double _reservaControles = ReparaMapView.reservaControles;

  /// Altura mínima útil da pilha de cartões; abaixo disso ela é omitida (as
  /// ações principais continuam no CTA e nos controles do mapa).
  static const double _cartoesAlturaMinima = ReparaSizes.minTouchTarget;

  final ReparaMapController _mapa = ReparaMapController();

  /// Topo (busca + chips) e CTA, medidos para dizer ao mapa quanto de cada borda
  /// está coberto.
  final GlobalKey _topoKey = GlobalKey();
  final GlobalKey _ctaKey = GlobalKey();

  /// Ficha ou lista de demandas aberta sobre o mapa, medida para o mapa saber
  /// quanto da base ela cobre.
  final GlobalKey _fichaKey = GlobalKey();

  /// Busca de endereço (T17): texto, foco e o campo medido (a base dele diz
  /// onde o cartão de resultados começa). O campo só existe com chave de busca
  /// (`GEOCODING_KEY` ou `MAP_TILE_KEY`); sem ela fica oculto.
  final TextEditingController _buscaTexto = TextEditingController();
  final FocusNode _buscaFoco = FocusNode();
  final GlobalKey _campoKey = GlobalKey();
  double? _campoBase;

  /// Notifier da origem, guardado no `initState` para o `dispose` poder parar a
  /// leitura sem usar `ref`.
  late final MapOriginController _origem;

  /// Alturas medidas do topo e do CTA; `null` até a primeira medição (então
  /// valem estimativas).
  double? _alturaTopo;
  double? _alturaCta;

  /// Altura da ficha aberta; `null` sem ficha ou antes da primeira medição.
  double? _alturaFicha;
  bool _medicaoAgendada = false;

  /// Ids dos membros do cluster aberto em modo lista (AC-7); `null` fora dele.
  List<String>? _listaIds;

  /// Filtro de categoria vigente quando [_listaIds] foi aberta. A lista fecha
  /// se o filtro muda ou se as demandas deixam de estar em `Success`.
  int? _listaFiltro;

  /// "Tentar de novo" em andamento (feedback local, ver
  /// [MapPage.feedbackTentarDeNovo]).
  bool _tentandoDeNovo = false;
  Timer? _timerTentando;

  /// "Centralizar" pedido e ainda sem a leitura nova: a câmera vai até ela.
  /// Termina com a leitura, com uma mudança de estado do mapa ou no prazo
  /// ([MapPage.prazoCentralizar]).
  bool _aguardandoCentralizar = false;
  Timer? _timerCentralizar;

  /// Último tamanho útil com a aba do mapa à vista (ver o `LayoutBuilder` do
  /// `build`).
  Size? _tamanhoVisivel;

  /// A flag "registro em andamento" mora no [MapOriginController]; aqui só se
  /// acompanha o caminho do router para ligá-la e desligá-la.
  GoRouter? _router;

  @override
  void initState() {
    super.initState();
    _origem = ref.read(mapOriginControllerProvider.notifier);
    _origem.leituraEncerrada.addListener(_encerrarCentralizar);
    _buscaFoco.addListener(_aoMudarFocoBusca);
    _agendarMedicao();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final estado = ref.read(mapOriginControllerProvider);
      // Quem disse "Agora não" não vê o cartão de permissão de novo ao reabrir
      // o mapa; o cartão da região continua oferecendo "Usar minha
      // localização".
      final recusou =
          estado is MapEmDemonstracao &&
          estado.motivo == MapMotivoDemonstracao.usuarioRecusou;
      if (_caminhoAtual().startsWith(_prefixoRegistro)) {
        // O mapa nasceu com o fluxo de registro já aberto (deep link ou cold
        // start em `/report/*`, ou o ramo do mapa construído só agora, por
        // baixo da captura): a captura assina a sua leitura (AC-12). A flag
        // ligada faz a saída do fluxo encerrar o registro e retomar.
        _origem.suspenderParaRegistro();
      } else if (!_origem.emRegistro && !recusou) {
        // Com o registro em andamento (flag ligada e a rota ainda não chegou
        // em `/report/*`) não lê: [_aoMudarRota] ou uma ação explícita do
        // usuário limpam a flag.
        _origem.iniciar();
      }
      _focarSelecionada(animado: false);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final router = GoRouter.maybeOf(context);
    if (router != _router) {
      _router?.routerDelegate.removeListener(_aoMudarRota);
      _router = router;
      router?.routerDelegate.addListener(_aoMudarRota);
    }
  }

  /// Prefixo das rotas do fluxo de registro.
  static const String _prefixoRegistro = '/report/';

  /// Caminho atual do router (vazio sem router).
  String _caminhoAtual() =>
      _router?.routerDelegate.currentConfiguration.uri.path ?? '';

  /// Ação explícita do usuário no mapa (tentar de novo, permitir, centralizar):
  /// o mapa está à vista, então um registro "em andamento" fora de `/report/*`
  /// é uma flag presa, e é limpa para a leitura não ficar sem saída.
  void _liberarRegistroPreso() {
    if (_origem.emRegistro && !_caminhoAtual().startsWith(_prefixoRegistro)) {
      _origem.encerrarRegistro();
    }
  }

  @override
  void dispose() {
    _router?.routerDelegate.removeListener(_aoMudarRota);
    _origem.leituraEncerrada.removeListener(_encerrarCentralizar);
    _timerTentando?.cancel();
    _timerCentralizar?.cancel();
    // AC-12: sem GPS com o mapa fechado. Só mexe na assinatura (sem `ref`).
    _origem.parar();
    _mapa.dispose();
    _buscaTexto.dispose();
    _buscaFoco
      ..removeListener(_aoMudarFocoBusca)
      ..dispose();
    super.dispose();
  }

  // --- Busca de endereço (T17) ---------------------------------------------

  /// Com o campo em foco (teclado aberto) o CTA e os chips saem do caminho:
  /// o corpo encolhe pelo teclado e, sem isso, o cartão de resultados não
  /// teria nem uma linha de 48 dp.
  void _aoMudarFocoBusca() {
    if (!mounted) return;
    setState(() {});
    _agendarMedicao();
  }

  void _aoMudarTextoBusca(String texto) {
    ref
        .read(mapSearchControllerProvider.notifier)
        .alterarTexto(texto, proximidade: () => _mapa.centroVisivel);
  }

  /// Tecla "buscar" do teclado: busca já (sem esperar o debounce) e baixa o
  /// teclado.
  void _enviarBusca() {
    ref.read(mapSearchControllerProvider.notifier).tentarDeNovo();
    _buscaFoco.unfocus();
  }

  void _limparBusca() {
    _buscaTexto.clear();
    ref.read(mapSearchControllerProvider.notifier).fechar();
  }

  /// Fecha a lista de resultados e baixa o teclado (o texto digitado fica).
  void _fecharBusca() {
    ref.read(mapSearchControllerProvider.notifier).fechar();
    _buscaFoco.unfocus();
  }

  void _escolherLugar(LugarEncontrado lugar) {
    ref.read(mapSearchControllerProvider.notifier).fechar();
    _buscaTexto.text = lugar.nome;
    _buscaFoco.unfocus();
    _mapa.mostrarLugar(lugar.coordenada, limites: lugar.limites);
  }

  /// Altura do topo antes da primeira medição: barra de status, campo de busca
  /// e uma fileira de chips.
  double _estimativaTopo(BuildContext context) =>
      MediaQuery.paddingOf(context).top +
      ReparaSpacing.sm +
      ReparaSizes.iconSm +
      ReparaSpacing.xs +
      ReparaSizes.minTouchTarget;

  /// Mede o topo e o CTA depois do layout. Chamado no início, a cada build da
  /// tela e quando o tamanho de um deles muda (texto maior, rótulo em duas
  /// linhas). Só reconstrói se uma altura mudou.
  void _agendarMedicao() {
    if (_medicaoAgendada) return;
    _medicaoAgendada = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _medicaoAgendada = false;
      if (!mounted) return;
      final topo = _topoKey.currentContext?.size?.height;
      final cta = _ctaKey.currentContext?.size?.height;
      final base = _baseDoCampo();
      // Sem ficha na tela a medição é nula (e a altura antiga é esquecida).
      final ficha = _fichaKey.currentContext?.size?.height;
      bool mudou(double? medido, double? atual) =>
          medido != null && (atual == null || (medido - atual).abs() >= 0.01);
      final fichaMudou = ficha == null
          ? _alturaFicha != null
          : mudou(ficha, _alturaFicha);
      if (!mudou(topo, _alturaTopo) &&
          !mudou(cta, _alturaCta) &&
          !fichaMudou &&
          !(base == null ? _campoBase != null : mudou(base, _campoBase))) {
        return;
      }
      setState(() {
        _campoBase = base;
        _alturaTopo = topo ?? _alturaTopo;
        _alturaCta = cta ?? _alturaCta;
        _alturaFicha = ficha;
      });
    });
  }

  /// Base do campo de busca em relação ao topo da página; `null` sem campo.
  double? _baseDoCampo() {
    final campo = _campoKey.currentContext?.findRenderObject();
    final pagina = context.findRenderObject();
    if (campo is! RenderBox ||
        pagina is! RenderBox ||
        !campo.attached ||
        !campo.hasSize) {
      return null;
    }
    return campo
        .localToGlobal(Offset(0, campo.size.height), ancestor: pagina)
        .dy;
  }

  /// Abre a captura de um NOVO registro: descarta antes qualquer rascunho e
  /// resultado de envio velhos, para nada de um fluxo anterior (foto, local,
  /// protocolo) vazar para este. Só os "Registrar" do mapa chegam aqui; voltar
  /// entre as etapas do registro não passa por este ponto (AC-15).
  ///
  /// Também suspende a leitura do mapa (AC-12): a captura assina a sua. Ao
  /// sair do fluxo ([_aoMudarRota]) a leitura é retomada, se o mapa estiver à
  /// vista e ainda não tiver a posição do usuário.
  void _iniciarRegistro() {
    _origem.suspenderParaRegistro();
    ref.read(reportDraftControllerProvider.notifier).descartar();
    ref.read(reportSubmissionControllerProvider.notifier).reiniciar();
    context.go(AppRoutes.reportCapture);
  }

  /// Acompanha a rota: depois de passar pelo fluxo de registro (aberto por este
  /// mapa ou pela aba "Meus protocolos"), a saída dele encerra o registro. A
  /// volta ao mapa (pop ou `go('/')`) retoma a leitura; em outra rota (ex.:
  /// `/protocolos`) quem retoma é a troca para a aba do mapa (`AppShell`).
  void _aoMudarRota() {
    if (!_origem.emRegistro) return;
    final caminho = _router?.routerDelegate.currentConfiguration.uri.path;
    if (caminho == null || caminho.startsWith(_prefixoRegistro)) return;
    // Saída do fluxo, ou rede de segurança: o registro foi suspenso mas a
    // navegação nunca chegou a `/report/*` (redirect, rota de erro, `go` para
    // o mesmo local). Nos dois casos a flag acaba aqui.
    _origem.encerrarRegistro();
    if (caminho == AppRoutes.map) _origem.retomar();
  }

  /// Seleciona a demanda [id] (toque no pino ou item do modo lista). A câmera
  /// vai até o pino pelo `ref.listen` do `build` (vale também para "Ver no
  /// mapa") e a ficha abre porque a seleção existe (AC-14).
  void _selectDemand(String id) {
    ref.read(nearbyDemandsControllerProvider.notifier).selectDemanda(id);
  }

  /// Toque num cluster (ver `ClusterTapCallback`).
  ///
  /// Com `zoomMaximo == true` os membros ainda se sobrepõem na aproximação
  /// máxima e a página abre o modo lista com [ids] (AC-7). Com `false` a view
  /// já leva a câmera e a página não faz nada.
  void _aoTocarCluster(List<String> ids, {required bool zoomMaximo}) {
    if (!zoomMaximo) return;
    _fecharBusca();
    final atual = ref.read(nearbyDemandsControllerProvider).value;
    ref.read(nearbyDemandsControllerProvider.notifier).limparSelecao();
    setState(() {
      _listaIds = ids;
      _listaFiltro = atual is NearbyDemandsSuccess
          ? atual.categoriaFiltroId
          : null;
    });
  }

  /// Item do modo lista: troca a lista pela ficha da demanda [id].
  void _abrirDaLista(String id) {
    setState(() {
      _listaIds = null;
      _listaFiltro = null;
    });
    _selectDemand(id);
  }

  /// Fecha a ficha ou a lista, de qualquer um dos 4 jeitos (botão, véu,
  /// arrastar, voltar do sistema), e limpa a seleção (AC-15).
  void _fecharFicha() {
    if (_listaIds != null) {
      setState(() {
        _listaIds = null;
        _listaFiltro = null;
      });
    }
    ref.read(nearbyDemandsControllerProvider.notifier).limparSelecao();
  }

  /// "Também vi este problema": fecha a ficha e abre a captura como o CTA
  /// (mesmo descarte de rascunho e suspensão da leitura de GPS).
  void _tambemVi() {
    _fecharFicha();
    _iniciarRegistro();
  }

  /// Leva a câmera até a demanda já selecionada, se houver (mapa aberto com
  /// uma seleção vinda de fora, como o "Ver no mapa", ou mapa que passou a
  /// existir depois da leitura).
  void _focarSelecionada({required bool animado}) {
    final dados = ref.read(nearbyDemandsControllerProvider).value;
    if (dados is! NearbyDemandsSuccess) return;
    final id = dados.selectedId;
    if (id == null) return;
    for (final d in dados.visiveis) {
      if (d.id == id) {
        _mapa.mostrarPino(d.posicaoMapa, animado: animado);
        return;
      }
    }
  }

  /// Ação principal do estado de demonstração [motivo] (cartão e "Centralizar"
  /// sem posição do usuário). Só `permitir` abre o diálogo do SO, e só por um
  /// toque do usuário.
  VoidCallback _acaoPrincipal(MapMotivoDemonstracao motivo) {
    return switch (motivo) {
      MapMotivoDemonstracao.permissaoNegada ||
      MapMotivoDemonstracao.usuarioRecusou => () {
        _liberarRegistroPreso();
        _origem.permitir();
      },
      MapMotivoDemonstracao.permissaoNegadaPermanente ||
      MapMotivoDemonstracao.servicoDesligado => () {
        unawaited(_origem.abrirConfiguracoes());
      },
      MapMotivoDemonstracao.indisponivel => _tentarDeNovo,
    };
  }

  void _tentarDeNovo() {
    _liberarRegistroPreso();
    _origem.tentarDeNovo();
    // O estado não muda em `LocationAdquirindo`: o "carregando" é local e
    // termina quando o estado muda ou após [MapPage.feedbackTentarDeNovo].
    setState(() => _tentandoDeNovo = true);
    _timerTentando?.cancel();
    _timerTentando = Timer(MapPage.feedbackTentarDeNovo, () {
      if (mounted) setState(() => _tentandoDeNovo = false);
    });
  }

  void _agoraNao() => _origem.recusar();

  /// "Centralizar no meu local" (AC-3). Com a posição do usuário: nova leitura
  /// e a câmera vai até a última posição conhecida e depois até a nova. Sem
  /// posição (demonstração): é a ação principal do estado, inclusive com a
  /// permissão negada (toque explícito; desvio registrado em A-5 da spec).
  void _centralizar() {
    final estado = ref.read(mapOriginControllerProvider);
    switch (estado) {
      case MapNoUsuario(:final ultimaLeitura):
        _liberarRegistroPreso();
        _aguardandoCentralizar = true;
        _timerCentralizar?.cancel();
        _timerCentralizar = Timer(MapPage.prazoCentralizar, () {
          _aguardandoCentralizar = false;
        });
        _mapa.centralizarEm(ultimaLeitura);
        _origem.centralizar();
      case MapEmDemonstracao(:final motivo):
        _acaoPrincipal(motivo)();
      case MapAguardandoLocalizacao():
        break;
    }
  }

  void _encerrarCentralizar() {
    _aguardandoCentralizar = false;
    _timerCentralizar?.cancel();
    _timerCentralizar = null;
  }

  void _aoMudarOrigem(MapOriginState? anterior, MapOriginState atual) {
    if (_tentandoDeNovo) {
      _timerTentando?.cancel();
      setState(() => _tentandoDeNovo = false);
    }
    if (!_aguardandoCentralizar) return;
    if (atual is MapNoUsuario && anterior is MapNoUsuario) {
      if (anterior.ultimaLeitura == atual.ultimaLeitura) return;
      // Chegou a leitura nova. A até 1000 m da origem, a origem (e as
      // demandas) ficam e a câmera vai até o usuário; acima disso a origem
      // muda e o mapa salta sozinho para ela.
      _encerrarCentralizar();
      if (anterior.origem == atual.origem) {
        _mapa.centralizarEm(atual.ultimaLeitura);
      }
    } else if (atual is! MapNoUsuario) {
      // O mapa saiu da posição do usuário: não há mais o que esperar.
      _encerrarCentralizar();
    }
  }

  void _recarregarDemandas() {
    unawaited(ref.read(nearbyDemandsControllerProvider.notifier).reload());
  }

  void _selecionarCategoria(int? categoriaId) {
    ref
        .read(nearbyDemandsControllerProvider.notifier)
        .selecionarCategoria(categoriaId);
  }

  @override
  Widget build(BuildContext context) {
    final origem = ref.watch(mapOriginControllerProvider);
    // `ref.watch` só vale no `build` (não dentro de `LayoutBuilder`).
    final tileSource = ref.watch(mapTileSourceProvider);
    // Sem as categorias (carregando ou falha) os chips mostram só "Todas".
    final categorias =
        ref.watch(categoriasProvider).value ?? const <Categoria>[];

    ref.listen(mapOriginControllerProvider, _aoMudarOrigem);

    // Seleção (pino ou "Ver no mapa"): a câmera vai até o pino (AC-18). Um
    // `Success` com `selectedId` só nasce de `selectDemanda`.
    ref.listen(nearbyDemandsControllerProvider, (previous, next) {
      final estado = next.isLoading ? null : next.value;
      // A lista de um cluster não sobrevive a um recarregamento, a um erro nem
      // a uma troca de filtro: os ids seriam de outro conjunto de pinos. Ouvir
      // a transição (e não olhar no `build`) pega também o carregamento que
      // dura menos que um quadro.
      if (_listaIds != null &&
          !(estado is NearbyDemandsSuccess &&
              estado.categoriaFiltroId == _listaFiltro)) {
        setState(() {
          _listaIds = null;
          _listaFiltro = null;
        });
      }
      if (estado is NearbyDemandsSuccess && estado.selectedId != null) {
        // Abrir a ficha fecha a busca (lista e teclado).
        _fecharBusca();
        _focarSelecionada(animado: true);
      }
    });

    // Durante o carregamento não há pinos: as demandas antigas seriam
    // desenhadas ao redor da origem nova.
    final asyncState = ref.watch(nearbyDemandsControllerProvider);
    final dados = asyncState.isLoading ? null : asyncState.value;
    final ficha = _conteudoDaFicha(dados);
    // Sem chave de busca o campo não existe.
    final temBusca = ref.watch(geocodingSourceProvider) != null;
    final busca = ref.watch(mapSearchControllerProvider);

    return PopScope(
      // Voltar do sistema fecha a ficha antes de sair da tela (AC-15).
      canPop: ficha == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && ficha != null) _fecharFicha();
      },
      child: _buildScaffold(
        context,
        origem: origem,
        tileSource: tileSource,
        dados: dados,
        categorias: categorias,
        ficha: ficha,
        temBusca: temBusca,
        busca: busca,
      ),
    );
  }

  /// O que a ficha mostra agora: a demanda selecionada ou, no modo lista, os
  /// membros do cluster; `null` com a ficha fechada.
  _ConteudoDaFicha? _conteudoDaFicha(NearbyDemandsState? dados) {
    if (dados is! NearbyDemandsSuccess) return null;
    final id = dados.selectedId;
    if (id != null) {
      for (final d in dados.demands) {
        if (d.id == id) return _ConteudoDaFicha.demanda(d);
      }
      return null;
    }
    final ids = _listaIds;
    if (ids == null) return null;
    final porId = {for (final d in dados.visiveis) d.id: d};
    final membros = [
      for (final i in ids)
        if (porId[i] != null) porId[i]!,
    ];
    return membros.isEmpty ? null : _ConteudoDaFicha.lista(membros);
  }

  Widget _buildScaffold(
    BuildContext context, {
    required MapOriginState origem,
    required MapTileSource tileSource,
    required NearbyDemandsState? dados,
    required List<Categoria> categorias,
    required _ConteudoDaFicha? ficha,
    required bool temBusca,
    required MapSearchState busca,
  }) {
    return Scaffold(
      // O topo não entra no SafeArea: o mapa vai até a borda de cima e a área
      // do topo já respeita a barra de status.
      body: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(bottom: widget.bottomInset),
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Aba oculta (`indexedStack` desativa os tickers do ramo): o
              // mapa fica no último tamanho visível. Girar a tela ou mudar a
              // janela não o redimensiona nem pede tiles que ninguém vê.
              final ultimo = _tamanhoVisivel;
              final congelar =
                  !TickerMode.valuesOf(context).enabled && ultimo != null;
              if (!congelar) {
                _tamanhoVisivel = Size(
                  constraints.maxWidth,
                  constraints.maxHeight,
                );
              }
              final tamanho = _tamanhoVisivel ?? constraints.biggest;
              final tela = _buildTela(
                context,
                altura: tamanho.height,
                largura: tamanho.width,
                origem: origem,
                tileSource: tileSource,
                dados: dados,
                categorias: categorias,
                ficha: ficha,
                temBusca: temBusca,
                busca: busca,
              );
              if (!congelar) return tela;
              return OverflowBox(
                alignment: Alignment.topLeft,
                minWidth: tamanho.width,
                maxWidth: tamanho.width,
                minHeight: tamanho.height,
                maxHeight: tamanho.height,
                child: tela,
              );
            },
          ),
        ),
      ),
    );
  }

  /// Busca e chips de filtro, no topo, sobre o mapa. Só os
  /// próprios widgets recebem toque: o resto do topo deixa passar o gesto ao
  /// mapa.
  Widget _buildTopo(
    BuildContext context, {
    required NearbyDemandsState? dados,
    required List<Categoria> categorias,
    required bool temBusca,
    required bool esconderChips,
  }) {
    final filtro = switch (dados) {
      NearbyDemandsSuccess(:final categoriaFiltroId) => categoriaFiltroId,
      _ => null,
    };
    return NotificationListener<SizeChangedLayoutNotification>(
      onNotification: (_) {
        _agendarMedicao();
        return false;
      },
      child: SizeChangedLayoutNotifier(
        child: Padding(
          key: _topoKey,
          padding: EdgeInsets.only(
            top: MediaQuery.paddingOf(context).top + ReparaSpacing.sm,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Busca de endereço (T17), acima dos chips. Sem chave de busca o
              // campo é omitido (não há campo falso).
              if (temBusca) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: ReparaSpacing.md,
                  ),
                  child: KeyedSubtree(
                    key: _campoKey,
                    child: MapSearchField(
                      controller: _buscaTexto,
                      focusNode: _buscaFoco,
                      onChanged: _aoMudarTextoBusca,
                      onSubmitted: _enviarBusca,
                      onLimpar: _limparBusca,
                    ),
                  ),
                ),
              ],
              if (!esconderChips) ...[
                const SizedBox(height: ReparaSpacing.xs),
                CategoryFilterChips(
                  categorias: categorias,
                  selecionadaId: filtro,
                  onSelecionada: _selecionarCategoria,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Cartão das demandas (carregando, vazio, erro, filtro sem resultado);
  /// `null` com demandas visíveis.
  Widget? _cartaoDeDemandas(
    NearbyDemandsState? dados,
    List<Categoria> categorias,
  ) {
    switch (dados) {
      case null || NearbyDemandsLoading():
        return const MapMessageCard(
          mensagem: MapLocationTexts.carregandoDemandas,
        );
      case NearbyDemandsEmpty():
        return MapMessageCard(
          titulo: MapLocationTexts.vazioTitulo,
          mensagem: MapLocationTexts.vazioMensagem,
          rotuloAcao: MapLocationTexts.vazioAcao,
          onAcao: _iniciarRegistro,
          acaoKey: MapPage.emptyRegisterKey,
        );
      case NearbyDemandsError(:final failure):
        return MapMessageCard(
          titulo: MapLocationTexts.erroTitulo,
          mensagem: failure.message,
          rotuloAcao: MapLocationTexts.erroAcao,
          onAcao: _recarregarDemandas,
          acaoKey: MapPage.retryKey,
        );
      case NearbyDemandsSuccess(
        :final semDemandaNaCategoria,
        :final categoriaFiltroId,
      ):
        if (!semDemandaNaCategoria) return null;
        String? nome;
        for (final c in categorias) {
          if (c.id == categoriaFiltroId) nome = c.nome;
        }
        return MapMessageCard(
          mensagem: MapLocationTexts.semDemandaNaCategoria(nome),
          rotuloAcao: MapLocationTexts.verTodas,
          onAcao: () => _selecionarCategoria(null),
          acaoKey: MapPage.verTodasKey,
        );
    }
  }

  /// Cartões do estado atual, de cima para baixo: o da localização (ou o
  /// aguardo da primeira leitura) e o das demandas.
  List<Widget> _cartoes(
    MapOriginState origem,
    NearbyDemandsState? dados,
    List<Categoria> categorias,
  ) {
    if (origem is MapAguardandoLocalizacao) {
      return const [MapAwaitingCard()];
    }
    final demandas = _cartaoDeDemandas(dados, categorias);
    return [
      if (origem is MapEmDemonstracao)
        MapLocationCard(
          motivo: origem.motivo,
          tentando: _tentandoDeNovo,
          onAcaoPrincipal: _acaoPrincipal(origem.motivo),
          onAgoraNao: _agoraNao,
        ),
      ?demandas,
    ];
  }

  /// Centro do mapa e dados do ponto do usuário para [origem]; `null` enquanto
  /// a primeira leitura não chega.
  ({Coordenada centro, Coordenada? leitura, double? precisao})? _alvoDoMapa(
    MapOriginState origem,
  ) => switch (origem) {
    MapAguardandoLocalizacao() => null,
    MapNoUsuario(origem: final centro, :final ultimaLeitura, :final precisao) =>
      (centro: centro, leitura: ultimaLeitura, precisao: precisao),
    MapEmDemonstracao() => (
      centro: regiaoDemonstracao.centro,
      leitura: null,
      precisao: null,
    ),
  };

  /// Cartão dos resultados da busca; `null` enquanto o campo não foi medido ou
  /// se não cabe nem um item acima da atribuição e do CTA.
  Widget? _buildResultadosDaBusca(
    MapSearchState busca, {
    required double altura,
    required double limiteInferior,
  }) {
    final base = _campoBase;
    if (base == null) return null;
    final topo = base + ReparaSpacing.xs;
    final alturaMaxima = altura - topo - limiteInferior - ReparaSpacing.sm;
    if (alturaMaxima < ReparaSizes.minTouchTarget) return null;
    return Positioned(
      top: topo,
      left: ReparaSpacing.md,
      right: ReparaSpacing.md,
      child: MapSearchResults(
        estado: busca,
        alturaMaxima: alturaMaxima,
        onEscolher: _escolherLugar,
        onTentarDeNovo: () =>
            ref.read(mapSearchControllerProvider.notifier).tentarDeNovo(),
      ),
    );
  }

  Widget _buildFicha(_ConteudoDaFicha ficha, double alturaMaxima) {
    final demanda = ficha.demanda;
    if (demanda != null) {
      return DemandSheet(
        key: ValueKey('ficha-${demanda.id}'),
        demanda: demanda,
        agora: ref.read(mapClockProvider)(),
        maxHeight: alturaMaxima,
        onFechar: _fecharFicha,
        onTambemVi: _tambemVi,
      );
    }
    return DemandListSheet(
      membros: ficha.membros,
      maxHeight: alturaMaxima,
      onAbrir: _abrirDaLista,
      onFechar: _fecharFicha,
    );
  }

  /// Tela inteira: mapa ao fundo, topo, cartões e CTA flutuantes. [altura] é a
  /// altura da área útil inteira.
  Widget _buildTela(
    BuildContext context, {
    required double altura,
    required double largura,
    required MapOriginState origem,
    required MapTileSource tileSource,
    required NearbyDemandsState? dados,
    required List<Categoria> categorias,
    required _ConteudoDaFicha? ficha,
    required bool temBusca,
    required MapSearchState busca,
  }) {
    final topo =
        _alturaTopo ??
        _estimativaTopo(context) +
            (temBusca ? ReparaSizes.floatingControlSize + ReparaSpacing.xs : 0);
    final ctaAltura = _alturaCta ?? ReparaSizes.mapCtaHeight;
    final fichaAberta = ficha != null;
    // Busca em foco (teclado aberto): sem CTA nem chips, para os resultados
    // terem espaço.
    final buscando = temBusca && _buscaFoco.hasFocus && !fichaAberta;
    // Faixa da base coberta pelo CTA (com a folga sob ele).
    final ctaBanda = buscando ? _margemCta : _margemCta + ctaAltura;
    // Faixa da base coberta agora: a ficha medida (que esconde o CTA) ou o CTA.
    final baseOcupada = fichaAberta ? (_alturaFicha ?? ctaBanda) : ctaBanda;
    // A ficha deixa pelo menos esta faixa do mapa visível, abaixo do topo.
    final alturaMaximaFicha = math.max(
      ReparaSizes.minTouchTarget * 4,
      math.min(altura * 0.65, altura - topo - 2.5 * ReparaSizes.minTouchTarget),
    );
    // Espaço da atribuição do mapa (AC-13), reservado acima do CTA.
    final atribuicao = ReparaMapView.alturaDaAtribuicao(
      context,
      texto: tileSource.attribution,
      largura: largura,
    );
    final alvo = _alvoDoMapa(origem);
    final visiveis = switch (dados) {
      NearbyDemandsSuccess(:final visiveis) => visiveis,
      _ => const <DemandaProxima>[],
    };
    final selectedId = switch (dados) {
      NearbyDemandsSuccess(:final selectedId) => selectedId,
      _ => null,
    };
    _agendarMedicao();

    // Faixa livre entre o topo e a atribuição/CTA: onde os cartões cabem.
    final faixaLivre =
        altura -
        topo -
        ctaBanda -
        _folgaSobreCta -
        atribuicao -
        2 * ReparaSpacing.sm;
    final cartoes = _cartoes(origem, dados, categorias);

    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Mapa (ou o fundo do aguardo da primeira leitura, sem pedir tiles).
        //
        // Com a ficha aberta tudo o que está sob ela (mapa, busca, chips,
        // controles e cartões) sai da árvore de semântica: um leitor de tela
        // não pode ativar pinos, chips ou zoom por baixo da ficha.
        Positioned.fill(
          child: ExcludeSemantics(
            excluding: fichaAberta,
            child: alvo == null
                ? const MapAwaitingLocation()
                : ReparaMapView(
                    tileSource: tileSource,
                    origem: alvo.centro,
                    demandas: visiveis,
                    selectedId: selectedId,
                    ultimaLeitura: alvo.leitura,
                    precisaoMetros: alvo.precisao,
                    ocupado: EdgeInsets.only(top: topo, bottom: baseOcupada),
                    // A atribuição fica logo acima do CTA ou da ficha (AC-13).
                    baseCoberta: baseOcupada + _folgaSobreCta,
                    controller: _mapa,
                    onPronto: () => _focarSelecionada(animado: false),
                    onDemandTap: _selectDemand,
                    onClusterTap: _aoTocarCluster,
                    onCentralizar: _centralizar,
                  ),
          ),
        ),

        // Busca e chips, sobre o mapa.
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: ExcludeSemantics(
            excluding: fichaAberta,
            child: _buildTopo(
              context,
              dados: dados,
              categorias: categorias,
              temBusca: temBusca,
              esconderChips: buscando,
            ),
          ),
        ),

        // Resultados da busca (T17): cartão logo abaixo do campo, sobre os
        // chips e o mapa. Termina acima da atribuição e do CTA (AC-13).
        if (temBusca && !fichaAberta && busca is! BuscaInativa)
          ?_buildResultadosDaBusca(
            busca,
            altura: altura,
            limiteInferior: ctaBanda + _folgaSobreCta + atribuicao,
          ),

        // Cartões flutuantes dos estados, abaixo do topo e longe da coluna de
        // controles do mapa.
        if (cartoes.isNotEmpty && faixaLivre >= _cartoesAlturaMinima)
          Positioned(
            top: topo + ReparaSpacing.sm,
            left: ReparaSpacing.md,
            right: _reservaControles,
            child: ExcludeSemantics(
              excluding: fichaAberta,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: faixaLivre),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < cartoes.length; i++) ...[
                        if (i > 0) const SizedBox(height: ReparaSpacing.xs),
                        cartoes[i],
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),

        // CTA "Registrar problema", centralizado na base (a ficha tem o seu).
        if (!fichaAberta && !buscando)
          Positioned(
            left: ReparaSpacing.md,
            right: ReparaSpacing.md,
            bottom: _margemCta,
            child: Center(
              child: _RegistrarCta(key: _ctaKey, onPressed: _iniciarRegistro),
            ),
          ),

        // Véu sobre o mapa: tocar nele fecha a ficha (AC-15). Fora da árvore de
        // semântica: "Fechar" e o voltar do sistema já cobrem a ação.
        if (fichaAberta)
          Positioned.fill(
            child: ExcludeSemantics(
              child: GestureDetector(
                key: MapPage.scrimKey,
                behavior: HitTestBehavior.opaque,
                onTap: _fecharFicha,
                child: ColoredBox(
                  color: ReparaColors.ink.withValues(alpha: 0.12),
                ),
              ),
            ),
          ),

        // Ficha da demanda ou modo lista do cluster, na base.
        if (ficha != null)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: NotificationListener<SizeChangedLayoutNotification>(
              onNotification: (_) {
                _agendarMedicao();
                return false;
              },
              child: SizeChangedLayoutNotifier(
                child: KeyedSubtree(
                  key: _fichaKey,
                  child: _buildFicha(ficha, alturaMaximaFicha),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// O que a ficha mostra: uma demanda ou os membros de um cluster (modo lista).
class _ConteudoDaFicha {
  const _ConteudoDaFicha.demanda(DemandaProxima this.demanda)
    : membros = const [];
  const _ConteudoDaFicha.lista(this.membros) : demanda = null;

  final DemandaProxima? demanda;
  final List<DemandaProxima> membros;
}

/// CTA "Registrar problema": pill verde com ícone de câmera e a sombra da
/// marca (design m02). Tem 58 dp no mínimo; com texto grande o rótulo quebra
/// em duas linhas e o pill cresce, sem estourar a largura.
class _RegistrarCta extends StatelessWidget {
  const _RegistrarCta({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    const forma = StadiumBorder();
    return Semantics(
      button: true,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          borderRadius: BorderRadius.all(Radius.circular(ReparaRadii.pill)),
          boxShadow: ReparaShadows.brandCta,
        ),
        child: Material(
          key: MapPage.registerCtaKey,
          color: ReparaColors.brandPrimary,
          shape: forma,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: ReparaSizes.mapCtaHeight,
              ),
              child: Padding(
                padding: const EdgeInsets.only(
                  left: ReparaSpacing.xl - 2,
                  right: ReparaSpacing.xl + 2,
                  top: ReparaSpacing.xxs,
                  bottom: ReparaSpacing.xxs,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const ExcludeSemantics(
                      child: Icon(
                        Icons.photo_camera_outlined,
                        size: ReparaSizes.iconSm + 4,
                        color: ReparaColors.onBrand,
                      ),
                    ),
                    const SizedBox(width: ReparaSpacing.xs + 2),
                    Flexible(
                      child: Text(
                        MapPage.ctaLabel,
                        textAlign: TextAlign.center,
                        style: ReparaTypography.title.copyWith(
                          color: ReparaColors.onBrand,
                          fontWeight: FontWeight.w700,
                          fontVariations: const [FontVariation('wght', 700)],
                        ),
                      ),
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
