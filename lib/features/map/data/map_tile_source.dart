import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:repara/core/config/app_config.dart';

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

/// Template dos tiles raster do MapTiler, estilo "Streets v2" (T14; trocado de
/// Pastel por decisão do usuário em 2026-11-19).
///
/// `256` é o tamanho lógico do tile (forma documentada em
/// docs.maptiler.com/cloud/api/maps/); `{r}` vira `@2x` só em telas densas;
/// `{key}` é preenchido por [MapTileSource.criarTileLayer] com a chave privada.
/// O template NÃO contém a chave e pode ser impresso.
const String kMapTilerTileUrlTemplate =
    'https://api.maptiler.com/maps/streets-v2/256/{z}/{x}/{y}{r}.png'
    '?key={key}';

/// Atribuição de texto exigida pelo MapTiler (docs.maptiler.com, guia de
/// atribuição): `© MapTiler` e `© OpenStreetMap contributors`, ambos com link.
const String kMapTilerAttribution = '© MapTiler © OpenStreetMap contributors';

/// Destinos dos links da atribuição do MapTiler. Ainda sem toque: o app não tem
/// pacote para abrir links (pendência registrada em docs/DEPENDENCIES.md).
const String kMapTilerCopyrightUrl = 'https://www.maptiler.com/copyright/';
const String kOsmCopyrightUrl = 'https://www.openstreetmap.org/copyright';

/// Id de app dos pedidos ao MapTiler (mesmo risco do Q8: provisório).
const String kMapTilerUserAgentPackageName = kMapUserAgentPackageName;

/// Densidade mínima (pixels por pixel lógico) para pedir tiles @2x.
const double kLimiarRetina = 2.0;

