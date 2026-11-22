import 'package:repara/features/demands/domain/entities/status_demanda.dart';

/// Uma mudança de status de uma demanda.
///
/// Fonte: contrato (`historico_status_demanda` em `docs/API_CONTRACT.md`:
/// `status_anterior?`, `status_novo`, `alterado_em`); dados do mock, pois não
/// há endpoint de leitura conhecido.
final class MudancaStatus {
  const MudancaStatus({
    required this.statusNovo,
    required this.alteradoEm,
    this.statusAnterior,
  });

  /// Nulo na criação da demanda (`status_anterior` nulo).
  final StatusDemanda? statusAnterior;

  final StatusDemanda statusNovo;

  final DateTime alteradoEm;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MudancaStatus &&
          runtimeType == other.runtimeType &&
          statusAnterior == other.statusAnterior &&
          statusNovo == other.statusNovo &&
          alteradoEm == other.alteradoEm;

  @override
  int get hashCode => Object.hash(statusAnterior, statusNovo, alteradoEm);

  @override
  String toString() =>
      'MudancaStatus($statusAnterior -> $statusNovo, em: $alteradoEm)';
}
