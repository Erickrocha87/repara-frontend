/// Versão do código de protocolo própria para `toString` e logs.
///
/// O código é a única credencial de consulta de um registro anônimo (ver
/// ADR-004): não deve aparecer inteiro em logs, relatórios de erro nem
/// mensagens de depuração. Mantém só o prefixo genérico e os 2 últimos
/// caracteres (`REP-…23`); códigos curtos demais viram só reticências.
///
/// Nunca use na UI: a tela de Protocolo mostra o código inteiro de propósito.
String mascararCodigo(String codigo) {
  if (codigo.length <= 4) {
    return '…';
  }
  return 'REP-…${codigo.substring(codigo.length - 2)}';
}
