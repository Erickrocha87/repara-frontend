import 'dart:async';

import 'package:repara/features/report/data/location_service.dart';

/// [LocationService] controlável pelo teste via [emitir].
class FakeLocationService implements LocationService {
  final StreamController<LocationState> _controller =
      StreamController<LocationState>.broadcast();

  /// Quantas vezes [abrirConfiguracoes] foi chamado.
  int aberturasDeConfiguracoes = 0;

  /// Emite [estado] para quem estiver ouvindo [observar].
  void emitir(LocationState estado) => _controller.add(estado);

  Future<void> fechar() => _controller.close();

  @override
  Stream<LocationState> observar() async* {
    yield const LocationAdquirindo();
    yield* _controller.stream;
  }

  @override
  Future<void> abrirConfiguracoes() async {
    aberturasDeConfiguracoes++;
  }
}
