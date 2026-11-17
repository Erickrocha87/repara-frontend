import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repara/features/report/application/report_draft_controller.dart';
import 'package:repara/features/report/application/report_draft_state.dart';
import 'package:repara/features/report/data/camera_session.dart';
import 'package:repara/features/report/data/gallery_picker.dart';
import 'package:repara/features/report/data/location_service.dart';

/// Rascunho da nova ocorrência (estado em memória, ver AC-15).
final reportDraftControllerProvider =
    NotifierProvider<ReportDraftController, ReportDraftState>(
      ReportDraftController.new,
    );

/// Serviço de localização.
///
/// Sem adaptador real até a T9: lê-lo antes disso lança [UnimplementedError]
/// (falha alta e clara, em vez de um falso "funcionando"). Nenhuma tela o lê
/// ainda; testes fazem override com `FakeLocationService`.
final locationServiceProvider = Provider<LocationService>((ref) {
  throw UnimplementedError(
    'Adaptador real de localização chega na T9; faça override do provider.',
  );
});

/// Sessão de câmera. Ver [locationServiceProvider] sobre o `UnimplementedError`.
///
/// Requisito para o adaptador real (T9): o provider é o dono da sessão, então
/// deve registrar `ref.onDispose(session.liberar)` ao criá-la (soltar a câmera
/// ao sair do fluxo) e descartar o `ValueNotifier` de `estado` (por exemplo, no
/// mesmo `onDispose`, depois de `liberar`). Sem isso a câmera fica retida e o
/// notifier vaza.
final cameraSessionProvider = Provider<CameraSession>((ref) {
  throw UnimplementedError(
    'Adaptador real de câmera chega na T9; faça override do provider.',
  );
});

/// Seletor de galeria. Ver [locationServiceProvider] sobre o
/// `UnimplementedError`.
final galleryPickerProvider = Provider<GalleryPicker>((ref) {
  throw UnimplementedError(
    'Adaptador real de galeria chega na T9; faça override do provider.',
  );
});
