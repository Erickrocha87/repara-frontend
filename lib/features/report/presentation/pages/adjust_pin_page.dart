import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:repara/app/router/app_routes.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/core/widgets/flow_top_bar.dart';
import 'package:repara/core/widgets/primary_button.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/map/data/map_tile_source.dart';
import 'package:repara/features/map/domain/map_projection.dart';
import 'package:repara/features/map/presentation/widgets/repara_map_view.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/domain/ajuste_pino.dart';

/// Tela "Ajustar local" (AC-14, AC-24; redesign AC-18).
///
/// Mapa real em modo seleção ([ReparaMapView.selecao]): o pino fica fixo no
/// centro e a pessoa arrasta o mapa. Mostra o ponto "GPS" e o círculo de
/// precisão da leitura original, "A N m do ponto que o GPS marcou" (atualiza
/// enquanto o mapa se move), "Confirmar local" e "Voltar para a posição do
/// GPS" (recentra na leitura).
///
/// Além de [limiteAjustePinoMetros] da leitura do GPS (ADR-003) "Confirmar
/// local" fica desabilitado e um aviso explica o limite; o rascunho também
/// limita ao gravar. "Confirmar local" grava a coordenada no rascunho (origem
/// "ajustada manualmente") e volta; o botão voltar descarta o ajuste. Guarda:
/// sem localização no rascunho, troca a tela pela captura. A coordenada nunca é
/// logada, nem vai para semântica ou rota: só a distância em metros é exibida.
class AdjustPinPage extends ConsumerStatefulWidget {
  const AdjustPinPage({super.key});

  static const mapKey = Key('adjust-pin-map');
  static const confirmKey = Key('adjust-pin-confirm');
  static const recenterKey = Key('adjust-pin-recenter');
  static const limitWarningKey = Key('adjust-pin-limit-warning');
  static const stepNorthKey = Key('adjust-pin-step-north');
  static const stepSouthKey = Key('adjust-pin-step-south');
  static const stepEastKey = Key('adjust-pin-step-east');
  static const stepWestKey = Key('adjust-pin-step-west');

  static const instruction = 'Arraste o mapa até o local exato';
  static const stepsHint =
      'Ou mova o local em passos de 10 metros, sem arrastar';
  static const confirmLabel = 'Confirmar local';
  static const recenterLabel = 'Voltar para a posição do GPS';

  /// "A N m do ponto que o GPS marcou".
  static String distanceText(int metros) =>
      'A $metros m do ponto que o GPS marcou';

  /// Rótulo (tooltip e semântica) de um botão de passo; [direcao] é "norte",
  /// "sul", "leste" ou "oeste".
  static String stepLabel(String direcao) =>
      'Mover ${passoAjustePinoMetros.round()} metros para o $direcao';

  /// Tolerância, em metros, para duas coordenadas valerem como o mesmo ponto
  /// (volta ao GPS, só zoom) e para o ponto "exatamente no limite" não passar
  /// dele por erro de ponto flutuante.
  static const double toleranciaMetros = 0.5;
  static const double _folgaLimiteMetros = 0.01;

  /// Distância inteira mostrada: arredonda para cima acima do limite (nunca
  /// "A 90 m" com o botão desabilitado), senão para o mais próximo.
  static int distanciaMostrada(double metros) {
    if (metros > limiteAjustePinoMetros + _folgaLimiteMetros) {
      return metros.ceil();
    }
    return metros.round();
  }

  /// Aviso do limite de ajuste (ADR-003).
  static String limitWarning() =>
      'O local precisa ficar a até ${limiteAjustePinoMetros.round()} m do '
      'ponto que o GPS marcou. Arraste o mapa para mais perto.';

  @override
  ConsumerState<AdjustPinPage> createState() => _AdjustPinPageState();
}

class _AdjustPinPageState extends ConsumerState<AdjustPinPage> {
  final ReparaMapController _mapa = ReparaMapController();

  /// Leitura do GPS, referência do limite.
  late final Coordenada? _reference;

  /// Local escolhido (centro do mapa), só local até "Confirmar local".
  late Coordenada _current;

