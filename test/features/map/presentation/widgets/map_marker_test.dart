// Phase 3 widget tests for MapMarker.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/core/formatting/plural.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';
import 'package:repara/features/map/presentation/widgets/map_marker.dart';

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
    posicaoMapa: Coordenada(latitude: -30.0268, longitude: -51.2301),
  );
}

void main() {
  testWidgets('renders marker, badge and semantics', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: Scaffold(
          body: MapMarker(
            demand: _demand(),
            position: const Offset(100, 200),
            selected: false,
            onTap: () {},
          ),
        ),
      ),
    );

    // Pin colorido da categoria.
    final coloredContainer = tester.widget<Container>(
      find
          .descendant(
            of: find.byType(MapMarker),
            matching: find.byType(Container),
          )
          .first,
    );
    final decoration = coloredContainer.decoration as BoxDecoration;
    expect(decoration.color, ReparaColors.markerBuraco);

    // Badge com contagem de relatos.
    expect(find.text('4'), findsOneWidget);

    // Semântica anuncia título, relatos e status.
    final semantics = tester.getSemantics(find.byType(MapMarker));
    expect(semantics.label, contains('Buraco na via'));
    expect(semantics.label, contains(pluralRelatos(4)));
    expect(semantics.label, contains('Encaminhada'));
  });

  testWidgets('changes color by category', (WidgetTester tester) async {
    for (final entry in <String, Color>{
      'BURACO': ReparaColors.markerBuraco,
      'ESGOTO': ReparaColors.markerEsgoto,
      'DEJETO': ReparaColors.markerDejeto,
      'POSTE_CAIDO': ReparaColors.markerPoste,
    }.entries) {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: Scaffold(
            body: MapMarker(
              demand: _demand(codigo: entry.key),
              position: const Offset(100, 200),
              selected: false,
              onTap: () {},
            ),
          ),
        ),
      );

      final container = tester.widget<Container>(
        find
            .descendant(
              of: find.byType(MapMarker),
              matching: find.byType(Container),
            )
            .first,
      );
      final decoration = container.decoration as BoxDecoration;
      expect(decoration.color, entry.value);
    }
  });

  testWidgets('semantic label includes status label for emAndamento', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: Scaffold(
          body: MapMarker(
            demand: _demand(status: StatusDemanda.emAndamento),
            position: const Offset(100, 200),
            selected: false,
            onTap: () {},
          ),
        ),
      ),
    );

    final semantics = tester.getSemantics(find.byType(MapMarker));
    expect(semantics.label, contains('Encaminhada'));
  });

  testWidgets('calls onTap on tap', (WidgetTester tester) async {
    var tapped = false;
    // Envolve o MapMarker em um GestureDetector externo com HitTestBehavior
    // opaque para garantir que o tap seja capturado mesmo que o Positioned
    // interno do MapMarker desloque o conteúdo visual.
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: Scaffold(
          body: GestureDetector(
            key: const ValueKey('map_marker_outer'),
            behavior: HitTestBehavior.opaque,
            onTap: () => tapped = true,
            child: MapMarker(
              demand: _demand(),
              position: Offset.zero,
              selected: false,
              onTap: () => tapped = true,
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('map_marker_outer')));
    expect(tapped, isTrue);
  });
}
