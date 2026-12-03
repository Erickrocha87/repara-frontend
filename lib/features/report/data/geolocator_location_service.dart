import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/report/data/geolocator_gateway.dart';
import 'package:repara/features/report/data/location_service.dart';

/// [LocationService] real, sobre `geolocator` (via [GeolocatorGateway]).
///
/// Só "durante o uso" (nunca background): a leitura é cancelada quando o app
/// vai para `inactive`/`paused` e refeita, com nova checagem de permissão e de
/// serviço, ao voltar para `resumed`. Coordenadas e precisão nunca são logadas.
class GeolocatorLocationService implements LocationService {
  GeolocatorLocationService({
    this._gateway = const PluginGeolocatorGateway(),
    this.timeoutPrimeiraLeitura = const Duration(seconds: 20),
  });

  final GeolocatorGateway _gateway;

  /// Tempo máximo até a primeira posição; depois dele: [LocationIndisponivel].
  final Duration timeoutPrimeiraLeitura;

  /// O último estado emitido foi "serviço desligado", para
  /// [abrirConfiguracoes] escolher a tela certa. Guarda só o booleano: nunca
  /// a última coordenada (dado pessoal).
  bool _servicoDesligado = false;

  @override
  Stream<LocationState> observar({bool pedirPermissao = true}) {
    final sessao = _SessaoDeLocalizacao(
      gateway: _gateway,
      pedirPermissao: pedirPermissao,
      timeoutPrimeiraLeitura: timeoutPrimeiraLeitura,
      aoEmitir: (estado) =>
          _servicoDesligado = estado is LocationServicoDesligado,
    );
    return sessao.stream;
  }

  @override
  Future<PermissaoLocalizacao> permissao() => _gateway.verificarPermissao();

  @override
  Future<PermissaoLocalizacao> pedirPermissao() => _gateway.pedirPermissao();

  @override
  Future<void> abrirConfiguracoes() {
    if (_servicoDesligado) {
      return _gateway.abrirConfiguracoesDeLocalizacao();
    }
    return _gateway.abrirConfiguracoesDoApp();
  }
}

/// Uma assinatura de [GeolocatorLocationService.observar].
class _SessaoDeLocalizacao {
  _SessaoDeLocalizacao({
    required this.gateway,
    required this.pedirPermissao,
    required this.timeoutPrimeiraLeitura,
    required this.aoEmitir,
  }) {
    _controller = StreamController<LocationState>(
      onListen: _aoOuvir,
      onCancel: _aoCancelar,
    );
  }

  final GeolocatorGateway gateway;

  /// `false`: nunca chama `pedirPermissao` (só checa), como no `resumed`.
  final bool pedirPermissao;
  final Duration timeoutPrimeiraLeitura;
  final void Function(LocationState) aoEmitir;

  late final StreamController<LocationState> _controller;
  Stream<LocationState> get stream => _controller.stream;

  AppLifecycleListener? _ciclo;
  StreamSubscription<PosicaoBruta>? _posicoes;
  Timer? _timeout;

  /// Invalida passos assíncronos de uma tentativa já substituída/encerrada.
  int _geracao = 0;
  bool _encerrada = false;

  /// Há uma checagem/pedido de permissão em andamento. O diálogo de permissão
  /// do SO faz o app passar por `inactive` e `resumed`; sem esta guarda, esses
  /// eventos reiniciariam o fluxo e reabririam o diálogo em loop.
  bool _iniciando = false;
  bool _primeiroPlano = true;

  void _aoOuvir() {
    // O estado pode ter ficado velho (o app pode estar em segundo plano ao
    // assinar): relê do binding. Sem estado (null) vale primeiro plano.
    final atual = WidgetsBinding.instance.lifecycleState;
    _primeiroPlano =
        atual != AppLifecycleState.inactive &&
        atual != AppLifecycleState.hidden &&
        atual != AppLifecycleState.paused;
    _ciclo = AppLifecycleListener(onStateChange: _aoMudarCicloDeVida);
    unawaited(_iniciar(podePedir: pedirPermissao));
  }

  Future<void> _aoCancelar() async {
    _encerrada = true;
    _geracao++;
    _ciclo?.dispose();
    _ciclo = null;
    await _pararLeitura();
  }

