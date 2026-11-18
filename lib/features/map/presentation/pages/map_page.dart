import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:repara/app/router/app_routes.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/core/widgets/demo_badge.dart';
import 'package:repara/core/widgets/location_pill.dart';
import 'package:repara/core/widgets/primary_button.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/application/nearby_demands_state.dart';
import 'package:repara/features/demands/data/mock/demo_layout.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/map/application/map_origin_controller.dart';
import 'package:repara/features/map/application/map_origin_state.dart';
import 'package:repara/features/map/data/map_tile_source.dart';
import 'package:repara/features/map/presentation/widgets/map_header.dart';
import 'package:repara/features/map/presentation/widgets/map_location_states.dart';
import 'package:repara/features/map/presentation/widgets/nearby_demands_sheet.dart';
import 'package:repara/features/map/presentation/widgets/repara_map_view.dart';
import 'package:repara/features/report/application/report_providers.dart';

/// Tela 01 — Mapa (spec §8.1 e spec do mapa real navegável).
///
/// Mapa de tiles reais ([ReparaMapView]) centrado na posição do usuário, pinos
/// de demanda, cabeçalho com a marca, pill de localização, CTA "Registrar" e
/// bottom sheet com a lista de demandas próximas. Consome
/// `mapOriginControllerProvider` (origem e leitura da localização) e
/// `nearbyDemandsControllerProvider` (demandas ao redor da origem); não faz
/// chamadas de repositório nem de GPS diretamente.
///
/// Localização (AC-7 a AC-12): ao abrir, a leitura começa sem abrir o diálogo
/// do SO. Sem permissão, o mapa mostra a região de demonstração com um cartão
/// ([MapLocationCard]); só "Permitir localização" abre o diálogo. A leitura é
/// única por ação e é encerrada ao abrir o registro (e retomada na volta), ao
/// sair da aba do mapa (ver `AppShell`) e no dispose.
///
/// Layout: o mapa ocupa a tela toda, atrás do cabeçalho e do pill (no topo) e
/// do CTA e do sheet (na base), como nos apps de mapa. `ocupado` diz ao mapa
/// quanto do topo (cabeçalho + pill, medido) e da base (sheet colapsado + CTA)
/// está coberto, para o "centro" ser o centro da faixa visível.
class MapPage extends ConsumerStatefulWidget {
  const MapPage({super.key, this.bottomInset = 0});

  /// Altura de elementos fixos na base a descontar da área útil, além do que o
  /// pai já retirou. Dentro do shell a bottom nav NÃO entra aqui: o `Scaffold`
  /// do shell já a remove do corpo (altura e `MediaQuery`), então o valor
  /// padrão é 0 e descontar de novo subtrairia a nav duas vezes. O mapa e o
  /// sheet terminam acima dela.
  final double bottomInset;

  /// Chave do CTA flutuante "Registrar".
  static const registerCtaKey = ValueKey('map-register-cta');

  /// Texto do pill sem leitura de localização ainda.
  static const String pillAguardando = 'Localizando você…';

  /// Texto do pill com a posição do usuário.
  static const String pillUsuario = 'Perto de você';

  /// Texto do pill na região de demonstração.
  static const String pillDemonstracao =
      'Região de demonstração · Porto Alegre';

  /// Ação do pill na região de demonstração.
  static const String pillAcao = 'Usar minha localização';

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
  /// Fração da área útil ocupada pelo sheet colapsado (piso em
  /// [ReparaSizes.sheetCollapsedMinHeight]).
  static const double _collapsedFraction = 0.30;

  /// Fração máxima da área útil ocupada pelo sheet expandido.
  static const double _expandedFraction = 0.85;

  /// Folga entre o CTA e o sheet / o pill.
  static const double _ctaGap = ReparaSpacing.md;

  /// Largura reservada, à direita, à coluna de controles do mapa.
  static const double _reservaControles = ReparaMapView.reservaControles;

  /// Altura mínima útil do cartão de localização; abaixo disso ele é omitido
  /// (a ação principal continua no pill).
  static const double _cartaoAlturaMinima = ReparaSizes.minTouchTarget;

  final ReparaMapController _mapa = ReparaMapController();

