import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

/// Id do app usado no User-Agent dos tiles (política de tiles da OSMF).
///
/// RISCO (Q8, aceito para o protótipo): `com.example.repara` é um id
/// provisório e identifica mal o app perante o servidor de tiles. Trocar junto
/// com o `applicationId` antes de qualquer distribuição.
const String kMapUserAgentPackageName = 'com.example.repara';

/// Template dos tiles padrão do OpenStreetMap: só para desenvolvimento e
/// demonstração (ADR-005). Sem `{s}` (a OSMF desaconselha subdomínios) e sempre
/// HTTPS.
const String kOsmTileUrlTemplate =
    'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

/// Atribuição exigida pela licença dos dados do OpenStreetMap (AC-5).
const String kOsmAttribution = '© OpenStreetMap contributors';

/// Fonte única dos tiles do mapa: template, identificação do app, atribuição,
/// limites de zoom e o [TileProvider] (ADR-005).
///
/// É o ÚNICO ponto que cria o [TileLayer] ([criarTileLayer]).
///
/// Privacidade: cada pedido z/x/y revela ao provedor a área vista e o IP. Erros
/// de tile nunca vão ao log: a fonte real usa `silenceExceptions` e o
/// `errorTileCallback` daqui só avisa a UI, sem registrar nada.
///
/// Limite conhecido do `flutter_map` 8.3.2: `TileLayer` chama
/// `debugPrint(error.toString())` ANTES do `errorTileCallback`, sem opção para
/// desligar. Por isso a fonte real silencia as exceções de rede (o erro nem
/// chega ao `TileLayer`); consequência: com `silenceExceptions` o
/// `errorTileCallback` não dispara para falhas de rede reais. O aviso real vem
/// do cliente HTTP embrulhado ([_ClienteDeTiles]), ligado ao mesmo
/// `onTileFailure` (ADR-005).
@immutable
class MapTileSource {
  const MapTileSource({
    required this.urlTemplate,
    required this.userAgentPackageName,
    required this.attribution,
    required this.criarTileProvider,
    this.minZoom = 4,
    this.maxZoom = 19,
    this.maxNativeZoom = 19,
    this.tileDisplay = const TileDisplay.fadeIn(),
  });

  /// Tiles padrão do OpenStreetMap (só demonstração, ADR-005).
  ///
  /// Os tiles ficam só em memória: o cache em disco do `flutter_map` está
  /// desligado (`DisabledMapCachingProvider`), porque tiles em disco revelam as
  /// áreas visitadas e o ADR-002 exige regra de `allowBackup` antes de persistir
  /// qualquer coisa.
  static const MapTileSource openStreetMap = MapTileSource(
    urlTemplate: kOsmTileUrlTemplate,
    userAgentPackageName: kMapUserAgentPackageName,
    attribution: kOsmAttribution,
    criarTileProvider: _criarProvedorDeRede,
  );

  /// Mesma fonte do OpenStreetMap, mas com [httpClient] injetado (testes sem
  /// rede). O cliente passado não é fechado pela fonte.
  factory MapTileSource.openStreetMapComCliente(http.Client httpClient) {
    return MapTileSource(
      urlTemplate: kOsmTileUrlTemplate,
      userAgentPackageName: kMapUserAgentPackageName,
      attribution: kOsmAttribution,
      criarTileProvider: (onTileFailure) => _ProvedorDeTilesDeRede(
        onTileFailure: onTileFailure,
        httpClient: httpClient,
      ),
    );
  }

  /// Template com `{z}`, `{x}` e `{y}`; sempre `https://` e sem `{s}`.
  final String urlTemplate;

  /// Vira o cabeçalho `User-Agent: flutter_map (<id>)` dos pedidos de tile.
  final String userAgentPackageName;

  /// Texto da atribuição, sempre visível sobre o mapa (AC-5).
  final String attribution;

  /// Zoom mínimo e máximo do mapa (AC-2); usados nas `MapOptions` (T6).
  final double minZoom;
  final double maxZoom;

  /// Maior zoom que o servidor entrega; acima disso os tiles são ampliados.
  final int maxNativeZoom;

  /// Como os tiles aparecem (fade-in no real, instantâneo nos testes).
  final TileDisplay tileDisplay;

  /// Cria um [TileProvider] novo. O `TileLayer` chama `dispose` no provedor ao
  /// ser desmontado, então cada camada precisa do seu. O argumento é o aviso de
  /// falha de tile: o provedor real o dispara nas falhas de rede, que o
  /// `errorTileCallback` não vê por causa do `silenceExceptions`.
  final TileProvider Function(VoidCallback onTileFailure) criarTileProvider;