  void _aoMudarCicloDeVida(AppLifecycleState estado) {
    switch (estado) {
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        _primeiroPlano = false;
        // Sem leitura em segundo plano: encerra o stream do plugin. Uma
        // checagem em andamento termina sozinha e não passa a ouvir (ver
        // `_iniciar`).
        if (!_iniciando) {
          _geracao++;
          unawaited(_pararLeitura());
        }
      case AppLifecycleState.resumed:
        _primeiroPlano = true;
        // Ao voltar (ex.: das configurações) refaz a checagem, sem pedir a
        // permissão de novo para não reabrir o diálogo em loop.
        if (_posicoes == null && !_iniciando && !_encerrada) {
          unawaited(_iniciar(podePedir: false));
        }
      case AppLifecycleState.detached:
        break;
    }
  }

  void _emitir(LocationState estado) {
    if (_encerrada || _controller.isClosed) {
      return;
    }
    aoEmitir(estado);
    _controller.add(estado);
  }

  Future<void> _pararLeitura() async {
    _timeout?.cancel();
    _timeout = null;
    final cancelamento = _posicoes?.cancel();
    _posicoes = null;
    await cancelamento;
  }

  Future<void> _iniciar({bool podePedir = true}) async {
    _iniciando = true;
    try {
      await _checarEOuvir(podePedir: podePedir);
    } finally {
      _iniciando = false;
    }
  }

  Future<void> _checarEOuvir({required bool podePedir}) async {
    final geracao = ++_geracao;
    bool vigente() => !_encerrada && geracao == _geracao;

    await _pararLeitura();
    if (!vigente()) {
      return;
    }
    _emitir(const LocationAdquirindo());

    try {
      if (!await gateway.servicoLigado()) {
        if (vigente()) {
          _emitir(const LocationServicoDesligado());
        }
        return;
      }
      var permissao = await gateway.verificarPermissao();
      if (!vigente()) {
        return;
      }
      if (permissao == PermissaoLocalizacao.negada && podePedir) {
        permissao = await gateway.pedirPermissao();
        if (!vigente()) {
          return;
        }
      }
      switch (permissao) {
        case PermissaoLocalizacao.negada:
          _emitir(const LocationPermissaoNegada());
          return;
        case PermissaoLocalizacao.negadaPermanente:
          _emitir(const LocationPermissaoNegadaPermanente());
          return;
        case PermissaoLocalizacao.concedida:
          break;
      }
    } on LocalizacaoGatewayException catch (erro) {
      if (vigente()) {
        _emitir(_estadoDeFalha(erro.falha));
      }
      return;
    } on Object {
      // Erro inesperado do plugin (inclusive `Error`, ex.: `UnsupportedError`
      // na web): vira estado, sem repassar texto cru.
      if (vigente()) {
        _emitir(const LocationIndisponivel());
      }
      return;
    }

    if (!vigente() || !_primeiroPlano) {
      // Foi para segundo plano durante a checagem: retoma no `resumed`.
      return;
    }
    _escutarPosicoes(geracao);
  }

  void _escutarPosicoes(int geracao) {
    bool vigente() => !_encerrada && geracao == _geracao;

    // Estourar o prazo avisa "indisponível", mas MANTÉM a assinatura: se a
    // posição chegar depois, volta a "pronto". Para tentar de novo de verdade
    // o chamador cancela e assina `observar()` outra vez.
    _timeout = Timer(timeoutPrimeiraLeitura, () {
      _timeout = null;
      if (!vigente()) {
        return;
      }
      _emitir(const LocationIndisponivel());
    });

    final Stream<PosicaoBruta> fluxo;
    try {
      fluxo = gateway.posicoes();
    } on Object {
      // Plugin sem suporte (ex.: web) ou falha ao criar o stream.
      _timeout?.cancel();
      _timeout = null;
      _emitir(const LocationIndisponivel());
      return;
    }

    _posicoes = fluxo.listen(
      (posicao) {
        if (!vigente()) {
          return;
        }
        _timeout?.cancel();
        _timeout = null;
        _emitir(
          LocationPronto(
            coordenada: Coordenada(
              latitude: posicao.latitude,
              longitude: posicao.longitude,
            ),
            precisaoMetros: posicao.precisaoMetros.roundToDouble(),
          ),
        );
      },
      onError: (Object erro) {
        if (!vigente()) {
          return;
        }
        _geracao++;
        unawaited(_pararLeitura());
        _emitir(
          erro is LocalizacaoGatewayException
              ? _estadoDeFalha(erro.falha)
              : const LocationIndisponivel(),
        );
      },
    );
  }

  LocationState _estadoDeFalha(FalhaLocalizacao falha) {
    switch (falha) {
      case FalhaLocalizacao.servicoDesligado:
        return const LocationServicoDesligado();
      case FalhaLocalizacao.permissaoNegada:
        return const LocationPermissaoNegada();
      case FalhaLocalizacao.indisponivel:
        return const LocationIndisponivel();
    }
  }
}
