/// Rótulo lido por leitores de tela para [codigo]: caractere a caractere (o
/// traço vira "traço"), para o código não ser lido como uma palavra.
///
/// É para a UI do PRÓPRIO usuário (Protocolo, Acompanhamento, Meus
/// protocolos), nunca para logs.
String rotuloSemanticoCodigo(String codigo) {
  final partes = codigo.split('').map((c) => c == '-' ? 'traço' : c).join(' ');
  return 'Código do protocolo: $partes';
}

/// Formato aceito de um código de protocolo vindo de fora (rota
/// `/protocolos/:codigo`): 1 a 40 caracteres entre maiúsculas, dígitos e
/// traço. Cobre `REP-DEMO-NNNNNN` sem prender o formato ao prefixo demo (o
/// código real, gerado pelo servidor, terá outro formato: ADR-004).
///
/// Serve só para barrar entrada malformada (espaços, texto longo, caracteres
/// especiais) ANTES de consultar o repositório; não prova que o código existe.
final RegExp _formatoCodigo = RegExp(r'^[A-Z0-9-]{1,40}$');

/// Se [codigo] tem o formato aceito (ver [_formatoCodigo]).
bool codigoProtocoloValido(String codigo) => _formatoCodigo.hasMatch(codigo);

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
