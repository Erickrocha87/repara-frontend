/// Named route paths for the app.
///
/// Leaf module: it has no imports so both the router and the pages can depend
/// on it without creating an `app_router` <-> page import cycle.
abstract final class AppRoutes {
  /// Map — entry screen.
  static const String map = '/';

  /// Entry screen ("Entrar"), shown first on a cold start (T18). Outside the
  /// bottom nav shell.
  static const String entrar = '/entrar';

  /// "Pedir localização" (m12): logo depois de Entrar, em tela cheia, sem a
  /// bottom nav. No máximo uma vez por execução.
  static const String localizacao = '/localizacao';

  /// "Meus protocolos" tab.
  static const String protocolos = '/protocolos';

  /// "Conta" tab.
  static const String conta = '/conta';

  /// Protocol detail (full screen, no bottom nav); `:codigo` is the protocol
  /// code. Use [protocolo] to build a concrete location.
  static const String protocoloPattern = '/protocolos/:codigo';

  /// Location of the protocol detail for [codigo].
  static String protocolo(String codigo) =>
      '$protocolos/${Uri.encodeComponent(codigo)}';

  /// New report flow — step 1 of 3 (capture).
  static const String reportCapture = '/report/capture';

  /// New report flow — step 2 of 3 (details).
  static const String reportDetails = '/report/details';

  /// Pin adjustment, opened from the details step ("Ajustar pino").
  static const String reportAdjustPin = '/report/adjust-pin';

  /// New report flow — step 3 of 3 (possible duplicates).
  static const String reportSimilar = '/report/similar';

  /// New report flow — success screen.
  static const String reportSuccess = '/report/success';

  /// Developer-only design-system gallery (registered in debug builds only).
  static const String designSystem = '/dev/design-system';
}
