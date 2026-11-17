import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:repara/app/router/app_routes.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/core/widgets/flow_top_bar.dart';
import 'package:repara/core/widgets/primary_button.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/map/domain/map_projection.dart';
import 'package:repara/features/map/presentation/widgets/stylized_map.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/domain/ajuste_pino.dart';

/// Tela "Ajustar pino" (AC-14, AC-24).
///
/// Mapa estilizado centrado na leitura original do GPS, com o pino arrastável
/// (alvo de 48 dp). O arrasto é convertido em metros pelo inverso de
/// [projectToMapArea] e limitado, radialmente, a [limiteAjustePinoMetros] da
/// leitura do GPS (mesmo se o pino já tinha sido ajustado antes). Os botões de
/// passo (N/S/L/O) são a alternativa ao arrasto.
///
/// "Confirmar" grava a coordenada no rascunho (origem "ajustada manualmente")
/// e volta; "Cancelar" e voltar descartam o arrasto sem alterar nada. Guarda:
/// sem localização no rascunho, troca a tela pela captura. As coordenadas
/// nunca são logadas nem exibidas aqui: só o deslocamento em metros.
class AdjustPinPage extends ConsumerStatefulWidget {
  const AdjustPinPage({super.key});

  static const pinKey = Key('adjust-pin-handle');
  static const confirmKey = Key('adjust-pin-confirm');
  static const cancelKey = Key('adjust-pin-cancel');
  static const stepNorthKey = Key('adjust-pin-step-north');
  static const stepSouthKey = Key('adjust-pin-step-south');
  static const stepEastKey = Key('adjust-pin-step-east');
  static const stepWestKey = Key('adjust-pin-step-west');

  static const instruction = 'Arraste o pino até o local exato';

  @override
  ConsumerState<AdjustPinPage> createState() => _AdjustPinPageState();
}

class _AdjustPinPageState extends ConsumerState<AdjustPinPage> {
  /// Raio de visão do mapa: o círculo de 100 m ocupa 80% do raio de visão, com
  /// folga para o pino no limite não encostar na borda.
  static const double _viewRadiusMeters = limiteAjustePinoMetros * 1.25;

  /// Diâmetro do pino visível (o alvo de toque é [ReparaSizes.minTouchTarget]).
  static const double _pinDiameter = ReparaSpacing.xl;

  /// Leitura do GPS, centro do mapa e referência do limite.
  late final Coordenada? _reference;

  /// Posição atual do pino, só local até "Confirmar".
  late Coordenada _current;

  /// Rascunho sem localização: a tela foi trocada pela captura.
  late final bool _redirecting;

