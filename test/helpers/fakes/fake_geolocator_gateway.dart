import 'dart:async';

import 'package:repara/features/report/data/geolocator_gateway.dart';

/// [GeolocatorGateway] controlável, que conta o uso do "plugin".
class FakeGeolocatorGateway implements GeolocatorGateway {
  bool ligado = true;
  PermissaoLocalizacao permissao = PermissaoLocalizacao.concedida;

  /// Permissão resultante de [pedirPermissao]; `null` mantém [permissao].
  PermissaoLocalizacao? permissaoAposPedido;

  /// Se não nulo, [pedirPermissao] lança este erro.
  Object? erroNoPedido;

  /// Se não nulo, [posicoes] lança este erro ao ser chamado (plugin sem
  /// suporte, ex.: web).
  Object? erroAoCriarStream;

  int pedidosDePermissao = 0;
  int verificacoesDePermissao = 0;
  int escutas = 0;
  int cancelamentos = 0;
  int aberturasDoApp = 0;
  int aberturasDeLocalizacao = 0;

  final List<StreamController<PosicaoBruta>> _controllers =
      <StreamController<PosicaoBruta>>[];

  /// Emite uma posição na leitura mais recente.
  void emitir(PosicaoBruta posicao) => _controllers.last.add(posicao);

  /// Emite um erro na leitura mais recente.
  void emitirErro(Object erro) => _controllers.last.addError(erro);

  @override
  Future<bool> servicoLigado() async => ligado;

  @override
  Future<PermissaoLocalizacao> verificarPermissao() async {
    verificacoesDePermissao++;
    return permissao;
  }

  @override
  Future<PermissaoLocalizacao> pedirPermissao() async {
    pedidosDePermissao++;
    final erro = erroNoPedido;
    if (erro != null) {
      throw erro;
    }
    permissao = permissaoAposPedido ?? permissao;
    return permissao;
  }

  @override
  Stream<PosicaoBruta> posicoes() {
    final erro = erroAoCriarStream;
    if (erro != null) {
      throw erro;
    }
    late final StreamController<PosicaoBruta> controller;
    controller = StreamController<PosicaoBruta>(
      onListen: () => escutas++,
      onCancel: () => cancelamentos++,
    );
    _controllers.add(controller);
    return controller.stream;
  }

  @override
  Future<void> abrirConfiguracoesDoApp() async => aberturasDoApp++;

  @override
  Future<void> abrirConfiguracoesDeLocalizacao() async =>
      aberturasDeLocalizacao++;
}