  /// Cabeçalho + pill, medidos para dizer ao mapa quanto do topo está coberto.
  final GlobalKey _topoKey = GlobalKey();

  /// Notifier da origem, guardado no `initState` para o `dispose` poder parar a
  /// leitura sem usar `ref`.
  late final MapOriginController _origem;

  /// Altura medida de cabeçalho + pill; `null` até a primeira medição (então
  /// vale uma estimativa, [_estimativaTopo]).
  double? _alturaTopo;
  bool _medicaoAgendada = false;

  /// Se o sheet está expandido ou colapsado.
  bool _sheetExpanded = false;

  /// Se o sheet foi expandido automaticamente (erro/vazio) e deve recolher
  /// quando os dados voltarem.
  bool _autoExpanded = false;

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
    _agendarMedicao();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final estado = ref.read(mapOriginControllerProvider);
      // Quem disse "Agora não" não vê o cartão de novo ao reabrir o mapa; o
      // pill continua oferecendo "Usar minha localização".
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
    super.dispose();
  }

  /// Altura útil mínima do sheet expandido em erro/vazio: handle, "Ver menos",
  /// uma parte da mensagem e o botão de ação.
  static const double _roomyMinHeight = 320;

  /// Espaço que o CTA ocupa entre o pill e o sheet.
  static const double _ctaRoom = ReparaSizes.primaryButtonHeight + 2 * _ctaGap;

  /// Quanto o sheet expandido cresce, no mínimo, sobre o colapsado.
  static const double _crescimentoMinimo = ReparaSpacing.md;

  /// Altura do cabeçalho + pill antes da primeira medição (cabeçalho de uma
  /// linha, pill de uma linha).
  double _estimativaTopo(BuildContext context) =>
      MediaQuery.paddingOf(context).top +
      ReparaSpacing.xs +
      ReparaSizes.iconTile +
      ReparaSpacing.xs +
      ReparaSpacing.sm +
      ReparaSizes.locationPillHeight;

  /// Mede cabeçalho + pill depois do layout. Chamado no início, a cada build da
  /// tela e quando o tamanho do topo muda (selo da demonstração, texto maior).
  /// Só reconstrói se a altura mudou.
  void _agendarMedicao() {
    if (_medicaoAgendada) return;
    _medicaoAgendada = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _medicaoAgendada = false;
      if (!mounted) return;
      final altura = _topoKey.currentContext?.size?.height;
      final atual = _alturaTopo;
      if (altura == null || (atual != null && (altura - atual).abs() < 0.01)) {
        return;
      }
      setState(() => _alturaTopo = altura);
    });
  }

  /// Altura do sheet colapsado e expandido, em função da área útil [area], da
  /// faixa [available] abaixo do pill e da altura de conteúdo [contentMin]
  /// (handle, cabeçalho e primeiro card, ver
  /// `NearbyDemandsSheet.collapsedMinHeight`).
  ///
  /// Política de altura:
  /// - colapsado = o maior entre 30% da área útil e [contentMin], para mostrar
  ///   cabeçalho e o primeiro card inteiro;
  /// - o sheet nunca passa de `available` menos o espaço do CTA, que fica
  ///   sempre entre o pill e o sheet, sem sobreposição;
  /// - quando o espaço é curto (celular pequeno, texto muito grande) o
  ///   colapsado vira um "peek": recua para deixar ao menos um alvo de toque
  ///   de crescimento, de modo que "Ver lista" sempre tenha efeito. O primeiro
  ///   card pode então ficar parcial até expandir;
  /// - expandido = até 85% da área útil, no máximo o teto acima menos
  ///   [atribuicao] (a altura da atribuição do mapa, AC-5: com o sheet
  ///   expandido ela precisa de lugar acima do CTA). Nunca menos que o
  ///   colapsado mais [_crescimentoMinimo]; nas telas apertadas o CTA então
  ///   cede o lugar à atribuição enquanto o sheet está expandido (ver
  ///   [_ctaCabe]);
  /// - erro/vazio com a faixa curta: o teto sobe até [_roomyMinHeight] (ou a
  ///   faixa toda, menos a atribuição), sobrepondo o espaço do CTA, que fica
  ///   oculto enquanto não couber acima do sheet. "Ver menos" devolve o mapa e
  ///   o CTA.
  ({double collapsed, double expanded}) _sheetHeights({
    required double area,
    required double available,
    required double contentMin,
    required bool needsRoom,
    required double atribuicao,
  }) {
    final maxHeight = math.max(0.0, available - _ctaRoom);
    final peekCap = math.max(0.0, maxHeight - ReparaSizes.minTouchTarget);
    final collapsed = math.min(
      math.max(area * _collapsedFraction, contentMin),
      peekCap,
    );
    // Erro e vazio: se a faixa é curta demais para a mensagem e o botão, o
    // sheet ganha o espaço do CTA (até uma altura útil mínima), e o CTA some
    // enquanto não couber (ver [_ctaFits]).
    final expandedCap = needsRoom
        ? math.max(
            maxHeight - atribuicao,
            math.min(math.max(0.0, available - atribuicao), _roomyMinHeight),
          )
        : maxHeight - atribuicao;
    // Sempre um pouco maior que o colapsado, para "Ver lista" ter efeito, mesmo
    // quando a atribuição não deixa mais espaço (telas apertadas).
    final expanded = math.min(
      available,
      math.max(
        collapsed + _crescimentoMinimo,
        math.min(area * _expandedFraction, expandedCap),
      ),
    );
    return (collapsed: collapsed, expanded: math.max(collapsed, expanded));
  }

  /// Se o CTA cabe acima do sheet de altura [sheetHeight] numa faixa [faixa],
  /// ainda deixando [atribuicao] acima dele. Tolerância de meio ponto para o
  /// arredondamento de ponto flutuante nas contas de altura.
  bool _ctaCabe({
    required double sheetHeight,
    required double faixa,
    required double atribuicao,
  }) => sheetHeight + _ctaRoom + atribuicao <= faixa + 0.5;

  /// Alterna o sheet por ação manual do usuário (handle ou "Ver lista").
  void _toggleSheet() {
    setState(() {
      _sheetExpanded = !_sheetExpanded;
      _autoExpanded = false;
    });
  }

  /// Abre a captura de um NOVO registro: descarta antes qualquer rascunho e
  /// resultado de envio velhos, para nada de um fluxo anterior (foto, local,
  /// protocolo) vazar para este. Só os dois "Registrar" do mapa chegam aqui;
  /// voltar entre as etapas do registro não passa por este ponto (AC-15).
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

  /// Seleciona [demand] (pino ou card) e recolhe o sheet para o mapa ficar à
  /// vista. Ação manual: a expansão automática deixa de valer. A câmera vai até
  /// o pino pelo `ref.listen` do `build` (vale também para "Ver no mapa").
  void _selectDemand(DemandaProxima demand) {
    ref.read(nearbyDemandsControllerProvider.notifier).selectDemanda(demand.id);
    setState(() {
      _sheetExpanded = false;
      _autoExpanded = false;
    });
  }

  /// Leva a câmera até a demanda já selecionada, se houver (mapa aberto com
  /// uma seleção vinda de fora, como o "Ver no mapa", ou mapa que passou a
  /// existir depois da leitura).
  void _focarSelecionada({required bool animado}) {
    final dados = ref.read(nearbyDemandsControllerProvider).value;
    if (dados is! NearbyDemandsSuccess) return;
    final id = dados.selectedId;
    if (id == null) return;
    for (final d in dados.demands) {
      if (d.id == id) {
        _mapa.mostrarPino(d.posicaoMapa, animado: animado);
        return;
      }
    }
  }

  /// Ação principal do estado de demonstração [motivo] (cartão, pill e
  /// "Centralizar" sem posição do usuário). Só `permitir` abre o diálogo do SO,
  /// e só por um toque do usuário.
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

  @override
  Widget build(BuildContext context) {
    final origem = ref.watch(mapOriginControllerProvider);
    // `ref.watch` só vale no `build` (não dentro de `LayoutBuilder`).
    final tileSource = ref.watch(mapTileSourceProvider);

    ref.listen(mapOriginControllerProvider, _aoMudarOrigem);

    // Erro e vazio precisam de espaço para a mensagem e o botão de ação: o
    // sheet expande sozinho nesses estados e recolhe ao voltar com dados.
    ref.listen(nearbyDemandsControllerProvider, (previous, next) {
      final nextState = next.isLoading ? null : next.value;
      final needsRoom =
          nextState is NearbyDemandsError || nextState is NearbyDemandsEmpty;
      if (needsRoom && !_sheetExpanded) {
        setState(() {
          _sheetExpanded = true;
          _autoExpanded = true;
        });
      } else if (_autoExpanded && nextState is NearbyDemandsSuccess) {
        setState(() {
          _sheetExpanded = false;
          _autoExpanded = false;
        });
      }
      // Seleção (pino, card ou "Ver no mapa"): a câmera vai até o pino (AC-18).
      // Um `Success` com `selectedId` só nasce de `selectDemanda`.
      if (nextState is NearbyDemandsSuccess && nextState.selectedId != null) {
        _focarSelecionada(animado: true);
      }
    });

    // Durante o carregamento não há pinos: as demandas antigas seriam
    // desenhadas ao redor da origem nova.
    final asyncState = ref.watch(nearbyDemandsControllerProvider);
    final data = asyncState.isLoading ? null : asyncState.value;
    final demands = switch (data) {
      final NearbyDemandsSuccess s => s.demands,
      _ => const <DemandaProxima>[],
    };
    final needsRoom = data is NearbyDemandsError || data is NearbyDemandsEmpty;
    final selectedId = switch (data) {
      final NearbyDemandsSuccess s => s.selectedId,
      _ => null,
    };

    return Scaffold(
      // O topo não entra no SafeArea: o mapa vai até a borda de cima e o
      // `MapHeader` já respeita a barra de status.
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
                demands: demands,
                selectedId: selectedId,
                needsRoom: needsRoom,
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

  Widget _buildPill(MapOriginState origem) {
    return switch (origem) {
      MapAguardandoLocalizacao() => const LocationPill(
        label: MapPage.pillAguardando,
      ),
      MapNoUsuario() => const LocationPill(label: MapPage.pillUsuario),
      MapEmDemonstracao(:final motivo) => LocationPill(
        label: MapPage.pillDemonstracao,
        badge: const DemoBadge(),
        trailingLabel: MapPage.pillAcao,
        onTrailingTap: _acaoPrincipal(motivo),
      ),
    };
  }

  /// Cabeçalho (com um degradê de fundo para o contraste do wordmark sobre os
  /// tiles) e pill, no topo, sobre o mapa.
  Widget _buildTopo(MapOriginState origem) {
    return NotificationListener<SizeChangedLayoutNotification>(
      onNotification: (_) {
        _agendarMedicao();
        return false;
      },
      child: SizeChangedLayoutNotifier(
        child: Column(
          key: _topoKey,
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    ReparaColors.surface.withValues(alpha: 0.94),
                    ReparaColors.surface.withValues(alpha: 0.9),
                    ReparaColors.surface.withValues(alpha: 0),
                  ],
                  stops: const [0, 0.75, 1],
                ),
              ),
              child: const MapHeader(),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                ReparaSpacing.md,
                ReparaSpacing.sm,
                ReparaSpacing.md,
                0,
              ),
              child: _buildPill(origem),
            ),
          ],
        ),
      ),
    );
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

  /// Tela inteira: mapa ao fundo, cabeçalho e pill no topo, cartão de
  /// localização, CTA flutuante acima do sheet e o sheet, fixado na base.
  /// [altura] é a altura da área útil inteira.
  Widget _buildTela(
    BuildContext context, {
    required double altura,
    required double largura,
    required MapOriginState origem,
    required MapTileSource tileSource,
    required List<DemandaProxima> demands,
    required String? selectedId,
    required bool needsRoom,
  }) {
    final topo = _alturaTopo ?? _estimativaTopo(context);
    // Faixa entre o pill e a base: onde ficam o CTA e o sheet.
    final faixa = math.max(0.0, altura - topo);
    // Espaço da atribuição do mapa (AC-5), reservado acima do CTA.
    final atribuicao = ReparaMapView.alturaDaAtribuicao(
      context,
      texto: tileSource.attribution,
      largura: largura,
    );
    final heights = _sheetHeights(
      area: altura,
      available: faixa,
      contentMin: NearbyDemandsSheet.collapsedMinHeight(
        context,
        width: largura,
      ),
      needsRoom: needsRoom,
      atribuicao: atribuicao,
    );
    final sheetHeight = _sheetExpanded ? heights.expanded : heights.collapsed;
    // Com o sheet expandido, a atribuição do mapa precisa de lugar acima do CTA;
    // se a faixa não comporta os dois, o CTA fica oculto até recolher.
    final expandido = sheetHeight > heights.collapsed + 0.5;
    final ctaVisivel = _ctaCabe(
      sheetHeight: sheetHeight,
      faixa: faixa,
      atribuicao: expandido ? atribuicao : 0,
    );
    final alvo = _alvoDoMapa(origem);
    _agendarMedicao();

    // Faixa livre acima do CTA, da atribuição e do sheet colapsado: onde o
    // cartão cabe.
    final faixaLivre =
        faixa -
        heights.collapsed -
        _ctaRoom -
        atribuicao -
        2 * ReparaSpacing.sm;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Mapa (ou o aguardo da primeira leitura, sem pedir tiles).
        Positioned.fill(
          child: alvo == null
              ? const MapAwaitingLocation()
              : ReparaMapView(
                  tileSource: tileSource,
                  origem: alvo.centro,
                  demandas: demands,
                  selectedId: selectedId,
                  ultimaLeitura: alvo.leitura,
                  precisaoMetros: alvo.precisao,
                  ocupado: EdgeInsets.only(
                    top: topo,
                    bottom: heights.collapsed + _ctaRoom,
                  ),
                  // A atribuição fica acima do sheet (e do CTA, se visível)
                  // mesmo expandido (AC-5): logo acima do topo do CTA.
                  baseCoberta: ctaVisivel
                      ? sheetHeight + _ctaRoom - _ctaGap
                      : sheetHeight,
                  controller: _mapa,
                  onPronto: () => _focarSelecionada(animado: false),
                  onMarkerTap: (id) {
                    for (final d in demands) {
                      if (d.id == id) _selectDemand(d);
                    }
                  },
                  onCentralizar: _centralizar,
                ),
        ),

        // Cabeçalho e pill, sobre o mapa.
        Positioned(top: 0, left: 0, right: 0, child: _buildTopo(origem)),

        // Cartão com o motivo e as ações (região de demonstração).
        if (origem is MapEmDemonstracao &&
            MapLocationTexts.mensagem(origem.motivo) != null &&
            faixaLivre >= _cartaoAlturaMinima)
          Positioned(
            top: topo + ReparaSpacing.sm,
            left: ReparaSpacing.md,
            right: _reservaControles,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: faixaLivre),
              child: MapLocationCard(
                motivo: origem.motivo,
                tentando: _tentandoDeNovo,
                onAcaoPrincipal: _acaoPrincipal(origem.motivo),
                onAgoraNao: _agoraNao,
              ),
            ),
          ),

        // Bottom sheet de demandas (fixado na parte inferior).
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: AnimatedContainer(
            duration: ReparaDurations.standard,
            height: sheetHeight,
            child: NearbyDemandsSheet(
              onRegister: _iniciarRegistro,
              isExpanded: _sheetExpanded,
              onToggleExpanded: _toggleSheet,
              onDemandTap: _selectDemand,
              onRetry: () {
                ref.read(nearbyDemandsControllerProvider.notifier).reload();
              },
            ),
          ),
        ),

        // CTA "Registrar" (flutuante, acima do sheet; oculto quando o sheet
        // ocupa o seu espaço).
        if (ctaVisivel)
          AnimatedPositioned(
            duration: ReparaDurations.standard,
            bottom: sheetHeight + _ctaGap,
            right: ReparaSpacing.md,
            child: PrimaryButton(
              key: MapPage.registerCtaKey,
              label: 'Registrar',
              icon: Icons.add,
              onPressed: _iniciarRegistro,
            ),
          ),
      ],
    );
  }
}
