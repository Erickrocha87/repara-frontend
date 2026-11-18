// Phase 3 widget tests for MapMarker.
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/core/formatting/plural.dart';
import 'package:repara/core/widgets/status_chip.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';
import 'package:repara/features/map/presentation/widgets/category_icon.dart';
import 'package:repara/features/map/presentation/widgets/map_marker.dart';

import '../../../../helpers/test_screen.dart';

Categoria _categoria(String codigo) => switch (codigo) {
  'BURACO' => const Categoria(
    id: 1,
    codigo: 'BURACO',
    nome: 'Buraco na Via',
    raioMatchingMetros: 50,
  ),
  'ESGOTO' => const Categoria(
    id: 2,
    codigo: 'ESGOTO',
    nome: 'Esgoto a Céu Aberto',
    raioMatchingMetros: 100,
  ),
  'DEJETO' => const Categoria(
    id: 3,
    codigo: 'DEJETO',
    nome: 'Dejeto Animal',
    raioMatchingMetros: 80,
  ),
  'POSTE_CAIDO' => const Categoria(
    id: 4,
    codigo: 'POSTE_CAIDO',
    nome: 'Poste sem Iluminação',
    raioMatchingMetros: 30,
  ),
  _ => const Categoria(
    id: 9,
    codigo: 'OUTRO',
    nome: 'Outro',
    raioMatchingMetros: 50,
  ),
};

DemandaProxima _demand({
  String id = 'd-001',
  String codigo = 'BURACO',
  int relatos = 4,
  StatusDemanda status = StatusDemanda.emAndamento,
}) {
  return DemandaProxima(
    id: id,
    categoria: _categoria(codigo),
    tituloExibicao: 'Buraco na via',
    enderecoFormatado: 'Av. Ipiranga, 240',
    relatos: relatos,
    distanciaMetros: 180,
    status: status,
    posicaoMapa: const Coordenada(latitude: -30.0268, longitude: -51.2301),
  );
}

/// Posição do canto superior esquerdo do marcador na tela de teste, como a
/// `MapPage` faz com um `Positioned` num `Stack`.
const _markerTopLeft = Offset(100, 200);

