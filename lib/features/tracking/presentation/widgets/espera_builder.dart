import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repara/features/tracking/application/espera_requisicao.dart';

/// Texto da espera restante, em pt-BR (por exemplo "Aguarde 45 s para tentar
/// de novo."). Arredonda para cima: nunca promete menos do que falta.
String textoEspera(Duration restante) {
  final segundos = (restante.inMilliseconds / 1000).ceil();
  if (segundos < 60) return 'Aguarde $segundos s para tentar de novo.';
  final minutos = (segundos / 60).ceil();
  return 'Aguarde cerca de $minutos min para tentar de novo.';
}

/// Reconstrói [builder] a cada segundo enquanto [ate] está no futuro (segundo
/// o `trackingClockProvider`), com o tempo [restante] (nulo sem espera ou
/// quando ela terminou). O relógio vem do provider, nunca de `DateTime.now`.
class EsperaBuilder extends ConsumerStatefulWidget {
  const EsperaBuilder({required this.ate, required this.builder, super.key});

  final DateTime? ate;
  final Widget Function(BuildContext context, Duration? restante) builder;

  @override
  ConsumerState<EsperaBuilder> createState() => _EsperaBuilderState();
}

class _EsperaBuilderState extends ConsumerState<EsperaBuilder> {
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _ajustarTimer({required bool ativo}) {
    if (ativo) {
      _timer ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final ate = widget.ate;
    final agora = ref.watch(trackingClockProvider)();
    final restante = ate != null && ate.isAfter(agora)
        ? ate.difference(agora)
        : null;
    _ajustarTimer(ativo: restante != null);
    return widget.builder(context, restante);
  }
}
