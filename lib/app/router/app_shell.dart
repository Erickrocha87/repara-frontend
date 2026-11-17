import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';

/// Shell das abas principais: corpo do ramo atual + bottom nav.
///
/// O `Scaffold` desconta a nav do corpo (e do `MediaQuery` do corpo), então as
/// páginas das abas medem só a área útil acima dela. As rotas do fluxo de
/// registro e do detalhe de protocolo usam o navigator raiz e cobrem este
/// shell inteiro, sem a nav.
class AppShell extends StatelessWidget {
  const AppShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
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

/// Bottom nav "Mapa" / "Meus protocolos".
///
/// Usa [NavigationBar] (altura [ReparaSizes.bottomNavHeight], 64 dp, semântica de selecionado
/// embutida) com as cores e a tipografia do app.
class ReparaBottomNav extends StatelessWidget {
  const ReparaBottomNav({
    required this.currentIndex,
    required this.onSelected,
    super.key,
  });

  final int currentIndex;
  final ValueChanged<int> onSelected;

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
      child: NavigationBarTheme(
        data: NavigationBarThemeData(
          backgroundColor: ReparaColors.surface,
          surfaceTintColor: Colors.transparent,
          indicatorColor: ReparaColors.brandSoft,
          elevation: 0,
          iconTheme: WidgetStateProperty.resolveWith(
            (states) => IconThemeData(
              color: states.contains(WidgetState.selected)
                  ? ReparaColors.brandPrimary
                  : ReparaColors.inkMuted,
            ),
          ),
          labelTextStyle: WidgetStateProperty.resolveWith(
            (states) => ReparaTypography.label.copyWith(
              color: states.contains(WidgetState.selected)
                  ? ReparaColors.brandPrimary
                  : ReparaColors.inkMuted,
            ),
          ),
        ),
        child: NavigationBar(
          height: ReparaSizes.bottomNavHeight,
          selectedIndex: currentIndex,
          onDestinationSelected: onSelected,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.map_outlined),
              selectedIcon: Icon(Icons.map),
              label: 'Mapa',
            ),
            NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long),
              label: 'Meus protocolos',
            ),
          ],
        ),
      ),
    );
  }
}
