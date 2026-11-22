import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/features/map/presentation/widgets/demand_marker.dart';

/// Pino de demanda desenhado pelo `ReparaMapView`: o `DemandMarker`, o id da
/// demanda (lido da chave `pino-<id>` do `Marker`) e o finder do widget.
typedef PinoNoMapa = ({String id, DemandMarker marker, Finder finder});

/// Todos os pinos isolados (e o selecionado) hoje no mapa. Clusters não entram.
List<PinoNoMapa> pinosNoMapa(WidgetTester tester, {bool skipOffstage = true}) {
  final pinos = <PinoNoMapa>[];
  final elementos = find
      .byType(DemandMarker, skipOffstage: skipOffstage)
      .evaluate();
  for (final elemento in elementos) {
    String? id;
    elemento.visitAncestorElements((ancestral) {
      final chave = ancestral.widget.key;
      if (chave is ValueKey<String> && chave.value.startsWith('pino-')) {
        id = chave.value.substring('pino-'.length);
        return false;
      }
      return true;
    });
    final achado = id;
    if (achado == null) continue;
    pinos.add((
      id: achado,
      marker: elemento.widget as DemandMarker,
      finder: find.byWidget(elemento.widget, skipOffstage: skipOffstage),
    ));
  }
  return pinos;
}

/// Finder do pino da demanda [id].
Finder pinoDaDemanda(String id, {bool skipOffstage = true}) => find.descendant(
  of: find.byKey(ValueKey('pino-$id'), skipOffstage: skipOffstage),
  matching: find.byType(DemandMarker, skipOffstage: skipOffstage),
  skipOffstage: skipOffstage,
);
