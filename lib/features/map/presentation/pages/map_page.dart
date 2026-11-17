import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:repara/app/router/app_routes.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/core/widgets/location_pill.dart';
import 'package:repara/core/widgets/primary_button.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/application/nearby_demands_state.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/map/domain/map_projection.dart';
import 'package:repara/features/map/domain/map_region.dart';
import 'package:repara/features/map/domain/mock_regions.dart';
import 'package:repara/features/map/presentation/widgets/location_picker_sheet.dart';
import 'package:repara/features/map/presentation/widgets/map_header.dart';
import 'package:repara/features/map/presentation/widgets/map_marker.dart';
import 'package:repara/features/map/presentation/widgets/nearby_demands_sheet.dart';
import 'package:repara/features/map/presentation/widgets/stylized_map.dart';
import 'package:repara/features/report/application/report_providers.dart';

/// Tela 01 — Mapa (spec §8.1).
///
/// Exibe o mapa estilizado, pinos de demanda, cabeçalho com a marca,
/// seletor de região, CTA "Registrar" e bottom sheet com a lista de
/// demandas próximas. Consome os providers da Fase 2
/// (`nearbyDemandsControllerProvider`, `selectedRegionProvider`) e não faz
/// chamadas de repositório diretamente.
///
/// Layout: o mapa e os pinos ocupam a área útil (descontados safe area e
/// [bottomInset]). Por cima dela, uma coluna empilha cabeçalho, seletor de
/// região e a faixa restante, onde ficam o CTA e o sheet — assim nenhum deles
/// depende de somas de alturas fixas e não se sobrepõem, qualquer que seja a
/// escala de texto.
class MapPage extends ConsumerStatefulWidget {
  const MapPage({super.key, this.bottomInset = 0});

  /// Altura de elementos fixos na base a descontar da área útil, além do que o
  /// pai já retirou. Dentro do shell a bottom nav NÃO entra aqui: o `Scaffold`
  /// do shell já a remove do corpo (altura e `MediaQuery`), então o valor
  /// padrão é 0 e descontar de novo subtrairia a nav duas vezes. O mapa, os
  /// pinos e o sheet terminam acima dela.
  final double bottomInset;

  /// Chave do CTA flutuante "Registrar".
  static const registerCtaKey = ValueKey('map-register-cta');

  @override
  ConsumerState<MapPage> createState() => _MapPageState();
}

class _MapPageState extends ConsumerState<MapPage> {
  /// Fração da área útil ocupada pelo sheet colapsado (piso em
  /// [ReparaSizes.sheetCollapsedMinHeight]).
  static const double _collapsedFraction = 0.30;

  /// Fração máxima da área útil ocupada pelo sheet expandido.
  static const double _expandedFraction = 0.85;

  /// Folga entre o CTA e o sheet / o seletor de região.
  static const double _ctaGap = ReparaSpacing.md;

  /// Se o bottom sheet está expandido ou colapsado.
  bool _sheetExpanded = false;

  /// Se o sheet foi expandido automaticamente (erro/vazio) e deve recolher
  /// quando os dados voltarem.
  bool _autoExpanded = false;

