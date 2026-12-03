import 'dart:async';

import 'package:repara/features/report/data/location_service.dart';

/// [LocationService] controlável pelo teste via [emitir].
class FakeLocationService implements LocationService {
  /// [inicial], se dado, é emitido logo depois de [LocationAdquirindo] em cada
  /// [observar] (um aparelho com a localização já disponível, por exemplo).
  FakeLocationService({this.inicial});

  final LocationState? inicial;

  final StreamController<LocationState> _controller =
      StreamController<LocationState>.broadcast();

  /// Quantas vezes [abrirConfiguracoes] foi chamado.
  int aberturasDeConfiguracoes = 0;

  /// Permissão devolvida por [permissao] e, sem [permissaoAposPedido], também
  /// por [pedirPermissao].
  PermissaoLocalizacao permissaoAtual = PermissaoLocalizacao.concedida;

  /// Permissão devolvida por [pedirPermissao] quando difere de [permissaoAtual]
  /// (ex.: o usuário aceita o diálogo). `null` mantém [permissaoAtual].
  PermissaoLocalizacao? permissaoAposPedido;

  /// Quantas vezes [permissao] foi chamado.
  int consultasDePermissao = 0;

  /// Quantas vezes [pedirPermissao] foi chamado (diálogo do sistema).
  int pedidosDePermissao = 0;

  /// Emite [estado] para quem estiver ouvindo [observar].
  void emitir(LocationState estado) => _controller.add(estado);

  Future<void> fechar() => _controller.close();

  /// Se alguma assinatura de [observar] está ativa agora.
  bool get temOuvinte => _controller.hasListener;

  /// O argumento `pedirPermissao` de cada chamada a [observar], em ordem.
  final List<bool> pedidosDePermissaoRecebidos = <bool>[];

  /// Quantas assinaturas de [observar] estão vivas agora (começaram e ainda não
  /// foram canceladas nem terminaram).
  int get ouvintesAtivos => _ouvintesAtivos;
  int _ouvintesAtivos = 0;

  @override
  Stream<LocationState> observar({bool pedirPermissao = true}) {
    // `StreamController` (e não `async*`): `onCancel` roda na hora do cancel, e
    // o contador de assinaturas vivas fica exato.
    late final StreamController<LocationState> saida;
    StreamSubscription<LocationState>? interna;
    saida = StreamController<LocationState>(
      onListen: () {
        pedidosDePermissaoRecebidos.add(pedirPermissao);
        _ouvintesAtivos++;
        saida.add(const LocationAdquirindo());
        final pronto = inicial;
        if (pronto != null) saida.add(pronto);
        interna = _controller.stream.listen(
          saida.add,
          onError: saida.addError,
          onDone: saida.close,
        );
      },
      onCancel: () {
        _ouvintesAtivos--;
        return interna?.cancel();
      },
    );
    return saida.stream;
  }

  @override
  Future<PermissaoLocalizacao> permissao() async {
    consultasDePermissao++;
    return permissaoAtual;
  }

  @override
  Future<PermissaoLocalizacao> pedirPermissao() async {
    pedidosDePermissao++;
    permissaoAtual = permissaoAposPedido ?? permissaoAtual;
    return permissaoAtual;
  }

  @override
  Future<void> abrirConfiguracoes() async {
    aberturasDeConfiguracoes++;
  }
}
