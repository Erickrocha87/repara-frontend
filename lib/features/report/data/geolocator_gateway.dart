import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

/// Resultado da checagem/pedido de permissão de localização.
enum PermissaoLocalizacao { negada, negadaPermanente, concedida }

/// Falhas do plugin de localização, já traduzidas.
enum FalhaLocalizacao { servicoDesligado, permissaoNegada, indisponivel }

/// Erro tipado do gateway de localização (sem detalhes do plugin).
final class LocalizacaoGatewayException implements Exception {
  const LocalizacaoGatewayException(this.falha);

  final FalhaLocalizacao falha;

  @override
  String toString() => 'LocalizacaoGatewayException($falha)';
}

/// Leitura de posição. Dado pessoal: sem `toString` com valores.
final class PosicaoBruta {
  const PosicaoBruta({
    required this.latitude,
    required this.longitude,
    required this.precisaoMetros,
  });

  final double latitude;
  final double longitude;
  final double precisaoMetros;

  @override
  String toString() => 'PosicaoBruta(<omitida>)';
}

/// Fronteira fina com o plugin `geolocator`, para isolá-lo nos testes.
abstract interface class GeolocatorGateway {
  Future<bool> servicoLigado();

  Future<PermissaoLocalizacao> verificarPermissao();

  /// Pede a permissão "durante o uso" (nunca "sempre").
  Future<PermissaoLocalizacao> pedirPermissao();

  /// Stream de posições com precisão alta. Erros do plugin chegam como
  /// [LocalizacaoGatewayException]. Cancelar a assinatura encerra a leitura.
  Stream<PosicaoBruta> posicoes();

  Future<void> abrirConfiguracoesDoApp();

  Future<void> abrirConfiguracoesDeLocalizacao();
}

/// Implementação real, sobre `Geolocator`.
final class PluginGeolocatorGateway implements GeolocatorGateway {
  const PluginGeolocatorGateway();

  /// Distância mínima, em metros, entre duas posições emitidas: evita um
  /// fluxo contínuo de leituras (bateria e processamento) para quem está
  /// parado.
  static const int filtroDeDistanciaMetros = 10;

  /// Configuração da leitura: precisão alta e **nenhuma** configuração
  /// específica de plataforma. Em particular, sem `foregroundNotificationConfig`
  /// (ADR-002): a leitura só acontece com o app em primeiro plano.
  @visibleForTesting
  static LocationSettings configuracaoDePosicao() => const LocationSettings(
    accuracy: LocationAccuracy.high,
    distanceFilter: filtroDeDistanciaMetros,
  );

  @override
  Future<bool> servicoLigado() => Geolocator.isLocationServiceEnabled();

  @override
  Future<PermissaoLocalizacao> verificarPermissao() async {
    try {
      return traduzirPermissao(await Geolocator.checkPermission());
    } on Object catch (erro) {
      // Como em `pedirPermissao`: o erro do plugin não vaza.
      throw traduzirErroDeLocalizacao(erro);
    }
  }

  @override
  Future<PermissaoLocalizacao> pedirPermissao() async {
    try {
      return traduzirPermissao(await Geolocator.requestPermission());
    } on Object catch (erro) {
      // `Object`: inclui `Error` (ex.: `UnsupportedError` na web).
      throw traduzirErroDeLocalizacao(erro);
    }
  }

  @override
  Stream<PosicaoBruta> posicoes() {
    return Geolocator.getPositionStream(
          locationSettings: configuracaoDePosicao(),
        )
        .map(
          (posicao) => PosicaoBruta(
            latitude: posicao.latitude,
            longitude: posicao.longitude,
            precisaoMetros: posicao.accuracy,
          ),
        )
        .transform(
          StreamTransformer<PosicaoBruta, PosicaoBruta>.fromHandlers(
            handleError: (erro, _, sink) =>
                sink.addError(traduzirErroDeLocalizacao(erro)),
          ),
        );
  }

  @override
  Future<void> abrirConfiguracoesDoApp() async {
    try {
      await Geolocator.openAppSettings();
    } on Object {
      // Melhor esforço (ex.: sem suporte na plataforma): a tela segue igual.
    }
  }

  @override
  Future<void> abrirConfiguracoesDeLocalizacao() async {
    try {
      await Geolocator.openLocationSettings();
    } on Object {
      // Melhor esforço, como em `abrirConfiguracoesDoApp`.
    }
  }

  /// Traduz [LocationPermission] do plugin.
  @visibleForTesting
  static PermissaoLocalizacao traduzirPermissao(LocationPermission permissao) {
    switch (permissao) {
      case LocationPermission.whileInUse:
      case LocationPermission.always:
        return PermissaoLocalizacao.concedida;
      case LocationPermission.deniedForever:
        return PermissaoLocalizacao.negadaPermanente;
      case LocationPermission.denied:
      case LocationPermission.unableToDetermine:
        return PermissaoLocalizacao.negada;
    }
  }

  /// Traduz exceções do plugin; o texto original é descartado.
  @visibleForTesting
  static LocalizacaoGatewayException traduzirErroDeLocalizacao(Object erro) {
    if (erro is LocalizacaoGatewayException) {
      return erro;
    }
    if (erro is LocationServiceDisabledException) {
      return const LocalizacaoGatewayException(
        FalhaLocalizacao.servicoDesligado,
      );
    }
    if (erro is PermissionDeniedException) {
      return const LocalizacaoGatewayException(
        FalhaLocalizacao.permissaoNegada,
      );
    }
    return const LocalizacaoGatewayException(FalhaLocalizacao.indisponivel);
  }
}