  @override
  void initState() {
    super.initState();
    final draft = ref.read(reportDraftControllerProvider);
    _reference = draft.referenciaGps;
    _redirecting = draft.coordenada == null || _reference == null;
    _current =
        draft.coordenada ??
        _reference ??
        const Coordenada(latitude: 0, longitude: 0);
    if (_redirecting) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          context.pushReplacement(AppRoutes.reportCapture);
        }
      });
    }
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
    if (_current != draft.coordenada) {
      ref
          .read(reportDraftControllerProvider.notifier)
          .ajustarLocalizacao(_current);
    }
    _close();
  }

  /// Move o pino para [target], limitado ao raio permitido em torno do GPS.
  void _moveTo(Coordenada reference, Coordenada target) {
    final offset = offsetMeters(origin: reference, target: target);
    final limited = limitarDeslocamento(offset.east, offset.north);
    setState(() {
      _current = coordinateAtOffset(
        origin: reference,
        eastMeters: limited.leste,
        northMeters: limited.norte,
      );
    });
  }

  void _drag(Coordenada reference, Size area, Offset delta) {
    final from = projectToMapArea(
      center: reference,
      point: _current,
      radiusMeters: _viewRadiusMeters,
      width: area.width,
      height: area.height,
    );
    final target = unprojectFromMapArea(
      center: reference,
      point: (x: from.x + delta.dx, y: from.y + delta.dy),
      radiusMeters: _viewRadiusMeters,
      width: area.width,
      height: area.height,
    );
    _moveTo(reference, target);
  }

  void _step(Coordenada reference, {double east = 0, double north = 0}) {
    final offset = offsetMeters(origin: reference, target: _current);
    final target = coordinateAtOffset(
      origin: reference,
      eastMeters: offset.east + east,
      northMeters: offset.north + north,
    );
    _moveTo(reference, target);
  }

  static String _metros(int n) => n == 1 ? '1 metro' : '$n metros';

  @override
  Widget build(BuildContext context) {
    final reference = _reference;
    if (_redirecting || reference == null) {
      return const Scaffold(backgroundColor: ReparaColors.surface);
    }
    final textTheme = Theme.of(context).textTheme;
    final shift = distanceMeters(reference, _current).round();

    return Scaffold(
      backgroundColor: ReparaColors.surface,
      body: SafeArea(
        child: Column(
          children: [
            FlowTopBar(onBack: _close, title: 'Ajustar pino'),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                ReparaSpacing.lg,
                ReparaSpacing.xxs,
                ReparaSpacing.lg,
                ReparaSpacing.sm,
              ),
              child: SizedBox(
                width: double.infinity,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AdjustPinPage.instruction,
                      style: textTheme.bodyMedium,
                    ),
                    const SizedBox(height: ReparaSpacing.xxs),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        'Deslocamento: $shift m '
                        '(máximo ${limiteAjustePinoMetros.round()} m)',
                        style: textTheme.labelSmall?.copyWith(
                          color: ReparaColors.inkMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(child: _buildMap(reference, shift)),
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
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  ReparaSpacing.lg,
                  ReparaSpacing.xs,
                  ReparaSpacing.lg,
                  ReparaSpacing.sm,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Ou mova o pino em passos de '
                      '${passoAjustePinoMetros.round()} m',
                      textAlign: TextAlign.center,
                      style: textTheme.labelSmall?.copyWith(
                        color: ReparaColors.inkMuted,
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _stepButton(
                          key: AdjustPinPage.stepWestKey,
                          icon: Icons.arrow_back,
                          direction: 'oeste',
                          onPressed: () =>
                              _step(reference, east: -passoAjustePinoMetros),
                        ),
                        _stepButton(
                          key: AdjustPinPage.stepNorthKey,
                          icon: Icons.arrow_upward,
                          direction: 'norte',
                          onPressed: () =>
                              _step(reference, north: passoAjustePinoMetros),
                        ),
                        _stepButton(
                          key: AdjustPinPage.stepSouthKey,
                          icon: Icons.arrow_downward,
                          direction: 'sul',
                          onPressed: () =>
                              _step(reference, north: -passoAjustePinoMetros),
                        ),
                        _stepButton(
                          key: AdjustPinPage.stepEastKey,
                          icon: Icons.arrow_forward,
                          direction: 'leste',
                          onPressed: () =>
                              _step(reference, east: passoAjustePinoMetros),
                        ),
                      ],
                    ),
                    const SizedBox(height: ReparaSpacing.xs),
                    Row(
                      children: [
                        Expanded(
                          child: PrimaryButton(
                            key: AdjustPinPage.cancelKey,
                            label: 'Cancelar',
                            variant: PrimaryButtonVariant.outline,
                            expand: true,
                            onPressed: _close,
                          ),
                        ),
                        const SizedBox(width: ReparaSpacing.sm),
                        Expanded(
                          child: PrimaryButton(
                            key: AdjustPinPage.confirmKey,
                            label: 'Confirmar',
                            variant: PrimaryButtonVariant.flow,
                            expand: true,
                            onPressed: _confirm,
                          ),
                        ),
                      ],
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

  Widget _stepButton({
    required Key key,
    required IconData icon,
    required String direction,
    required VoidCallback onPressed,
  }) {
    return IconButton(
      key: key,
      onPressed: onPressed,
      tooltip:
          'Mover ${passoAjustePinoMetros.round()} metros para o $direction',
      icon: Icon(icon),
    );
  }

  Widget _buildMap(Coordenada reference, int shift) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final area = Size(constraints.maxWidth, constraints.maxHeight);
        final pin = projectToMapArea(
          center: reference,
          point: _current,
          radiusMeters: _viewRadiusMeters,
          width: area.width,
          height: area.height,
        );
        final center = projectToMapArea(
          center: reference,
          point: reference,
          radiusMeters: _viewRadiusMeters,
          width: area.width,
          height: area.height,
        );
        final edge = projectToMapArea(
          center: reference,
          point: coordinateAtOffset(
            origin: reference,
            eastMeters: limiteAjustePinoMetros,
            northMeters: 0,
          ),
          radiusMeters: _viewRadiusMeters,
          width: area.width,
          height: area.height,
        );
        const half = ReparaSizes.minTouchTarget / 2;

        return Stack(
          clipBehavior: Clip.none,
          children: [
            const StylizedMapCanvas(regionName: 'ajuste do pino'),
            IgnorePointer(
              child: CustomPaint(
                size: area,
                painter: _LimitPainter(
                  center: Offset(center.x, center.y),
                  radius: edge.x - center.x,
                ),
              ),
            ),
            Positioned(
              left: pin.x - half,
              top: pin.y - half,
              width: ReparaSizes.minTouchTarget,
              height: ReparaSizes.minTouchTarget,
              child: Semantics(
                label: 'Pino da ocorrência',
                value: 'deslocado ${_metros(shift)}',
                hint:
                    'Arraste ou use os botões de direção para '
                    'mover o pino',
                child: GestureDetector(
                  key: AdjustPinPage.pinKey,
                  behavior: HitTestBehavior.opaque,
                  onPanUpdate: (d) => _drag(reference, area, d.delta),
                  child: const Center(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: ReparaColors.accentAmber,
                        shape: BoxShape.circle,
                        border: Border.fromBorderSide(
                          BorderSide(
                            color: ReparaColors.brandInk,
                            width: ReparaSizes.outlineButtonBorderWidth,
                          ),
                        ),
                        boxShadow: ReparaShadows.marker,
                      ),
                      child: SizedBox.square(dimension: _pinDiameter),
                    ),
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

/// Círculo da área permitida (raio de [limiteAjustePinoMetros]).
class _LimitPainter extends CustomPainter {
  const _LimitPainter({required this.center, required this.radius});

  final Offset center;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawCircle(
        center,
        radius,
        Paint()
          ..color = ReparaColors.brandPrimary.withValues(
            alpha: ReparaOpacity.pinLimitFill,
          ),
      )
      ..drawCircle(
        center,
        radius,
        Paint()
          ..color = ReparaColors.brandPrimary
          ..style = PaintingStyle.stroke
          ..strokeWidth = ReparaSizes.outlineButtonBorderWidth,
      );
  }

  @override
  bool shouldRepaint(covariant _LimitPainter old) =>
      old.center != center || old.radius != radius;
}
