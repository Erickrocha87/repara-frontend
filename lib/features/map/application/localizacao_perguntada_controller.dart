import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Se a tela "Pedir localização" (m12) já foi resolvida nesta execução.
///
/// SÓ EM MEMÓRIA, como o `AcessoController`: a m12 aparece no máximo uma vez
/// por execução e volta no próximo início enquanto a permissão não for
/// concedida (Q3: "Agora não" não é lembrado no aparelho). Nada vai a disco.
class LocalizacaoPerguntadaController extends Notifier<bool> {
  @override
  bool build() => false;

  /// Marca a m12 como resolvida (permitiu, recusou ou não precisou perguntar).
  void marcar() => state = true;
}

/// Provider da flag "m12 já resolvida nesta execução".
final localizacaoPerguntadaProvider =
    NotifierProvider<LocalizacaoPerguntadaController, bool>(
      LocalizacaoPerguntadaController.new,
    );