  /// Cria o [TileLayer] do mapa. [onTileFailure] avisa que um tile falhou
  /// (aviso "Mapa indisponível sem internet", T6). Nada é registrado em log.
  /// Com a fonte real avisa no máximo uma vez até um tile carregar com sucesso
  /// (debounce em [_ClienteDeTiles]).
  ///
  /// Cada chamada cria um provedor de tiles novo, com um `http.Client` próprio
  /// (fechado quando o `TileLayer` é desmontado). A T6 deve criar a camada uma
  /// vez, num `State` (ex.: `initState`), e nunca dentro de `build`, para não
  /// abrir um cliente a cada reconstrução.
  TileLayer criarTileLayer({required VoidCallback onTileFailure}) {
    return TileLayer(
      urlTemplate: urlTemplate,
      userAgentPackageName: userAgentPackageName,
      maxNativeZoom: maxNativeZoom,
      tileProvider: criarTileProvider(onTileFailure),
      tileDisplay: tileDisplay,
      errorTileCallback: (tile, error, stackTrace) => onTileFailure(),
    );
  }
}

TileProvider _criarProvedorDeRede(VoidCallback onTileFailure) =>
    _ProvedorDeTilesDeRede(onTileFailure: onTileFailure);

/// [NetworkTileProvider] com cache em disco desligado, exceções silenciadas e
/// um cliente HTTP próprio ([_ClienteDeTiles]) que avisa as falhas reais.
///
/// Sem RetryClient (o padrão do flutter_map): cada tile falho é tentado uma vez
/// e o mapa não insiste na rede. O cabeçalho `User-Agent` continua vindo do
/// `TileLayer` (`provider.headers`), aplicado a cada pedido pelo flutter_map
/// qualquer que seja o cliente.
class _ProvedorDeTilesDeRede extends NetworkTileProvider {
  _ProvedorDeTilesDeRede({
    required VoidCallback onTileFailure,
    http.Client? httpClient,
  }) : this._(
         _ClienteDeTiles(
           httpClient ?? http.Client(),
           onTileFailure,
           fechaOInterno: httpClient == null,
         ),
       );

  _ProvedorDeTilesDeRede._(_ClienteDeTiles cliente)
    : _cliente = cliente,
      super(
        httpClient: cliente,
        cachingProvider: const DisabledMapCachingProvider(),
        silenceExceptions: true,
      );

  final _ClienteDeTiles _cliente;

  @override
  Future<void> dispose() async {
    // O flutter_map só fecha clientes que ele mesmo criou.
    _cliente.close();
    await super.dispose();
  }
}

/// Cria o cliente HTTP dos tiles (aviso de falhas, erros sem URL) sobre
/// [interno]. Só para testes do ciclo de vida do cliente; o app usa
/// [MapTileSource].
@visibleForTesting
http.Client criarClienteDeTilesParaTeste(
  http.Client interno,
  VoidCallback onTileFailure, {
  required bool fechaOInterno,
}) => _ClienteDeTiles(interno, onTileFailure, fechaOInterno: fechaOInterno);

/// Cliente HTTP dos tiles: repassa tudo ao cliente interno e avisa
/// [onTileFailure] quando um pedido falha de verdade (exceção de rede ou status
/// HTTP >= 400). Com `silenceExceptions` o flutter_map engole o erro e o
/// `errorTileCallback` nunca dispara; é aqui que o aviso "sem internet" nasce.
///
/// Debounce: avisa no máximo uma vez até um pedido bem-sucedido reiniciar o
/// ciclo, para não notificar centenas de vezes (um mapa pede dezenas de tiles).
///
/// Nunca registra nada em log. O erro relançado não carrega a URL (o
/// `ClientException` original a traria).
class _ClienteDeTiles extends http.BaseClient {
  _ClienteDeTiles(
    this._interno,
    this._onTileFailure, {
    required this.fechaOInterno,
  });

  final http.Client _interno;
  final VoidCallback _onTileFailure;
  final bool fechaOInterno;
  bool _avisou = false;
  bool _fechado = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final http.StreamedResponse resposta;
    try {
      resposta = await _interno.send(request);
    } on http.RequestAbortedException {
      // Cancelamento planejado (tile fora da tela): não é falha de rede.
      rethrow;
    } on Object catch (_, stackTrace) {
      if (!_encerradoPeloApp) _registrarFalha();
      // Mesma mensagem sem URL: o original (ClientException/SocketException)
      // pode incluir a URL do tile.
      Error.throwWithStackTrace(
        http.ClientException(_encerradoPeloApp ? 'closed' : 'falha'),
        stackTrace,
      );
    }
    if (resposta.statusCode >= 400) {
      _registrarFalha();
    } else {
      _avisou = false;
    }
    return resposta;
  }

  /// Cliente fechado pelo app: acontece ao desmontar o mapa. Só a flag
  /// [_fechado] decide (e `RequestAbortedException` em [send]); o texto do erro
  /// não conta, para que falhas reais de rede ainda avisem.
  bool get _encerradoPeloApp => _fechado;

  void _registrarFalha() {
    if (_fechado || _avisou) return;
    _avisou = true;
    _onTileFailure();
  }

  @override
  void close() {
    _fechado = true;
    if (fechaOInterno) _interno.close();
  }
}

/// Fonte dos tiles do mapa. Testes sobrescrevem com um fake (AC-20).
final Provider<MapTileSource> mapTileSourceProvider = Provider<MapTileSource>(
  (ref) => MapTileSource.openStreetMap,
);
