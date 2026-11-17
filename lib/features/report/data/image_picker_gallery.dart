import 'dart:typed_data';

import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/report/data/gallery_picker.dart';
import 'package:repara/features/report/data/image_picker_gateway.dart';

/// [GalleryPicker] real, sobre `image_picker` (via [ImagePickerGateway]).
///
/// Lê os bytes e apaga a cópia temporária em seguida, mesmo em erro. Erros do
/// plugin viram [ReparaFailure.capturaFalhou], sem expor a mensagem crua.
class ImagePickerGallery implements GalleryPicker {
  ImagePickerGallery({ImagePickerGateway? gateway})
    : _gateway = gateway ?? PluginImagePickerGateway();

  final ImagePickerGateway _gateway;

  @override
  Future<Uint8List?> escolher() async {
    try {
      final foto = await _gateway.escolherDaGaleria();
      if (foto == null) {
        return null;
      }
      return await foto.consumir();
    } on Object {
      // Inclui `Error` (ex.: `UnsupportedError` na web): nunca vaza texto cru.
      throw const ReparaFailure.capturaFalhou(
        message: 'Não foi possível abrir a galeria. Tente novamente.',
      );
    }
  }
}
