import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:flutter_map/flutter_map.dart';

import 'package:repara/features/map/data/map_tile_source.dart';

/// PNG 1x1 válido, em memória.
final Uint8List pngUmPixelParaTestes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

/// [TileProvider] sem rede: todo tile é um PNG 1x1 em memória.
class FakeTileProvider extends TileProvider {
  /// Quantos tiles foram pedidos.
  int pedidos = 0;

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    pedidos++;
    return MemoryImage(pngUmPixelParaTestes);
  }
}

/// Erro genérico dos tiles que falham, sem URL (como o do provedor real
/// silenciado).
class FalhaDeTileSimulada implements Exception {
  const FalhaDeTileSimulada();

  @override
  String toString() => 'Falha de tile simulada';
}

/// [ImageProvider] cuja carga sempre falha com [FalhaDeTileSimulada].
class _ImagemQueFalha extends ImageProvider<_ImagemQueFalha> {
  const _ImagemQueFalha();

  @override
  Future<_ImagemQueFalha> obtainKey(ImageConfiguration configuration) =>
      Future<_ImagemQueFalha>.value(this);

  @override
  ImageStreamCompleter loadImage(
    _ImagemQueFalha key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(
    Future<ImageInfo>.error(const FalhaDeTileSimulada()),
  );
}

/// [TileProvider] sem rede cujos tiles sempre falham, de forma silenciosa (sem
/// URL na mensagem).
class FakeFailingTileProvider extends TileProvider {
  /// Quantos tiles foram pedidos.
  int pedidos = 0;

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    pedidos++;
    return const _ImagemQueFalha();
  }
}

/// [MapTileSource] para os testes: mesmo template e atribuição da real, tiles
/// instantâneos e sem HTTP.
MapTileSource fakeTileSource({TileProvider Function()? criarTileProvider}) {
  return MapTileSource(
    urlTemplate: kOsmTileUrlTemplate,
    userAgentPackageName: kMapUserAgentPackageName,
    attribution: kOsmAttribution,
    criarTileProvider: (_) => (criarTileProvider ?? FakeTileProvider.new)(),
    tileDisplay: const TileDisplay.instantaneous(),
  );
}

/// Fonte de teste cujos tiles sempre falham.
MapTileSource fakeFailingTileSource() =>
    fakeTileSource(criarTileProvider: FakeFailingTileProvider.new);
