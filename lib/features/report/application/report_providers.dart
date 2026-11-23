import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repara/core/config/app_config_providers.dart';
import 'package:repara/core/session/session_providers.dart';
import 'package:repara/core/session/uuid_v4.dart';
import 'package:repara/features/report/application/report_draft_controller.dart';
import 'package:repara/features/report/application/report_draft_state.dart';
import 'package:repara/features/report/application/report_submission_controller.dart';
import 'package:repara/features/report/application/report_submission_state.dart';
import 'package:repara/features/report/data/camera_plugin_session.dart';
import 'package:repara/features/report/data/camera_session.dart';
import 'package:repara/features/report/data/gallery_picker.dart';
import 'package:repara/features/report/data/geolocator_location_service.dart';
import 'package:repara/features/report/data/image_picker_gallery.dart';
import 'package:repara/features/report/data/location_service.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';

/// Rascunho da nova ocorrência (estado em memória, ver AC-15).
final reportDraftControllerProvider =
    NotifierProvider<ReportDraftController, ReportDraftState>(
      ReportDraftController.new,
    );

/// Relógio usado ao montar o rascunho de envio; testes fazem override.
final reportClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// Gerador da chave de idempotência do envio (UUID v4 com `Random.secure`);
/// testes fazem override para chaves previsíveis.
final chaveIdempotenciaGeradorProvider = Provider<String Function()>(
  (ref) => gerarUuidV4,
);

/// Identidade atual da sessão (sobe em sessão nova, vínculo e logout). Uma
/// mudança de identidade invalida a chave de idempotência em uso (o servidor
/// responde `409` a uma chave reutilizada por outro dono). No modo mock não há
/// sessão: a identidade é fixa.
final identidadeEnvioProvider = Provider<int Function()>((ref) {
  if (ref.watch(appConfigProvider).mockMode) return () => 0;
  final sessao = ref.watch(sessionManagerProvider);
  return () => sessao.identidade;
});

/// Garante que há sessão (token válido) ANTES de a chave de idempotência ser
/// associada a uma identidade: a primeira sessão, criada com atraso, sobe a
/// identidade e, sem isto, faria a chave girar na primeira nova tentativa. No
/// modo mock não há sessão.
final garantirSessaoEnvioProvider = Provider<Future<void> Function()?>((ref) {
  if (ref.watch(appConfigProvider).mockMode) return null;
  final sessao = ref.watch(sessionManagerProvider);
  return () async {
    await sessao.token();
  };
});

/// Busca de semelhantes e envio da ocorrência (T13).
final reportSubmissionControllerProvider =
    NotifierProvider<ReportSubmissionController, ReportSubmissionState>(
      ReportSubmissionController.new,
    );

/// Resultado do envio para a rota `/report/success`; nulo até enviar.
final resultadoEnvioProvider = Provider<ResultadoEnvio?>((ref) {
  final estado = ref.watch(reportSubmissionControllerProvider);
  return estado is Enviado ? estado.resultado : null;
});

/// Se o texto explicativo das permissões (câmera e localização) da captura já
/// foi aceito nesta execução do app. Só em memória (não é persistido): depois
/// do primeiro "Continuar", as próximas entradas na captura iniciam câmera e
/// GPS direto, ao entrar na tela.
class CapturePermissionsExplained extends Notifier<bool> {
  @override
  bool build() => false;

  void marcar() => state = true;
}

final capturePermissionsExplainedProvider =
    NotifierProvider<CapturePermissionsExplained, bool>(
      CapturePermissionsExplained.new,
    );

/// Serviço de localização real (`geolocator`, só "durante o uso").
///
/// Criá-lo não toca no plugin: a leitura só começa quando alguém assina
/// `observar()` (na tela de captura). Testes fazem override com
/// `FakeLocationService`.
final locationServiceProvider = Provider<LocationService>(
  (ref) => GeolocatorLocationService(),
);

/// Sessão de câmera real (`camera`).
///
/// `autoDispose`: o provider é o dono da sessão e, quando ninguém mais o
/// observa, `encerrar` solta a câmera, remove o observador de ciclo de vida e
/// descarta o `ValueNotifier` de `estado`. Criá-la não toca no plugin; ele só é
/// usado em `inicializar()`. Testes fazem override com `FakeCameraSession`.
///
/// T10: manter o provider vivo com `ref.watch`/`ref.listen` APENAS dentro das
/// telas de captura (e nunca com `ref.read` solto num provider global), para a
/// câmera ser encerrada ao sair delas.
final cameraSessionProvider = Provider.autoDispose<CameraSession>((ref) {
  final session = CameraPluginSession();
  ref.onDispose(() => unawaited(session.encerrar()));
  return session;
});

/// Seletor de galeria real (`image_picker`; photo picker no Android 13+).
/// Testes fazem override com `FakeGalleryPicker`.
final galleryPickerProvider = Provider<GalleryPicker>(
  (ref) => ImagePickerGallery(),
);