Future<void> _pumpMarker(
  WidgetTester tester, {
  DemandaProxima? demand,
  bool selected = false,
  VoidCallback? onTap,
}) {
  useTestScreen(tester);
  return tester.pumpWidget(
    MaterialApp(
      theme: ThemeData.light(),
      home: Scaffold(
        body: Stack(
          children: [
            Positioned(
              left: _markerTopLeft.dx,
              top: _markerTopLeft.dy,
              child: MapMarker(
                demand: demand ?? _demand(),
                selected: selected,
                onTap: onTap ?? () {},
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Finder get _body => find.byKey(const ValueKey('map-marker-body'));

void main() {
  testWidgets('renders marker, badge and semantics', (
    WidgetTester tester,
  ) async {
    await _pumpMarker(tester);

    final decoration =
        tester.widget<Container>(_body).decoration as BoxDecoration;
    expect(decoration.color, ReparaColors.markerBuraco);

    // Badge com contagem de relatos.
    expect(find.text('4'), findsOneWidget);

    // Semântica anuncia título, relatos e status.
    final semantics = tester.getSemantics(find.byType(MapMarker));
    expect(semantics.label, contains('Buraco na via'));
    expect(semantics.label, contains(pluralRelatos(4)));
    expect(semantics.label, contains('Encaminhada'));
  });

  testWidgets('badge count is not repeated in the semantic label', (
    WidgetTester tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pumpMarker(tester, demand: _demand(relatos: 4));

    // O número aparece uma única vez (em "4 relatos"), não também pelo badge.
    final label = tester.getSemantics(find.byType(MapMarker)).label;
    expect(
      label,
      'Buraco na via, ${pluralRelatos(4)}, Encaminhada; Demonstração',
    );
    expect('4'.allMatches(label), hasLength(1));
    handle.dispose();
  });

  testWidgets('changes color and icon by category', (
    WidgetTester tester,
  ) async {
    for (final entry in <String, Color>{
      'BURACO': ReparaColors.markerBuraco,
      'ESGOTO': ReparaColors.markerEsgoto,
      'DEJETO': ReparaColors.markerDejeto,
      'POSTE_CAIDO': ReparaColors.markerPoste,
    }.entries) {
      await _pumpMarker(tester, demand: _demand(codigo: entry.key));

      final decoration =
          tester.widget<Container>(_body).decoration as BoxDecoration;
      expect(decoration.color, entry.value);

      final icon = tester.widget<Icon>(
        find.descendant(of: _body, matching: find.byType(Icon)),
      );
      expect(icon.icon, categoriaIcon(entry.key));
    }
  });

  testWidgets('category icons differ between categories', (
    WidgetTester tester,
  ) async {
    final icons = {
      for (final codigo in ['BURACO', 'ESGOTO', 'DEJETO', 'POSTE_CAIDO'])
        categoriaIcon(codigo),
    };
    expect(icons, hasLength(4));
  });

  testWidgets('semantic label uses the shared status label for every status', (
    WidgetTester tester,
  ) async {
    for (final status in StatusDemanda.values) {
      await _pumpMarker(tester, demand: _demand(status: status));

      final label = tester.getSemantics(find.byType(MapMarker)).label;
      expect(label, contains(statusSemanticLabel(status)));
    }
  });

  testWidgets('touch target is at least 48x48', (WidgetTester tester) async {
    await _pumpMarker(tester);

    final size = tester.getSize(find.byType(MapMarker));
    expect(size.width, greaterThanOrEqualTo(ReparaSizes.minTouchTarget));
    expect(size.height, greaterThanOrEqualTo(ReparaSizes.minTouchTarget));
  });

  testWidgets('drawing stays inside the touch target box', (
    WidgetTester tester,
  ) async {
    await _pumpMarker(tester);

    final box = tester.getRect(find.byType(MapMarker));
    expect(box.topLeft, _markerTopLeft);

    final body = tester.getRect(_body);
    final badge = tester.getRect(
      find.ancestor(of: find.text('4'), matching: find.byType(Container)).first,
    );
    final tip = tester.getRect(
      find
          .descendant(
            of: find.byType(MapMarker),
            matching: find.byType(Transform),
          )
          .first,
    );

    for (final drawn in [body, badge, tip]) {
      expect(
        box.contains(drawn.topLeft) && box.contains(drawn.bottomRight),
        isTrue,
        reason: 'desenho $drawn saiu do box $box',
      );
    }
    // Ponta do pino: base central do box.
    expect(box.bottomCenter.dx, closeTo(body.center.dx, 0.01));
  });

  testWidgets('tapping the visible center of the pin calls onTap', (
    WidgetTester tester,
  ) async {
    var taps = 0;
    await _pumpMarker(tester, onTap: () => taps++);

    await tester.tapAt(tester.getCenter(_body));
    expect(taps, 1);
  });

  testWidgets('tapping just above the base of the pin calls onTap', (
    WidgetTester tester,
  ) async {
    var taps = 0;
    await _pumpMarker(tester, onTap: () => taps++);

    final box = tester.getRect(find.byType(MapMarker));
    await tester.tapAt(box.bottomCenter - const Offset(0, 2));
    expect(taps, 1);
  });

  testWidgets('tapping outside the box does not call onTap', (
    WidgetTester tester,
  ) async {
    var taps = 0;
    await _pumpMarker(tester, onTap: () => taps++);

    final box = tester.getRect(find.byType(MapMarker));
    await tester.tapAt(box.topLeft - const Offset(10, 10));
    await tester.tapAt(box.bottomCenter + const Offset(0, 10));
    expect(taps, 0);
  });

  testWidgets('selected marker exposes selected semantics', (
    WidgetTester tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pumpMarker(tester, selected: true);

    final semantics = tester.getSemantics(find.byType(MapMarker));
    expect(semantics.flagsCollection.isSelected, Tristate.isTrue);
    handle.dispose();
  });
}
