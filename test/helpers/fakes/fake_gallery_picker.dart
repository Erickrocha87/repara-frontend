import 'dart:typed_data';

import 'package:repara/features/report/data/gallery_picker.dart';

/// [GalleryPicker] fake: devolve [resultado] (`null` simula cancelamento).
class FakeGalleryPicker implements GalleryPicker {
  FakeGalleryPicker({this.resultado});

  Uint8List? resultado;

  int aberturas = 0;

  @override
  Future<Uint8List?> escolher() async {
    aberturas++;
    return resultado;
  }
}
