import 'dart:typed_data';

/// Bytes mínimos que passam na validação local de foto (AC-18): começam com a
/// assinatura JPEG. [marca] diferencia fotos entre si nas asserções.
Uint8List jpegParaTestes([int marca = 0]) =>
    Uint8List.fromList(<int>[0xFF, 0xD8, 0xFF, 0xE0, marca]);

/// Idem, com a assinatura PNG de 8 bytes.
Uint8List pngMagicParaTestes([int marca = 0]) => Uint8List.fromList(<int>[
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  marca,
]);

/// JPEG válido (pelos magic bytes) com [tamanho] bytes no total.
Uint8List jpegComTamanhoParaTestes(int tamanho) {
  final bytes = Uint8List(tamanho);
  bytes[0] = 0xFF;
  bytes[1] = 0xD8;
  bytes[2] = 0xFF;
  return bytes;
}
