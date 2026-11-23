/// Rótulo lido por leitores de tela para [codigo]: caractere a caractere (o
/// traço vira "traço"), para o código não ser lido como uma palavra.
///
/// É para a UI do PRÓPRIO usuário (Protocolo, Acompanhamento, Meus
/// protocolos), nunca para logs.
String rotuloSemanticoCodigo(String codigo) {
  final partes = formatarCodigo(codigo)
      .split('')
      .map((c) => c == '-' ? 'traço' : c)
      .join(' ');
  return 'Código do protocolo: $partes';
}

/// Alfabeto Crockford base32 do código de rastreio do backend (sem `I`, `L`,
/// `O`, `U`); contrato em `C:/repara/backend/repara-backend/docs/API_CONTRACT.md`
/// (Tracking code).
const String alfabetoCodigoRastreio = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

/// Tamanho do código canônico.
const int tamanhoCodigoRastreio = 8;

/// Limite de entrada do normalizador do backend: acima disso "não é um código".
const int _tamanhoMaximoEntrada = 32;

final RegExp _formatoCanonico = RegExp(r'^[0-9A-HJKMNP-TV-Z]{8}$');

/// Normaliza [entrada] (forma canônica ou de exibição) para a forma canônica
/// de 8 caracteres, ou devolve `null` se não for um código.
///
/// Mesmas regras do backend: remove espaços nas pontas, põe em maiúsculas,
/// tira o prefixo `RPR-` ou `RPR ` (só quando seguido de separador), remove
/// traços e espaços e exige 8 caracteres do alfabeto Crockford. Substituições
/// de parecidos (`O`→`0`, `I`/`L`→`1`) NÃO são aceitas. Entrada acima de 32
/// caracteres (depois de remover os espaços das pontas) é rejeitada.
String? normalizarCodigo(String entrada) {
  final aparada = entrada.trim();
  if (aparada.length > _tamanhoMaximoEntrada) {
    return null;
  }
  var texto = aparada.toUpperCase();
  if (texto.startsWith('RPR-') || texto.startsWith('RPR ')) {
    texto = texto.substring(4);
  }
  texto = texto.replaceAll('-', '').replaceAll(' ', '');
  return _formatoCanonico.hasMatch(texto) ? texto : null;
}

/// Forma de exibição `RPR-XXXX-XXXX` de [entrada]. Se [entrada] não for um
/// código válido, devolve-a sem alteração (a UI não quebra com dado inesperado).
///
/// Só para exibir; o servidor nunca guarda nem devolve essa forma.
String formatarCodigo(String entrada) {
  final canonico = normalizarCodigo(entrada);
  if (canonico == null) {
    return entrada;
  }
  return 'RPR-${canonico.substring(0, 4)}-${canonico.substring(4)}';
}

/// Versão do código de protocolo própria para `toString` e logs.
///
/// O código é a única credencial de consulta de um registro anônimo (ver
/// ADR-004): não deve aparecer inteiro em logs, relatórios de erro nem
/// mensagens de depuração. Mantém só o prefixo genérico e os 2 últimos
/// caracteres (`RPR-…XT`); códigos curtos demais viram só reticências.
///
/// Nunca use na UI: a tela de Protocolo mostra o código inteiro de propósito.
String mascararCodigo(String codigo) {
  if (codigo.length <= 4) {
    return '…';
  }
  return 'RPR-…${codigo.substring(codigo.length - 2)}';
}