  /// Rascunho sem localização: a tela foi trocada pela captura.
  late final bool _redirecting;

  /// Centro com que o mapa abre (a coordenada já ajustada, ou o GPS).
  late final Coordenada _initial;

  @override
  void initState() {
    super.initState();
    final draft = ref.read(reportDraftControllerProvider);
    _reference = draft.referenciaGps;
    _redirecting = draft.coordenada == null || _reference == null;
    _initial =
        draft.coordenada ??
        _reference ??
        const Coordenada(latitude: 0, longitude: 0);
    _current = _initial;
    if (_redirecting) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          context.pushReplacement(AppRoutes.reportCapture);
        }
      });
    }
  }

  @override
  void dispose() {
    _mapa.dispose();
    super.dispose();
  }

  /// Fecha sem alterar o rascunho.
  void _close() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.pushReplacement(AppRoutes.reportDetails);
    }
  }

  void _confirm() {
    final draft = ref.read(reportDraftControllerProvider);
    final gravada = draft.coordenada;
    // Arrastar e voltar ao ponto (ou só dar zoom) deixa o centro a poucos
    // centímetros do original por erro de ponto flutuante: isso não é um
    // ajuste manual.
    if (gravada == null ||
        distanceMeters(gravada, _current) >= AdjustPinPage.toleranciaMetros) {
      ref
          .read(reportDraftControllerProvider.notifier)
          .ajustarLocalizacao(_current);
    }
    _close();
  }

  /// Move o local [passoAjustePinoMetros] para [direcao]. Dentro do limite o
  /// passo nunca leva para fora dele (clamp radial, como o rascunho); quem já
  /// está fora (arrastou além) anda livre, para poder voltar.
  void _step({double east = 0, double north = 0}) {
    final reference = _reference;
    if (reference == null) return;
    final atual = offsetMeters(origin: reference, target: _current);
    var leste = atual.east + east;
    var norte = atual.north + north;
    if (distanceMeters(reference, _current) <=
        limiteAjustePinoMetros + AdjustPinPage._folgaLimiteMetros) {
      final limitado = limitarDeslocamento(leste, norte);
      leste = limitado.leste;
      norte = limitado.norte;
    }
    final alvo = coordinateAtOffset(
      origin: reference,
      eastMeters: leste,
      northMeters: norte,
    );
    setState(() => _current = alvo);
    _mapa.centralizarEm(alvo, animado: false);
  }

  void _onCenter(Coordenada center) {
    if (!mounted) return;
    setState(() => _current = center);
  }

  void _recenter(Coordenada reference) {
    setState(() => _current = reference);
    _mapa.centralizarEm(reference);
  }

  @override
  Widget build(BuildContext context) {
    final reference = _reference;
    if (_redirecting || reference == null) {
      return const Scaffold(backgroundColor: ReparaColors.surface);
    }
    final textTheme = Theme.of(context).textTheme;
    final distance = distanceMeters(reference, _current);
    final overLimit =
        distance > limiteAjustePinoMetros + AdjustPinPage._folgaLimiteMetros;
    final precisao = ref.watch(
      reportDraftControllerProvider.select((d) => d.precisaoMetros),
    );
    final tileSource = ref.watch(mapTileSourceProvider);

    return Scaffold(
      backgroundColor: ReparaColors.surface,
      body: SafeArea(
        child: Column(
          children: [
            FlowTopBar(onBack: _close, title: 'Ajustar local'),
            Expanded(
              child: ClipRect(
                child: ReparaMapView.selecao(
                  key: AdjustPinPage.mapKey,
                  tileSource: tileSource,
                  centroInicial: _initial,
                  ultimaLeitura: reference,
                  precisaoMetros: precisao,
                  controller: _mapa,
                  onCentroMudou: _onCenter,
                ),
              ),
            ),
            DecoratedBox(
              decoration: const BoxDecoration(
                color: ReparaColors.surface,
                border: Border(
                  top: BorderSide(
                    color: ReparaColors.border,
                    width: ReparaSizes.hairline,
                  ),
                ),
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.5,
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    ReparaSpacing.lg,
                    ReparaSpacing.sm,
                    ReparaSpacing.lg,
                    ReparaSpacing.sm,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        AdjustPinPage.instruction,
                        style: textTheme.bodySmall,
                      ),
                      const SizedBox(height: ReparaSpacing.xxs),
                      // Sem região viva: ela anunciaria a cada quadro do
                      // arrasto. Quem avisa é o aviso do limite, só ao cruzá-lo.
                      Text(
                        AdjustPinPage.distanceText(
                          AdjustPinPage.distanciaMostrada(distance),
                        ),
                        style: textTheme.titleSmall,
                      ),
                      if (overLimit) ...[
                        const SizedBox(height: ReparaSpacing.xs),
                        _LimitWarning(
                          key: AdjustPinPage.limitWarningKey,
                          text: AdjustPinPage.limitWarning(),
                        ),
                      ],
                      const SizedBox(height: ReparaSpacing.xs),
                      Text(AdjustPinPage.stepsHint, style: textTheme.bodySmall),
                      Wrap(
                        alignment: WrapAlignment.spaceEvenly,
                        children: [
                          _StepButton(
                            key: AdjustPinPage.stepNorthKey,
                            icon: Icons.arrow_upward,
                            label: AdjustPinPage.stepLabel('norte'),
                            onPressed: () =>
                                _step(north: passoAjustePinoMetros),
                          ),
                          _StepButton(
                            key: AdjustPinPage.stepSouthKey,
                            icon: Icons.arrow_downward,
                            label: AdjustPinPage.stepLabel('sul'),
                            onPressed: () =>
                                _step(north: -passoAjustePinoMetros),
                          ),
                          _StepButton(
                            key: AdjustPinPage.stepEastKey,
                            icon: Icons.arrow_forward,
                            label: AdjustPinPage.stepLabel('leste'),
                            onPressed: () => _step(east: passoAjustePinoMetros),
                          ),
                          _StepButton(
                            key: AdjustPinPage.stepWestKey,
                            icon: Icons.arrow_back,
                            label: AdjustPinPage.stepLabel('oeste'),
                            onPressed: () =>
                                _step(east: -passoAjustePinoMetros),
                          ),
                        ],
                      ),
                      const SizedBox(height: ReparaSpacing.xs),
                      PrimaryButton(
                        key: AdjustPinPage.confirmKey,
                        label: AdjustPinPage.confirmLabel,
                        variant: PrimaryButtonVariant.flow,
                        expand: true,
                        onPressed: overLimit ? null : _confirm,
                      ),
                      const SizedBox(height: ReparaSpacing.xs),
                      PrimaryButton(
                        key: AdjustPinPage.recenterKey,
                        label: AdjustPinPage.recenterLabel,
                        icon: Icons.my_location,
                        variant: PrimaryButtonVariant.outline,
                        expand: true,
                        onPressed: () => _recenter(reference),
                      ),
                    ],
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

/// Botão de passo (N/S/L/O) de 48 dp, com tooltip e semântica em pt-BR.
class _StepButton extends StatelessWidget {
  const _StepButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      tooltip: label,
      icon: Icon(icon),
      style: IconButton.styleFrom(
        minimumSize: const Size.square(ReparaSizes.minTouchTarget),
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
    );
  }
}

/// Aviso do limite de ajuste (cor de status, ícone decorativo).
class _LimitWarning extends StatelessWidget {
  const _LimitWarning({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      container: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: ReparaColors.statusOpenBackground,
          borderRadius: BorderRadius.circular(ReparaRadii.md),
        ),
        child: Padding(
          padding: const EdgeInsets.all(ReparaSpacing.sm),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ExcludeSemantics(
                child: Icon(
                  Icons.warning_amber_rounded,
                  size: ReparaSizes.iconSm,
                  color: ReparaColors.statusOpenForeground,
                ),
              ),
              const SizedBox(width: ReparaSpacing.xs),
              Expanded(
                child: Text(
                  text,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: ReparaColors.statusOpenForeground),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
