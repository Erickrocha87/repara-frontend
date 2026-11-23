import 'dart:math';

/// Gera um UUID v4 (RFC 4122) em minúsculas.
///
/// Usa `Random.secure()` por padrão: o `installationId` equivale a uma
/// credencial e a chave de idempotência não pode ser previsível. [random] só é
/// injetável para testes.
String gerarUuidV4([Random? random]) {
  final fonte = random ?? Random.secure();
  final bytes = List<int>.generate(16, (_) => fonte.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40; // versão 4
  bytes[8] = (bytes[8] & 0x3f) | 0x80; // variante 10xx
  final hex = [for (final b in bytes) b.toRadixString(16).padLeft(2, '0')];
  return '${hex.sublist(0, 4).join()}-${hex.sublist(4, 6).join()}-'
      '${hex.sublist(6, 8).join()}-${hex.sublist(8, 10).join()}-'
      '${hex.sublist(10, 16).join()}';
}
