import 'package:flutter_riverpod/misc.dart' show Override;

import 'package:repara/features/account/application/account_providers.dart';
import 'package:repara/features/account/application/acesso_controller.dart';

class _AcessoFixo extends AcessoController {
  _AcessoFixo(this._inicial);

  final AcessoSessao _inicial;

  @override
  AcessoSessao build() => _inicial;
}

/// Override do acesso da sessão para testes.
///
/// Por padrão a sessão já passou pela entrada ([AcessoSessao.anonimo]), então
/// os testes do app (via `ReparaApp`) abrem direto no mapa. Passe
/// [AcessoSessao.naoIniciado] para exercitar a tela Entrar.
Override acessoOverride([AcessoSessao acesso = AcessoSessao.anonimo]) =>
    acessoControllerProvider.overrideWith(() => _AcessoFixo(acesso));
