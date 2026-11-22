import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Relógio do mapa (hoje, para "N dias desde o primeiro relato" da ficha da
/// demanda). Testes o trocam por um instante fixo.
final mapClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);