  /// Abre o seletor de região em um bottom sheet modal.
  ///
  /// Escolher uma região só atualiza `selectedRegionProvider`; o controller de
  /// demandas observa esse provider e recarrega sozinho.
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
          Navigator.of(context).pop();
        },
      ),
    );
  }

  /// Altura útil mínima do sheet expandido em erro/vazio: handle, "Ver menos",
  /// uma parte da mensagem e o botão de ação.
  static const double _roomyMinHeight = 320;

  /// Espaço que o CTA ocupa entre o seletor de região e o sheet.
  static const double _ctaRoom = ReparaSizes.primaryButtonHeight + 2 * _ctaGap;

  /// Altura do sheet colapsado e expandido, em função da área útil [area], da
  /// faixa [available] abaixo do seletor de região e da altura de conteúdo
  /// [contentMin] (handle, cabeçalho e primeiro card, ver
  /// `NearbyDemandsSheet.collapsedMinHeight`).
  ///
  /// Política de altura:
  /// - colapsado = o maior entre 30% da área útil e [contentMin], para mostrar
  ///   cabeçalho e o primeiro card inteiro;
  /// - o sheet nunca passa de `available` menos o espaço do CTA, que fica
  ///   sempre entre o seletor e o sheet, sem sobreposição;
  /// - quando o espaço é curto (celular pequeno, texto muito grande) o
  ///   colapsado vira um "peek": recua para deixar ao menos um alvo de toque
  ///   de crescimento, de modo que "Ver lista" sempre tenha efeito. O primeiro
  ///   card pode então ficar parcial até expandir;
  /// - expandido = até 85% da área útil, no máximo o teto acima;
  /// - erro/vazio com a faixa curta: o teto sobe até [_roomyMinHeight] (ou a
  ///   faixa toda), sobrepondo o espaço do CTA, que fica oculto enquanto não
  ///   couber acima do sheet. "Ver menos" devolve o mapa e o CTA.
  ({double collapsed, double expanded}) _sheetHeights({
    required double area,
    required double available,
    required double contentMin,
    required bool needsRoom,
  }) {
    final maxHeight = math.max(0.0, available - _ctaRoom);
    final peekCap = math.max(0.0, maxHeight - ReparaSizes.minTouchTarget);
    final collapsed = math.min(
      math.max(area * _collapsedFraction, contentMin),
      peekCap,
    );
    // Erro e vazio: se a faixa é curta demais para a mensagem e o botão, o
    // sheet ganha o espaço do CTA (até uma altura útil mínima), e o CTA some
    // enquanto não couber (ver [_ctaFits]).
    final expandedCap = needsRoom
        ? math.max(maxHeight, math.min(available, _roomyMinHeight))
        : maxHeight;
    final expanded = math.max(
      collapsed,
      math.min(area * _expandedFraction, expandedCap),
    );
    return (collapsed: collapsed, expanded: expanded);
  }

  /// Alterna o sheet por ação manual do usuário (handle ou "Ver lista").
  void _toggleSheet() {
    setState(() {
      _sheetExpanded = !_sheetExpanded;
      _autoExpanded = false;
    });
  }

  /// Abre a captura de um NOVO registro: descarta antes qualquer rascunho e
  /// resultado de envio velhos, para nada de um fluxo anterior (foto, local,
  /// protocolo) vazar para este. Só os dois "Registrar" do mapa chegam aqui;
  /// voltar entre as etapas do registro não passa por este ponto (AC-15).
  void _iniciarRegistro() {
    ref.read(reportDraftControllerProvider.notifier).descartar();
    ref.read(reportSubmissionControllerProvider.notifier).reiniciar();
    context.go(AppRoutes.reportCapture);
  }

  /// Seleciona [demand] (pino ou card) e recolhe o sheet para o mapa ficar à
  /// vista. Ação manual: a expansão automática deixa de valer.
  void _selectDemand(DemandaProxima demand) {
    ref.read(nearbyDemandsControllerProvider.notifier).selectDemanda(demand.id);
    setState(() {
      _sheetExpanded = false;
      _autoExpanded = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final region = ref.watch(selectedRegionProvider);

    // Erro e vazio precisam de espaço para a mensagem e o botão de ação: o
    // sheet expande sozinho nesses estados e recolhe ao voltar com dados.
    ref.listen(nearbyDemandsControllerProvider, (previous, next) {
      final nextState = next.isLoading ? null : next.value;
      final needsRoom =
          nextState is NearbyDemandsError || nextState is NearbyDemandsEmpty;
      if (needsRoom && !_sheetExpanded) {
        setState(() {
          _sheetExpanded = true;
          _autoExpanded = true;
        });
      } else if (_autoExpanded && nextState is NearbyDemandsSuccess) {
        setState(() {
          _sheetExpanded = false;
          _autoExpanded = false;
        });
      }
    });

    // Durante o carregamento não há pinos: as demandas antigas seriam
    // projetadas sobre a região nova.
    final asyncState = ref.watch(nearbyDemandsControllerProvider);
    final data = asyncState.isLoading ? null : asyncState.value;
    final demands = switch (data) {
      final NearbyDemandsSuccess s => s.demands,
      _ => const <DemandaProxima>[],
    };
    final needsRoom = data is NearbyDemandsError || data is NearbyDemandsEmpty;
    final selectedId = switch (data) {
      final NearbyDemandsSuccess s => s.selectedId,
      _ => null,
    };

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.only(bottom: widget.bottomInset),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final area = Size(constraints.maxWidth, constraints.maxHeight);

              return Stack(
                children: [
                  // Mapa estilizado (preenche a área útil, atrás de tudo).
                  StylizedMapCanvas(regionName: region.nome),

                  // Cabeçalho, seletor de região e faixa dos pinos, CTA e
                  // sheet, empilhados pelo próprio layout.
                  Column(
                    children: [
                      const MapHeader(),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          ReparaSpacing.md,
                          ReparaSpacing.sm,
                          ReparaSpacing.md,
                          0,
                        ),
                        child: LocationPill(
                          label: region.nome,
                          onTrailingTap: () => _openRegionPicker(region),
                        ),
                      ),
                      Expanded(
                        child: _buildOverlay(
                          areaHeight: area.height,
                          region: region,
                          demands: demands,
                          selectedId: selectedId,
                          needsRoom: needsRoom,
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// Pino posicionado: a ponta (base central) cai na coordenada projetada na
  /// [strip] (faixa visível do mapa, ver [_buildOverlay]).
  Widget _positionedMarker({
    required DemandaProxima demand,
    required MapRegion region,
    required Size strip,
    required bool selected,
  }) {
    // A ponta fica em [boxW/2, width - boxW/2] x [boxH, boxH + strip.height]
    // do overlay, então o box inteiro do pino fica dentro da faixa.
    final position = projectToMapArea(
      center: region.centro,
      point: demand.posicaoMapa,
      radiusMeters: region.raioMetros,
      width: strip.width,
      height: strip.height,
    );

    // left = (ponta x) - boxW/2 = position.x; top = (ponta y) - boxH =
    // position.y.
    return Positioned(
      left: position.x,
      top: position.y,
      child: MapMarker(
        demand: demand,
        selected: selected,
        onTap: () => _selectDemand(demand),
      ),
    );
  }

  /// Faixa abaixo do seletor: pinos, CTA flutuante acima do sheet e o sheet,
  /// fixado na base. [areaHeight] é a altura da área útil inteira.
  ///
  /// Decisão A-14: os pinos são projetados só na faixa visível do mapa, entre
  /// o seletor e o topo do sheet colapsado (descontado o espaço do CTA), e não
  /// na área inteira. Assim nenhum pino fica sob o sheet ou o CTA no estado
  /// colapsado e todos continuam alcançáveis ao toque. A faixa usa sempre a
  /// altura colapsada, para os pinos não se mexerem ao expandir o sheet.
  Widget _buildOverlay({
    required double areaHeight,
    required MapRegion region,
    required List<DemandaProxima> demands,
    required String? selectedId,
    required bool needsRoom,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final heights = _sheetHeights(
          area: areaHeight,
          available: constraints.maxHeight,
          contentMin: NearbyDemandsSheet.collapsedMinHeight(
            context,
            width: constraints.maxWidth,
          ),
          needsRoom: needsRoom,
        );
        final sheetHeight = _sheetExpanded
            ? heights.expanded
            : heights.collapsed;

        final boxSize = MapMarker.boxSize;
        final strip = Size(
          math.max(0.0, constraints.maxWidth - boxSize.width),
          math.max(
            0.0,
            constraints.maxHeight -
                heights.collapsed -
                _ctaRoom -
                boxSize.height,
          ),
        );

        return Stack(
          clipBehavior: Clip.none,
          children: [
            // Pinos das demandas, sobre o mapa e sob o sheet e o CTA.
            Positioned.fill(
              child: Stack(
                children: [
                  for (final demand in demands)
                    _positionedMarker(
                      demand: demand,
                      region: region,
                      strip: strip,
                      selected: selectedId == demand.id,
                    ),
                ],
              ),
            ),

            // Bottom sheet de demandas (fixado na parte inferior).
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: AnimatedContainer(
                duration: ReparaDurations.standard,
                height: sheetHeight,
                child: NearbyDemandsSheet(
                  onRegister: _iniciarRegistro,
                  isExpanded: _sheetExpanded,
                  onToggleExpanded: _toggleSheet,
                  onDemandTap: _selectDemand,
                  onRetry: () {
                    ref.read(nearbyDemandsControllerProvider.notifier).reload();
                  },
                ),
              ),
            ),

            // CTA "Registrar" (flutuante, acima do sheet; oculto quando o sheet
            // ocupa o seu espaço).
            if (sheetHeight + _ctaRoom <= constraints.maxHeight)
              AnimatedPositioned(
                duration: ReparaDurations.standard,
                bottom: sheetHeight + _ctaGap,
                right: ReparaSpacing.md,
                child: PrimaryButton(
                  key: MapPage.registerCtaKey,
                  label: 'Registrar',
                  icon: Icons.add,
                  onPressed: _iniciarRegistro,
                ),
              ),
          ],
        );
      },
    );
  }
}