/// Fonte única dos tiles do mapa: template, identificação do app, atribuição,
/// limites de zoom e o [TileProvider] (ADR-005).
///
/// É o ÚNICO ponto que cria o [TileLayer] ([criarTileLayer]) e o único que
/// conhece a chave do provedor (T14): ela fica num campo privado, fora do
/// [urlTemplate], de [toString] e de qualquer mensagem de erro.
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
    this.retina = false,
    this.tileFilter,
    this.panBuffer = 0,
    this.keepBuffer = 2,
    this._chave,
  });

  /// Tiles raster do MapTiler (Streets v2), com [chave] da conta.
  ///
  /// Sem filtro de cor, com @2x em telas densas ([retina]), sem pré-carga
  /// (`panBuffer` 0) e sem cache em disco. [httpClient] só para testes; o
  /// cliente passado não é fechado pela fonte. A chave NUNCA aparece em
  /// [toString], nos logs, nas exceções nem no aviso de falha.
  factory MapTileSource.maptiler(String chave, {http.Client? httpClient}) {
    return MapTileSource(
      urlTemplate: kMapTilerTileUrlTemplate,
      userAgentPackageName: kMapTilerUserAgentPackageName,
      attribution: kMapTilerAttribution,
      chave: chave,
      retina: true,
      criarTileProvider: httpClient == null
          ? _criarProvedorDeRede
          : (onTileFailure) => _ProvedorDeTilesDeRede(
              onTileFailure: onTileFailure,
              httpClient: httpClient,
            ),
    );
  }

  /// Fonte para a [chave] opcional de `MAP_TILE_KEY`: MapTiler quando há chave
  /// (não vazia), senão o OpenStreetMap de demonstração.
  factory MapTileSource.paraChave(String? chave) =>
      chave == null || chave.isEmpty
      ? openStreetMap
      : MapTileSource.maptiler(chave);

  final String? _chave;

  /// Se tiles @2x devem ser pedidos nesta densidade de tela: só quando a fonte
  /// serve @2x ([retina]) e [pixelRatio] chega a [kLimiarRetina]. Telas de baixa
  /// densidade ficam em 1x (menos dados e sem retina simulada).
  bool usaRetinaEm(double pixelRatio) => retina && pixelRatio >= kLimiarRetina;

  @override
  String toString() => 'MapTileSource($attribution)';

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
    tileFilter: kFiltroTilesOsm,
  );

  /// Mesma fonte do OpenStreetMap, mas com [httpClient] injetado (testes sem
  /// rede). O cliente passado não é fechado pela fonte.
  factory MapTileSource.openStreetMapComCliente(http.Client httpClient) {
    return MapTileSource(
      urlTemplate: kOsmTileUrlTemplate,
      userAgentPackageName: kMapUserAgentPackageName,
      attribution: kOsmAttribution,
      tileFilter: kFiltroTilesOsm,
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

  /// Tiles @2x do servidor. Só funciona com `{r}` no [urlTemplate]: sem ele o
  /// `flutter_map` SIMULARIA retina (4 pedidos por tile, zoom máximo -1), o que
  /// o ADR-005 não permite. Por isso o OSM fica em `false`; o MapTiler usa
  /// `true` e [usaRetinaEm] decide pela densidade da tela.
  final bool retina;

  /// Filtro de cor aplicado a cada tile por `tileBuilder`, sem alterar o pedido
  /// (a imagem baixada é a mesma). `null` = tiles sem filtro.
  final ColorFilter? tileFilter;

  /// Tiles pré-carregados além da tela ao arrastar: 0 = nenhum pedido extra
  /// (ADR-005, uso leve do servidor da OSMF).
  final int panBuffer;

  /// Tiles já carregados mantidos em memória além da tela (não gera pedidos).
  final int keepBuffer;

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
  ///
  /// [reduzirAnimacoes] (ex.: `MediaQuery.disableAnimationsOf`) troca o fade-in
  /// por exibição instantânea. O `TileLayer` não lê o contexto sozinho, então
  /// quem cria a camada decide (T9).
  ///
  /// [pixelRatio] (ex.: `MediaQuery.devicePixelRatioOf`) escolhe 1x ou @2x
  /// ([usaRetinaEm]); o padrão 1,0 nunca pede @2x.
  TileLayer criarTileLayer({
    required VoidCallback onTileFailure,
    bool reduzirAnimacoes = false,
    double pixelRatio = 1.0,
  }) {
    final filtro = tileFilter;
    final chave = _chave;
    return TileLayer(
      urlTemplate: urlTemplate,
      additionalOptions: chave == null
          ? const <String, String>{}
          : <String, String>{'key': Uri.encodeQueryComponent(chave)},
      userAgentPackageName: userAgentPackageName,
      maxNativeZoom: maxNativeZoom,
      tileProvider: criarTileProvider(onTileFailure),
      tileDisplay: reduzirAnimacoes
          ? const TileDisplay.instantaneous()
          : tileDisplay,
      retinaMode: usaRetinaEm(pixelRatio),
      panBuffer: panBuffer,
      keepBuffer: keepBuffer,
      tileBuilder: filtro == null
          ? null
          : (context, tileWidget, tile) =>
                ColorFiltered(colorFilter: filtro, child: tileWidget),
      errorTileCallback: (tile, error, stackTrace) => onTileFailure(),
    );
  }
}

/// Dessaturação leve (cerca de 80% da cor) dos tiles do OSM demo: acalma o mapa
/// para os pins e o texto se destacarem. Matriz de saturação padrão com
/// pesos de luminância Rec. 709.
const ColorFilter kFiltroTilesOsm = ColorFilter.matrix(<double>[
  0.8 * 0.2126 + 0.2, 0.8 * 0.7152, 0.8 * 0.0722, 0, 0, //
  0.8 * 0.2126, 0.8 * 0.7152 + 0.2, 0.8 * 0.0722, 0, 0, //
  0.8 * 0.2126, 0.8 * 0.7152, 0.8 * 0.0722 + 0.2, 0, 0, //
  0, 0, 0, 1, 0, //
]);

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
        // `silenceExceptions` true e `fallbackUrl` nulo (no `TileLayer`) DEVEM
        // continuar assim: o `NetworkImageLoadException` do flutter_map leva a
        // URL do tile (com a chave) e o `TileLayer` o imprime com `debugPrint`.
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
/// [onTileFailure] quando um pedido falha de verdade (exceção de rede, status
/// HTTP >= 400 ou qualquer redirecionamento 3xx, que nunca é seguido). Com `silenceExceptions` o flutter_map engole o erro e o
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
    // Nunca seguir redirecionamentos: a URL do tile carrega a chave e não pode
    // ser reenviada a outro host. Qualquer 3xx vira falha (abaixo).
    if (!request.finalized) request.followRedirects = false;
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
    if (resposta.statusCode >= 300) {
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

/// Fonte dos tiles do mapa: MapTiler quando `--dart-define=MAP_TILE_KEY` está
/// definido, senão o OSM de demonstração (AC-17). Testes sobrescrevem com um
/// fake (AC-20).
final Provider<MapTileSource> mapTileSourceProvider = Provider<MapTileSource>(
  (ref) => MapTileSource.paraChave(AppConfig.fromEnvironment().mapTileKey),
);
