import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:repara/app/router/app_routes.dart';
import 'package:repara/app/theme/app_theme.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/core/widgets/primary_button.dart';
import 'package:repara/core/widgets/step_badge.dart';
import 'package:repara/features/report/application/report_draft_state.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/data/camera_session.dart';
import 'package:repara/features/report/data/location_service.dart';
import 'package:repara/features/report/presentation/widgets/capture_controls.dart';
import 'package:repara/features/report/presentation/widgets/capture_frame_marks.dart';
import 'package:repara/features/report/presentation/widgets/capture_location_status.dart';
import 'package:repara/features/report/presentation/widgets/capture_message_panel.dart';

/// Tela 02 do fluxo de registro: captura (etapa 1 de 3).
///
/// - Câmera e GPS só são iniciados aqui, depois do texto explicativo e do
///   "Continuar" (ou direto, se ele já foi aceito nesta execução do app): nunca
///   no bootstrap (AC-7).
/// - A foto (da câmera ou da galeria) e a coordenada vão para o rascunho e a
///   tela faz um único `push` para Detalhes (AC-9, AC-10). Durante o `push` a
///   câmera é liberada e o GPS, cancelado. Na volta pelo "voltar" de Detalhes a
///   câmera é reaberta e a coordenada do rascunho vale (sem nova assinatura,
///   AC-15). Na volta por "Refazer foto" o rascunho já não tem coordenada
///   (`limparFoto` a limpa, porque a foto nova pode ser de outro lugar): a tela
///   assina o GPS de novo e a nova leitura vale.
/// - Câmera e GPS são soltos ao sair da tela (AC-11). Foto e coordenadas nunca
///   são logadas.
/// - A galeria só abre com a localização pronta, porque Detalhes precisa da
///   coordenada; sem ela a tela explica o que falta, conforme o estado do GPS.
///   A foto da galeria recebe a posição ATUAL do aparelho, não a de onde foi
///   tirada (ADR-003); Detalhes avisa isso.
class CapturePage extends ConsumerStatefulWidget {
  const CapturePage({super.key});

  /// Chaves para os testes.
  static const shutterKey = Key('capture-shutter');
  static const continueKey = Key('capture-continue');

  /// Aviso quando a foto chega sem localização utilizável (nada é gravado).
  static const noLocationMessage =
      'Não foi possível confirmar sua localização. Tente novamente.';

  /// Por que a galeria não abre, conforme o estado do GPS. "Aguardando" só
  /// vale enquanto a leitura está em curso; nos demais casos a localização não
  /// virá sozinha e o texto diz o que o usuário pode fazer.
  static String galleryBlockedMessage(LocationState? estado) {
    switch (estado) {
      case null:
      case LocationAdquirindo():
      case LocationPronto():
        return 'Aguardando a localização para continuar.';
      case LocationPermissaoNegada():
        return 'Permita a localização para continuar.';
      case LocationPermissaoNegadaPermanente():
        return 'Ative a permissão de localização nas configurações do '
            'aparelho para continuar.';
      case LocationServicoDesligado():
        return 'Ligue a localização do aparelho para continuar.';
      case LocationIndisponivel():
        return 'Não foi possível obter sua localização. Toque em Tentar de '
            'novo para continuar.';
    }
  }

  @override
  ConsumerState<CapturePage> createState() => _CapturePageState();
}

class _CapturePageState extends ConsumerState<CapturePage> {
  /// Mantém o provider autoDispose da câmera vivo enquanto a tela existe.
  ProviderSubscription<CameraSession>? _cameraSub;
  CameraSession? _camera;
  StreamSubscription<LocationState>? _locationSub;

  /// Último estado do GPS da assinatura atual; nulo sem assinatura.
  LocationState? _location;

