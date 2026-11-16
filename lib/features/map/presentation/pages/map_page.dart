import 'dart:math' show cos, pi;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:repara/app/router/app_routes.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/core/widgets/app_error_view.dart';
import 'package:repara/core/widgets/location_pill.dart';
import 'package:repara/core/widgets/primary_button.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/application/nearby_demands_state.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/map/domain/map_region.dart';
import 'package:repara/features/map/domain/mock_regions.dart';
import 'package:repara/features/map/presentation/widgets/location_picker_sheet.dart';
import 'package:repara/features/map/presentation/widgets/map_header.dart';
import 'package:repara/features/map/presentation/widgets/map_marker.dart';
import 'package:repara/features/map/presentation/widgets/nearby_demands_sheet.dart';
import 'package:repara/features/map/presentation/widgets/stylized_map.dart';

/// Tela 01 — Mapa (spec §8.1).
///
/// Exibe o mapa estilizado, pinos de demanda, cabeçalho com a marca,
/// seletor de região, CTA "Registrar" e bottom sheet com a lista de
/// demandas próximas. Consome os providers da Fase 2
/// (`nearbyDemandsControllerProvider`, `selectedRegionProvider`) e não faz
/// chamadas de repositório diretamente.
class MapPage extends ConsumerStatefulWidget {
  const MapPage({super.key});

  @override
  ConsumerState<MapPage> createState() => _MapPageState();
}

class _MapPageState extends ConsumerState<MapPage> {
  /// Se o bottom sheet está expandido (~85%) ou colapsado (~30%).
  bool _sheetExpanded = false;

  /// Fração da altura da tela ocupada pelo sheet (0.30 colapsado / 0.85
  /// expandido).
  double get _sheetFraction => _sheetExpanded ? 0.85 : 0.30;

  /// Fração da altura usada para posicionar o CTA acima do sheet.
  double get _ctaBottomFraction => _sheetFraction + 0.06;

  /// Computa a posição da ponta do pino na tela, projetando a coordenada da
  /// demanda em torno do centro da região com escala que cabe o raio da
  /// região na tela (com ~25% de padding).
  Offset _positionFor(DemandaProxima demand, Size size, MapRegion region) {
    final metersPerDegreeLat = 111320.0;
    final metersPerDegreeLng =
        111320.0 * cos(region.centro.latitude * pi / 180);

    final dx =
        (demand.posicaoMapa.longitude - region.centro.longitude) *
        metersPerDegreeLng;
    final dy =
        (demand.posicaoMapa.latitude - region.centro.latitude) *
        metersPerDegreeLat;

    final scale = size.shortestSide / (region.raioMetros * 2.5);

    return Offset(
      size.width / 2 + dx * scale,
      size.height / 2 - dy * scale, // inverte Y: tela cresce para baixo
    );
  }

  /// Abre o seletor de região em um bottom sheet modal.
  void _openRegionPicker(MapRegion region) {
    showModalBottomSheet<MapRegion>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => LocationPickerSheet(
        regions: mockRegions,
        selectedRegion: region,
        onRegionSelected: (selected) {
          ref.read(selectedRegionProvider.notifier).select(selected);
          ref.read(nearbyDemandsControllerProvider.notifier).reload();
          Navigator.of(context).pop();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final region = ref.watch(selectedRegionProvider);

    final asyncState = ref.watch(nearbyDemandsControllerProvider);
    final demands = switch (asyncState.value) {
      NearbyDemandsSuccess s => s.demands,
      _ => <DemandaProxima>[],
    };
    final selectedId = switch (asyncState.value) {
      NearbyDemandsSuccess s => s.selectedId,
      _ => null,
    };

    // Posições dos pinos, computadas uma vez por demanda.
    final markerPositions = <String, Offset>{};
    for (final demand in demands) {
      markerPositions[demand.id] = _positionFor(demand, size, region);
    }

    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            // Mapa estilizado (preenche a tela, atrás de tudo).
            const StylizedMapCanvas(),

            // Pinos das demandas (sobre o mapa).
            for (final demand in demands)
              Positioned(
                left:
                    markerPositions[demand.id]!.dx -
                    ReparaSizes.mapMarkerWidth / 2,
                top:
                    markerPositions[demand.id]!.dy -
                    ReparaSizes.mapMarkerHeight,
                child: MapMarker(
                  demand: demand,
                  position: markerPositions[demand.id]!,
                  selected: selectedId == demand.id,
                  onTap: () {
                    ref
                        .read(nearbyDemandsControllerProvider.notifier)
                        .selectDemanda(demand.id);
                    setState(() => _sheetExpanded = false);
                  },
                ),
              ),

            // Cabeçalho (topo).
            const Positioned(top: 0, left: 0, right: 0, child: MapHeader()),

            // Seletor de região (abaixo do cabeçalho).
            Positioned(
              top:
                  ReparaSpacing.xs +
                  ReparaSizes.iconTile +
                  ReparaSpacing.sm +
                  ReparaSpacing.xs,
              left: ReparaSpacing.md,
              right: ReparaSpacing.md,
              child: LocationPill(
                label: region.nome,
                onTrailingTap: () => _openRegionPicker(region),
              ),
            ),

            // Bottom sheet de demandas (fixado na parte inferior).
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: AnimatedContainer(
                duration: ReparaDurations.standard,
                height: size.height * _sheetFraction,
                child: Consumer(
                  builder: (context, ref, child) {
                    final state = ref.watch(nearbyDemandsControllerProvider);
                    if (state is AsyncError) {
                      return AppErrorView(
                        message: state.error.toString(),
                        onRetry: () => ref
                            .read(nearbyDemandsControllerProvider.notifier)
                            .reload(),
                        retryLabel: 'Tentar novamente',
                      );
                    }
                    return NearbyDemandsSheet(
                      isExpanded: _sheetExpanded,
                      onToggleExpanded: () =>
                          setState(() => _sheetExpanded = !_sheetExpanded),
                      onDemandTap: (demand) {
                        ref
                            .read(nearbyDemandsControllerProvider.notifier)
                            .selectDemanda(demand.id);
                        setState(() => _sheetExpanded = false);
                      },
                      onRetry: () {
                        ref
                            .read(nearbyDemandsControllerProvider.notifier)
                            .reload();
                      },
                    );
                  },
                ),
              ),
            ),

            // CTA "Registrar" (flutuante, acima do sheet).
            AnimatedPositioned(
              duration: ReparaDurations.standard,
              bottom: size.height * _ctaBottomFraction,
              right: ReparaSpacing.md,
              child: PrimaryButton(
                label: 'Registrar',
                icon: Icons.add,
                onPressed: () => context.go(AppRoutes.reportCapture),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
