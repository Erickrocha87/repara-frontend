import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repara/features/account/application/acesso_controller.dart';

/// Acesso da sessão (só em memória; ver [AcessoController]).
final acessoControllerProvider =
    NotifierProvider<AcessoController, AcessoSessao>(AcessoController.new);
