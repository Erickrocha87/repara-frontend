import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/features/map/application/map_origin_controller.dart';

/// Shell das abas principais: corpo do ramo atual + bottom nav.
///
/// O `Scaffold` desconta a nav do corpo (e do `MediaQuery` do corpo), então as
/// páginas das abas medem só a área útil acima dela. As rotas do fluxo de
/// registro e do detalhe de protocolo usam o navigator raiz e cobrem este
/// shell inteiro, sem a nav.
///
/// O `StatefulShellRoute.indexedStack` mantém a página do mapa montada ao
/// trocar de aba. Para não deixar o GPS ligado com o mapa fora de vista (AC-12),
/// sair da aba do mapa para a leitura da localização e voltar a retoma.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({required this.navigationShell, super.key});

  /// Índice do ramo do mapa.
  static const int abaMapa = 0;

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  @override
  void didUpdateWidget(AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    final antes = oldWidget.navigationShell.currentIndex;
    final agora = widget.navigationShell.currentIndex;
    if (antes == agora) return;
    final origem = ref.read(mapOriginControllerProvider.notifier);
    if (agora == AppShell.abaMapa) {
      origem.retomar();
    } else {
      origem.parar();
    }
  }

  @override
  Widget build(BuildContext context) {
    final navigationShell = widget.navigationShell;
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: ReparaBottomNav(
        currentIndex: navigationShell.currentIndex,
        // Tocar na aba atual volta à raiz do ramo; trocar de aba preserva o
        // estado do outro ramo (região e seleção do mapa).
        onSelected: (index) => navigationShell.goBranch(
          index,
          initialLocation: index == navigationShell.currentIndex,
        ),
      ),
    );
  }
}

/// Uma aba da bottom nav: rótulo e ícone. A posição na lista é o índice do
/// ramo do `StatefulShellRoute`.
@immutable
class _AbaNav {
  const _AbaNav({required this.rotulo, required this.icone});

  final String rotulo;
  final IconData icone;
}

/// Bottom nav "Mapa" / "Meus protocolos" / "Conta" (design: barra de abas do
/// protótipo).
///
/// Usa [NavigationBar] (altura [ReparaSizes.bottomNavHeight], semântica de
/// selecionado embutida). Cores e tipografia vêm dos tokens: texto e ícone em
/// `inkFaint`, aba ativa em `brandInk`, indicador em `brandSoft`. A área de
/// sistema inferior (gesto / indicador da casa) fica abaixo da barra, sobre a
/// mesma superfície.
///
/// Para acrescentar uma aba, inclua uma entrada em [_abas] e o ramo
/// correspondente no router, na mesma ordem.
class ReparaBottomNav extends StatelessWidget {
  const ReparaBottomNav({
    required this.currentIndex,
    required this.onSelected,
    super.key,
  });

  /// Abas na ordem dos ramos do `StatefulShellRoute`.
  static const List<_AbaNav> _abas = <_AbaNav>[
    _AbaNav(rotulo: 'Mapa', icone: Icons.map_outlined),
    _AbaNav(rotulo: 'Meus protocolos', icone: Icons.receipt_long_outlined),
    _AbaNav(rotulo: 'Conta', icone: Icons.person_outline),
  ];

  final int currentIndex;
  final ValueChanged<int> onSelected;

  static Color _corDaAba(Set<WidgetState> estados) =>
      estados.contains(WidgetState.selected)
      ? ReparaColors.brandInk
      : ReparaColors.inkFaint;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: ReparaColors.surface,
        border: Border(
          top: BorderSide(
            color: ReparaColors.border,
            width: ReparaSizes.hairline,
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: NavigationBarTheme(
          data: NavigationBarThemeData(
            backgroundColor: ReparaColors.surface,
            surfaceTintColor: Colors.transparent,
            indicatorColor: ReparaColors.brandSoft,
            elevation: 0,
            iconTheme: WidgetStateProperty.resolveWith(
              (estados) => IconThemeData(color: _corDaAba(estados)),
            ),
            labelTextStyle: WidgetStateProperty.resolveWith(
              (estados) =>
                  ReparaTypography.label.copyWith(color: _corDaAba(estados)),
            ),
          ),
          child: NavigationBar(
            height: ReparaSizes.bottomNavHeight,
            selectedIndex: currentIndex,
            onDestinationSelected: onSelected,
            destinations: [
              for (final aba in _abas)
                NavigationDestination(icon: Icon(aba.icone), label: aba.rotulo),
            ],
          ),
        ),
      ),
    );
  }
}
