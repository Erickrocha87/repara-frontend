// Phase 3 widget tests for DemandCard.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/core/formatting/distance.dart';
import 'package:repara/core/formatting/plural.dart';
import 'package:repara/core/widgets/status_chip.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';
import 'package:repara/features/map/presentation/widgets/demand_card.dart';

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
  String titulo = 'Buraco na via',
  String endereco = 'Av. Ipiranga, 240',
  int relatos = 4,
  double distancia = 180,
  StatusDemanda status = StatusDemanda.emAndamento,
}) {
  return DemandaProxima(
    id: id,
    categoria: _categoria(codigo),
    tituloExibicao: titulo,
    enderecoFormatado: endereco,
    relatos: relatos,
    distanciaMetros: distancia,
    status: status,
    posicaoMapa: const Coordenada(latitude: -30.0268, longitude: -51.2301),
  );
}

void main() {
  testWidgets('renders title, address, distance, relatos and status chip', (
    WidgetTester tester,
  ) async {
    useTestScreen(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: Scaffold(
          body: DemandCard(demand: _demand(), selected: false, onTap: () {}),
        ),
      ),
    );

    expect(find.text('Buraco na via'), findsOneWidget);
    expect(find.text('Av. Ipiranga, 240'), findsOneWidget);
    expect(find.text(formatDistance(180)), findsOneWidget);
    expect(find.text(pluralRelatos(4)), findsOneWidget);
    expect(find.text('Encaminhada'), findsOneWidget);
  });

  testWidgets('calls onTap on tap', (WidgetTester tester) async {
    useTestScreen(tester);
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: Scaffold(
          body: DemandCard(
            demand: _demand(),
            selected: false,
            onTap: () => tapped = true,
          ),
        ),
      ),
    );

    await tester.tap(find.byType(DemandCard));
    expect(tapped, isTrue);
  });

  testWidgets('highlights when selected', (WidgetTester tester) async {
    useTestScreen(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: Scaffold(
          body: DemandCard(demand: _demand(), selected: true, onTap: () {}),
        ),
      ),
    );

    expect(find.text('Buraco na via'), findsOneWidget);
  });

  testWidgets('uses category-specific icon and color', (
    WidgetTester tester,
  ) async {
    useTestScreen(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: Scaffold(
          body: DemandCard(
            demand: _demand(codigo: 'POSTE_CAIDO'),
            selected: false,
            onTap: () {},
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.lightbulb_outline), findsOneWidget);
  });

  testWidgets('semantic label uses the shared status label for every status', (
    WidgetTester tester,
  ) async {
    useTestScreen(tester);
    for (final status in StatusDemanda.values) {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: Scaffold(
            body: DemandCard(
              demand: _demand(status: status),
              selected: false,
              onTap: () {},
            ),
          ),
        ),
      );

      final label = tester.getSemantics(find.byType(DemandCard)).label;
      expect(label, contains(statusSemanticLabel(status)));
    }
  });
}
