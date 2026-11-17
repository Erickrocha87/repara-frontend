import 'package:flutter/material.dart';

import 'package:repara/core/widgets/app_empty_view.dart';

/// Aba "Meus protocolos" (placeholder da T6; a T17 implementa a lista).
///
/// Por enquanto só exibe o estado vazio, sem dados reais nem mockados.
class MyProtocolsPage extends StatelessWidget {
  const MyProtocolsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: AppEmptyView(
        icon: Icons.receipt_long_outlined,
        title: 'Nenhum protocolo ainda',
        message:
            'Quando você registrar uma ocorrência, o protocolo aparece aqui '
            'para você acompanhar.',
      ),
    );
  }
}
