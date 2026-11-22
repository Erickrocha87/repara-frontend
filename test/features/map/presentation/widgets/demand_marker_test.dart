import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/features/map/domain/agrupamento.dart';
import 'package:repara/features/map/presentation/widgets/category_icon.dart';
import 'package:repara/features/map/presentation/widgets/cluster_marker.dart';
import 'package:repara/features/map/presentation/widgets/demand_marker.dart';
import 'package:repara/features/map/presentation/widgets/user_location_puck.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  double textScale = 1,
  bool disableAnimations = false,
}) {
  return tester.pumpWidget(
    MaterialApp(
      builder: (context, app) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: disableAnimations,
        ),
        child: app!,
      ),
      home: Scaffold(body: Center(child: child)),
    ),
  );
}

Offset _bottomCenter(WidgetTester tester, Finder finder) {
  final rect = tester.getRect(finder);
  return Offset(rect.center.dx, rect.bottom);
}

DemandMarker _marker({
  int relatos = 3,
  bool selected = false,
  VoidCallback? onTap,
  String codigo = 'BURACO',
}) => DemandMarker(
  codigoCategoria: codigo,
  nomeCategoria: 'Buraco na Via',
  relatos: relatos,
  selected: selected,
  onTap: onTap ?? () {},
);

void main() {
  group('DemandMarker', () {
    testWidgets('box is 56x48 and matches the grouping box width', (
      tester,
    ) async {
      await _pump(tester, _marker());
      final size = tester.getSize(find.byType(DemandMarker));
      expect(size, DemandMarker.boxSize);
      expect(size.height, greaterThanOrEqualTo(ReparaSizes.minTouchTarget));
      const config = ConfigAgrupamento();
      expect(DemandMarker.visualSize.width, config.pinLargura);
      expect(DemandMarker.visualSize.height, config.pinAltura);
      expect(DemandMarker.markerAlignment, Alignment.topCenter);
    });

    testWidgets('tip is at the bottom center of the box (error <= 1 px)', (
      tester,
    ) async {
      await _pump(tester, _marker());
      final box = tester.getBottomLeft(find.byType(DemandMarker));
      final tipBox = _bottomCenter(
        tester,
        find.byKey(const ValueKey('demand-marker-tip')),
      );
      final boxCenter = _bottomCenter(tester, find.byType(DemandMarker));
      expect(box.dy, tipBox.dy);
      expect((tipBox.dx - boxCenter.dx).abs(), lessThanOrEqualTo(1));
      expect((tipBox.dy - boxCenter.dy).abs(), lessThanOrEqualTo(1));
    });

    testWidgets('selected scale keeps the tip fixed', (tester) async {
      await _pump(tester, _marker(selected: true), disableAnimations: true);
      await tester.pump();
      final tip = _bottomCenter(
        tester,
        find.byKey(const ValueKey('demand-marker-tip')),
      );
      final box = _bottomCenter(tester, find.byType(DemandMarker));
      expect((tip.dx - box.dx).abs(), lessThanOrEqualTo(1));
      expect((tip.dy - box.dy).abs(), lessThanOrEqualTo(1));
    });

    testWidgets('capsule has a 28 dp circle in the category color', (
      tester,
    ) async {
      await _pump(tester, _marker());
      final circle = find.byKey(const ValueKey('demand-marker-circle'));
      expect(tester.getSize(circle), const Size(28, 28));
      final deco =
          tester.widget<Container>(circle).decoration! as BoxDecoration;
      expect(deco.color, categoriaEstilo('BURACO').fg);
      final capsule = tester.widget<Container>(
        find.byKey(const ValueKey('demand-marker-capsule')),
      );
      expect(
        (capsule.decoration! as BoxDecoration).color,
        ReparaColors.onBrand,
      );
    });

    testWidgets('shows the count only when relatos > 1', (tester) async {
      await _pump(tester, _marker(relatos: 7));
      expect(find.text('7'), findsOneWidget);
      await _pump(tester, _marker(relatos: 1));
      expect(find.text('1'), findsNothing);
    });

    testWidgets('semantics use plural and singular, with Demonstração', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _marker(relatos: 3));
      expect(
        find.bySemanticsLabel('Buraco na Via, 3 relatos; Demonstração'),
        findsOneWidget,
      );
      await _pump(tester, _marker(relatos: 1));
      expect(
        find.bySemanticsLabel('Buraco na Via, 1 relato; Demonstração'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('selected state: scale 1.18, category fill and white ring', (
      tester,
    ) async {
      await _pump(tester, _marker(selected: true));
      final scale = tester.widget<AnimatedScale>(find.byType(AnimatedScale));
      expect(scale.scale, DemandMarker.selectedScale);
      expect(DemandMarker.selectedScale, 1.18);
      final capsule = tester.widget<Container>(
        find.byKey(const ValueKey('demand-marker-capsule')),
      );
      final deco = capsule.decoration! as BoxDecoration;
      expect(deco.color, categoriaEstilo('BURACO').fg);
      expect(deco.border!.top.color, ReparaColors.onBrand);
    });

    testWidgets('unselected state: scale 1 and no ring', (tester) async {
      await _pump(tester, _marker());
      final scale = tester.widget<AnimatedScale>(find.byType(AnimatedScale));
      expect(scale.scale, 1);
      final capsule = tester.widget<Container>(
        find.byKey(const ValueKey('demand-marker-capsule')),
      );
      expect((capsule.decoration! as BoxDecoration).border, isNull);
    });

    testWidgets('disableAnimations removes the scale animation', (
      tester,
    ) async {
      await _pump(tester, _marker(), disableAnimations: true);
      final scale = tester.widget<AnimatedScale>(find.byType(AnimatedScale));
      expect(scale.duration, Duration.zero);
    });

    testWidgets('animates when animations are enabled', (tester) async {
      await _pump(tester, _marker());
      final scale = tester.widget<AnimatedScale>(find.byType(AnimatedScale));
      expect(scale.duration, greaterThan(Duration.zero));
    });

    for (final scale in [1.3, 2.0]) {
      testWidgets('no overflow at text scale $scale with a 3-digit count', (
        tester,
      ) async {
        await _pump(tester, _marker(relatos: 128), textScale: scale);
        expect(tester.takeException(), isNull);
        final capsule = tester.getSize(
          find.byKey(const ValueKey('demand-marker-capsule')),
        );
        expect(capsule.width, lessThanOrEqualTo(56));
        expect(capsule.height, 36);
      });
    }

    testWidgets('tap calls onTap, also in the top padding area', (
      tester,
    ) async {
      var taps = 0;
      await _pump(tester, _marker(onTap: () => taps++));
      await tester.tap(find.byType(DemandMarker));
      expect(taps, 1);
      final topLeft = tester.getTopLeft(find.byType(DemandMarker));
      await tester.tapAt(topLeft + const Offset(28, 1));
      expect(taps, 2);
    });
  });

  group('ClusterMarker', () {
    testWidgets('uses 38 dp up to 9 items and 44 dp from 10', (tester) async {
      Finder circle() => find.byKey(const ValueKey('cluster-marker-circle'));
      await _pump(tester, ClusterMarker(count: 9, onTap: () {}));
      expect(tester.getSize(circle()), const Size(38, 38));
      await _pump(tester, ClusterMarker(count: 10, onTap: () {}));
      expect(tester.getSize(circle()), const Size(44, 44));
    });

    test('size tokens match the grouping config diameters', () {
      const config = ConfigAgrupamento();
      expect(ReparaSizes.clusterSize, config.clusterDiametro);
      expect(ReparaSizes.clusterSizeSmall, config.clusterDiametroCompacto);
    });

    testWidgets('touch target is at least 48 dp for both sizes', (
      tester,
    ) async {
      for (final n in [2, 9, 10, 50]) {
        await _pump(tester, ClusterMarker(count: n, onTap: () {}));
        final size = tester.getSize(find.byType(ClusterMarker));
        expect(size.width, greaterThanOrEqualTo(48));
        expect(size.height, greaterThanOrEqualTo(48));
        expect(ClusterMarker.boxSizeFor(n), size);
      }
    });

    testWidgets('ink circle with white count', (tester) async {
      await _pump(tester, ClusterMarker(count: 12, onTap: () {}));
      final deco =
          tester
                  .widget<Container>(
                    find.byKey(const ValueKey('cluster-marker-circle')),
                  )
                  .decoration!
              as BoxDecoration;
      expect(deco.color, ReparaColors.ink);
      expect(deco.shape, BoxShape.circle);
      final text = tester.widget<Text>(find.text('12'));
      expect(text.style!.color, Colors.white);
    });

    testWidgets('semantics announce count and action', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, ClusterMarker(count: 5, onTap: () {}));
      expect(
        find.bySemanticsLabel('5 demandas nesta região. Aproximar'),
        findsOneWidget,
      );
      handle.dispose();
    });

    for (final scale in [1.3, 2.0]) {
      testWidgets('no overflow at text scale $scale', (tester) async {
        await _pump(
          tester,
          ClusterMarker(count: 999, onTap: () {}),
          textScale: scale,
        );
        expect(tester.takeException(), isNull);
        expect(
          tester.getSize(find.byKey(const ValueKey('cluster-marker-circle'))),
          const Size(44, 44),
        );
      });
    }

    testWidgets('tap calls onTap', (tester) async {
      var taps = 0;
      await _pump(tester, ClusterMarker(count: 4, onTap: () => taps++));
      await tester.tap(find.byType(ClusterMarker));
      expect(taps, 1);
    });
  });

  group('UserLocationPuck', () {
    testWidgets('draws blue dot, white ring and halo', (tester) async {
      await _pump(tester, const UserLocationPuck());
      BoxDecoration deco(String key) =>
          tester.widget<Container>(find.byKey(ValueKey(key))).decoration!
              as BoxDecoration;
      expect(deco('user-puck-dot').color, const Color(0xFF2563EB));
      expect(deco('user-puck-ring').color, Colors.white);
      expect(deco('user-puck-halo').color, ReparaColors.mapUserDotHalo);
      expect(
        tester.getSize(find.byType(UserLocationPuck)),
        const Size.square(UserLocationPuck.haloDiameter),
      );
    });

    testWidgets('semantics are generic and carry no coordinate', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, const UserLocationPuck());
      expect(find.bySemanticsLabel('Sua localização'), findsOneWidget);
      final node = tester.getSemantics(
        find.bySemanticsLabel('Sua localização'),
      );
      expect(node.label, 'Sua localização');
      expect(node.label, isNot(matches(RegExp(r'\d'))));
      expect(
        const UserLocationPuck().toString(),
        isNot(matches(RegExp(r'\d\.\d'))),
      );
      handle.dispose();
    });
  });
}
