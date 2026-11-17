import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Códigos de protocolo enviados nesta sessão, do mais recente para o mais
/// antigo e sem repetições.
///
/// SÓ EM MEMÓRIA (A-7): é perdido ao fechar o app; nada vai a disco.
///
/// Quem chama [adicionar] é o `ReportSubmissionController`, no instante em que
/// o estado vira `Enviado`. Foi escolhido em vez de `ref.listen` em
/// `resultadoEnvioProvider` porque não depende de alguém manter um provider
/// vivo, não perde o código quando a SuccessPage reinicia o envio (o valor
/// guardado aqui é independente do estado do envio) e não cria dependência
/// circular (este arquivo não importa nada de `report`).
class MeusProtocolosController extends Notifier<List<String>> {
  @override
  List<String> build() => const <String>[];

  /// Guarda [codigo] no topo da lista. Vazio ou já presente: ignorado.
  void adicionar(String codigo) {
    if (codigo.isEmpty || state.contains(codigo)) return;
    state = List.unmodifiable([codigo, ...state]);
  }
}
