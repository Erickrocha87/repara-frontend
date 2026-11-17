import 'dart:typed_data';

/// Seletor de imagem da galeria do sistema.
///
/// A implementação real chega na T9; testes usam `FakeGalleryPicker`.
abstract interface class GalleryPicker {
  /// Abre o seletor do sistema. Devolve os bytes da imagem escolhida, ou
  /// `null` se o usuário cancelar.
  Future<Uint8List?> escolher();
}
