import 'package:flutter/material.dart';

/// Detalhe de um protocolo (placeholder da T6; a T17 implementa a tela 06).
///
/// Abre em tela cheia, sem a bottom nav. [codigo] vem da rota
/// `/protocolos/:codigo`.
class ProtocolDetailPage extends StatelessWidget {
  const ProtocolDetailPage({required this.codigo, super.key});

  final String codigo;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Acompanhar protocolo')),
      body: Center(child: Text('Protocolo $codigo')),
    );
  }
}
