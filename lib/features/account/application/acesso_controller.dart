import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Como a sessão atual passou pela tela "Entrar".
///
/// Só existe o acesso anônimo: não há autenticação real (o contrato de
/// autenticação do backend é UNKNOWN em `docs/API_CONTRACT.md`).
enum AcessoSessao {
  /// O app acabou de abrir e a pessoa ainda não passou pela entrada.
  naoIniciado,

  /// Passou pela entrada com "Continuar sem conta".
  anonimo,
}

/// Estado de acesso da sessão: apenas "libera a passagem" da tela Entrar.
///
/// SÓ EM MEMÓRIA, como `MeusProtocolosController`: é perdido ao fechar o app e
/// o app volta a abrir na tela Entrar. Não guarda token, credencial nem dado
/// pessoal, e nada vai a disco.
///
/// A persistência da escolha, a sessão anônima (`sessao_anonima`), o
/// identificador do aparelho (`installation_id`) e o login de verdade
/// pertencem à fase D e dependem do contrato do backend, ainda desconhecido.
class AcessoController extends Notifier<AcessoSessao> {
  @override
  AcessoSessao build() => AcessoSessao.naoIniciado;

  /// Marca a sessão como "passou pela entrada" sem autenticar ninguém.
  void continuarSemEntrar() {
    state = AcessoSessao.anonimo;
  }
}