  /// Capturando, escolhendo da galeria ou navegando: bloqueia novos toques.
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (ref.read(capturePermissionsExplainedProvider)) {
      _start();
    }
  }

  @override
  void dispose() {
    unawaited(_locationSub?.cancel());
    unawaited(_camera?.liberar());
    _cameraSub?.close();
    super.dispose();
  }

  /// Inicia câmera e GPS (pedem as permissões ao SO). Sem `setState`: quem
  /// chama fora do `initState` chama `setState` depois, nunca o envolve (efeito
  /// colateral dentro do `setState` roda de novo se o framework o repetir).
  void _start() {
    final subscription = ref.listenManual(cameraSessionProvider, (_, _) {});
    _cameraSub = subscription;
    final camera = subscription.read();
    _camera = camera;
    unawaited(camera.inicializar());
    _subscribeLocation();
  }

  void _continuar() {
    ref.read(capturePermissionsExplainedProvider.notifier).marcar();
    _start();
    setState(() {});
  }

  /// Assina `observar()` (de novo, se já houver assinatura).
  void _subscribeLocation() {
    unawaited(_locationSub?.cancel());
    _location = const LocationAdquirindo();
    _locationSub = ref
        .read(locationServiceProvider)
        .observar()
        .listen(
          (state) {
            if (mounted) {
              setState(() => _location = state);
            }
          },
          onError: (Object _) {
            // Nunca mostra o texto da exceção.
            if (mounted) {
              setState(() => _location = const LocationIndisponivel());
            }
          },
        );
  }

  void _retryLocation() {
    _subscribeLocation();
    setState(() {});
  }

  void _cancelLocation() {
    unawaited(_locationSub?.cancel());
    _locationSub = null;
    _location = null;
  }

  /// Estado do GPS exibido: o da assinatura ou, sem ela (volta de Detalhes), a
  /// coordenada já fixada no rascunho.
  LocationState? _effectiveLocation(ReportDraftState draft) {
    final current = _location;
    if (current != null) {
      return current;
    }
    final coordinate = draft.coordenada;
    if (coordinate != null) {
      return LocationPronto(
        coordenada: coordinate,
        precisaoMetros: draft.precisaoMetros ?? 0,
      );
    }
    return null;
  }

  void _notify(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _takePhoto() async {
    final camera = _camera;
    if (camera == null || _busy) {
      return;
    }
    setState(() => _busy = true);
    final Uint8List bytes;
    try {
      bytes = await camera.capturar();
    } on Object {
      // Nunca mostra o texto da exceção.
      if (mounted) {
        setState(() => _busy = false);
        _notify('Não foi possível tirar a foto. Tente novamente.');
      }
      return;
    }
    if (!mounted) {
      return;
    }
    await _commitAndAdvance(bytes);
  }

  Future<void> _openGallery(ReportDraftState draft) async {
    if (_busy) {
      return;
    }
    final location = _effectiveLocation(draft);
    if (location is! LocationPronto) {
      _notify(
        _camera == null
            ? 'Toque em Continuar para permitir a localização.'
            : CapturePage.galleryBlockedMessage(location),
      );
      return;
    }
    setState(() => _busy = true);
    Uint8List? bytes;
    var failed = false;
    try {
      bytes = await ref.read(galleryPickerProvider).escolher();
    } on Object {
      failed = true;
    }
    if (!mounted) {
      return;
    }
    if (bytes == null) {
      setState(() => _busy = false);
      if (failed) {
        _notify('Não foi possível abrir a galeria. Tente novamente.');
      }
      return;
    }
    await _commitAndAdvance(bytes);
  }

  /// Fixa foto e coordenada no rascunho e segue para Detalhes (um único push).
  ///
  /// Sem localização pronta nem no rascunho (o GPS falhou durante a captura ou
  /// a escolha), não avança nem grava a foto: Detalhes sem coordenada se
  /// trocaria pela captura e empilharia outra `CapturePage`.
  Future<void> _commitAndAdvance(Uint8List bytes) async {
    final draftController = ref.read(reportDraftControllerProvider.notifier);
    final location = _location;
    if (location is! LocationPronto &&
        !ref.read(reportDraftControllerProvider).temLocalizacao) {
      setState(() => _busy = false);
      _notify(CapturePage.noLocationMessage);
      return;
    }
    draftController.definirFoto(bytes);
    if (location is LocationPronto) {
      draftController.definirLocalizacao(
        location.coordenada,
        location.precisaoMetros,
      );
    }
    // Coordenada fixada: o GPS contínuo não é mais necessário.
    _cancelLocation();
    // A câmera fica solta enquanto Detalhes está aberta.
    unawaited(_camera?.liberar());
    await context.push<void>(AppRoutes.reportDetails);
    if (!mounted) {
      return;
    }
    setState(() => _busy = false);
    unawaited(_camera?.inicializar());
    if (!ref.read(reportDraftControllerProvider).temLocalizacao) {
      _retryLocation();
    }
  }

  Future<void> _cycleFlash(CameraSession camera, List<ModoFlash> modes) async {
    final index = modes.indexOf(camera.flashAtual);
    await camera.definirFlash(modes[(index + 1) % modes.length]);
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _cancel() async {
    if (_busy) {
      return;
    }
    if (ref.read(reportDraftControllerProvider).sujo) {
      final discard = await _confirmDiscard();
      if (discard != true || !mounted) {
        return;
      }
      ref.read(reportDraftControllerProvider.notifier).descartar();
    }
    _leave();
  }

  Future<bool?> _confirmDiscard() {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Descartar ocorrência?'),
        content: const Text('Os dados já preenchidos serão perdidos.'),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Manter'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Descartar'),
          ),
        ],
      ),
    );
  }

  /// Volta ao mapa: `pop` (a captura foi empilhada sobre ele) ou, se a captura
  /// for a primeira rota, `go`.
  void _leave() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.map);
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = ref.watch(reportDraftControllerProvider);
    final camera = _camera;

    return Theme(
      data: AppTheme.capture,
      child: PopScope(
        canPop: !draft.sujo,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) {
            unawaited(_cancel());
          }
        },
        child: Scaffold(
          body: SafeArea(
            child: camera == null
                ? _body(draft, null, null)
                : ValueListenableBuilder<CameraState>(
                    valueListenable: camera.estado,
                    builder: (context, state, _) => _body(draft, camera, state),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _body(
    ReportDraftState draft,
    CameraSession? camera,
    CameraState? cameraState,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final location = _effectiveLocation(draft);
    final ready = cameraState is CameraPronta;
    final canShoot = ready && location is LocationPronto && !_busy;
    final flashModes = cameraState is CameraPronta
        ? cameraState.modosFlash
        : const <ModoFlash>[];
    final pill = location == null
        ? null
        : Padding(
            padding: const EdgeInsets.all(ReparaSpacing.sm),
            child: CaptureLocationStatus(
              estado: location,
              onAbrirConfiguracoes: () => unawaited(
                ref.read(locationServiceProvider).abrirConfiguracoes(),
              ),
              onTentarDeNovo: _retryLocation,
            ),
          );

    return Column(
      children: [
        _topBar(textTheme),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: ReparaSpacing.sm),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(ReparaRadii.xl),
              child: ColoredBox(
                color: ReparaColors.captureChip,
                child: cameraState is CameraPronta
                    ? Column(
                        children: [
                          ?pill,
                          Expanded(child: _cameraArea(camera, cameraState)),
                        ],
                      )
                    // Sem preview o conteúdo rola: com texto grande a pill de
                    // falha do GPS e a mensagem da câmera não cabem juntas.
                    : LayoutBuilder(
                        builder: (context, constraints) =>
                            SingleChildScrollView(
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  minHeight: constraints.maxHeight,
                                ),
                                child: Column(
                                  mainAxisAlignment: pill == null
                                      ? MainAxisAlignment.center
                                      : MainAxisAlignment.start,
                                  children: [
                                    ?pill,
                                    _cameraArea(camera, cameraState),
                                  ],
                                ),
                              ),
                            ),
                      ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            ReparaSpacing.xl,
            ReparaSpacing.lg,
            ReparaSpacing.xl,
            ReparaSpacing.xs,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              CaptureGalleryButton(
                onPressed: _busy ? null : () => unawaited(_openGallery(draft)),
              ),
              CaptureShutterButton(
                key: CapturePage.shutterKey,
                onPressed: canShoot ? () => unawaited(_takePhoto()) : null,
              ),
              if (camera != null && flashModes.isNotEmpty)
                CaptureFlashButton(
                  modo: camera.flashAtual,
                  onPressed: () => unawaited(_cycleFlash(camera, flashModes)),
                )
              else
                const SizedBox.square(dimension: ReparaSizes.minTouchTarget),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            ReparaSpacing.xl,
            ReparaSpacing.xs,
            ReparaSpacing.xl,
            ReparaSpacing.md,
          ),
          child: Text(
            'Sem cadastro. Você pode se identificar depois.',
            textAlign: TextAlign.center,
            style: textTheme.labelSmall?.copyWith(
              color: ReparaColors.captureTextMuted,
            ),
          ),
        ),
      ],
    );
  }

  Widget _topBar(TextTheme textTheme) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: ReparaSizes.appBarHeight),
      // `Flexible` soltos: com texto grande, "Cancelar" e o título cedem
      // espaço (reticências) em vez de estourar a linha.
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const SizedBox(width: ReparaSpacing.xs),
          Flexible(
            child: TextButton(
              onPressed: _busy ? null : () => unawaited(_cancel()),
              child: const Text(
                'Cancelar',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          Flexible(
            child: Semantics(
              header: true,
              child: Text(
                'Nova ocorrência',
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: textTheme.titleMedium,
              ),
            ),
          ),
          const StepBadge(current: 1, total: 3),
          const SizedBox(width: ReparaSpacing.md),
        ],
      ),
    );
  }

  Widget _cameraArea(CameraSession? camera, CameraState? state) {
    if (camera == null || state == null) {
      return CaptureMessagePanel(
        icon: Icons.photo_camera_outlined,
        message:
            'Precisamos da câmera e da sua localização para registrar a '
            'ocorrência.',
        actions: [
          PrimaryButton(
            key: CapturePage.continueKey,
            label: 'Continuar',
            variant: PrimaryButtonVariant.flow,
            onPressed: _continuar,
          ),
        ],
      );
    }
    switch (state) {
      case CameraPronta():
        return Stack(
          fit: StackFit.expand,
          children: [
            Semantics(
              label: 'Visor da câmera',
              child: Center(child: camera.preview()),
            ),
            const CaptureFrameMarks(),
          ],
        );
      case CameraNaoInicializada():
      case CameraInicializando():
        return Padding(
          padding: const EdgeInsets.all(ReparaSpacing.xl),
          child: Semantics(
            label: 'Abrindo a câmera',
            liveRegion: true,
            child: const CircularProgressIndicator(),
          ),
        );
      case CameraPermissaoNegada():
        return CaptureMessagePanel(
          icon: Icons.no_photography_outlined,
          message:
              'Sem permissão para usar a câmera. Você ainda pode escolher uma '
              'foto da galeria.',
          actions: [
            PrimaryButton(
              label: 'Tentar novamente',
              variant: PrimaryButtonVariant.flow,
              onPressed: () => unawaited(camera.inicializar()),
            ),
            TextButton(
              onPressed: () => unawaited(camera.abrirConfiguracoes()),
              child: const Text('Abrir configurações'),
            ),
          ],
        );
      case CameraPermissaoNegadaPermanente():
        return CaptureMessagePanel(
          icon: Icons.no_photography_outlined,
          message:
              'O acesso à câmera está bloqueado. Ative nas configurações do '
              'aparelho ou escolha uma foto da galeria.',
          actions: [
            PrimaryButton(
              label: 'Abrir configurações',
              variant: PrimaryButtonVariant.flow,
              onPressed: () => unawaited(camera.abrirConfiguracoes()),
            ),
          ],
        );
      case CameraIndisponivel():
        return CaptureMessagePanel(
          icon: Icons.videocam_off_outlined,
          message:
              'A câmera não está disponível agora. Você ainda pode escolher '
              'uma foto da galeria.',
          actions: [
            PrimaryButton(
              label: 'Tentar novamente',
              variant: PrimaryButtonVariant.flow,
              onPressed: () => unawaited(camera.inicializar()),
            ),
          ],
        );
    }
  }
}
