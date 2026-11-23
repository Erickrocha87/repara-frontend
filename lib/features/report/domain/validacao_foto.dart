import 'dart:typed_data';

/// Formato de imagem aceito pelo registro, reconhecido pelos magic bytes.
enum FormatoFoto {
  jpeg('image/jpeg'),
  png('image/png');

  const FormatoFoto(this.contentType);

  final String contentType;
}

/// Limites das fotos de uma ocorrência (AC-18).
const int maxFotosPorOcorrencia = 5;
const int maxBytesPorFoto = 10 * 1024 * 1024;
const int maxBytesTotalFotos = 45 * 1024 * 1024;

/// Motivo da recusa local de uma foto, com a mensagem pt-BR para o usuário.
enum FalhaValidacaoFoto {
  limiteDeFotos(
    'Você já adicionou 5 fotos, o máximo por ocorrência. Remova uma para '
    'incluir outra.',
  ),
  vazia('Não foi possível ler a foto. Tente outra.'),
  formatoNaoSuportado('Formato não suportado. Use uma foto JPEG ou PNG.'),
  grandeDemais('A foto passa de 10 MB. Escolha uma foto menor.'),
  totalExcedido(
    'As fotos passam de 45 MB no total. Remova uma foto ou escolha uma '
    'menor.',
  );

  const FalhaValidacaoFoto(this.mensagem);

  final String mensagem;
}

/// Reconhece JPEG (`FF D8 FF`) ou PNG (assinatura de 8 bytes) pelo início dos
/// bytes. `null` para qualquer outro conteúdo, inclusive bytes curtos demais.
FormatoFoto? detectarFormatoFoto(Uint8List bytes) {
  if (bytes.length >= 3 &&
      bytes[0] == 0xFF &&
      bytes[1] == 0xD8 &&
      bytes[2] == 0xFF) {
    return FormatoFoto.jpeg;
  }
  const assinaturaPng = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
  if (bytes.length >= assinaturaPng.length) {
    for (var i = 0; i < assinaturaPng.length; i++) {
      if (bytes[i] != assinaturaPng[i]) {
        return null;
      }
    }
    return FormatoFoto.png;
  }
  return null;
}

/// Valida uma foto candidata contra as já aceitas ([atuais]). `null` = aceita.
///
/// A ordem é: limite de 5 fotos, vazia, formato, 10 MiB por foto e 45 MiB no
/// total (com a candidata).
FalhaValidacaoFoto? validarFoto(Uint8List bytes, List<Uint8List> atuais) {
  if (atuais.length >= maxFotosPorOcorrencia) {
    return FalhaValidacaoFoto.limiteDeFotos;
  }
  if (bytes.isEmpty) {
    return FalhaValidacaoFoto.vazia;
  }
  if (detectarFormatoFoto(bytes) == null) {
    return FalhaValidacaoFoto.formatoNaoSuportado;
  }
  if (bytes.length > maxBytesPorFoto) {
    return FalhaValidacaoFoto.grandeDemais;
  }
  var total = bytes.length;
  for (final foto in atuais) {
    total += foto.length;
  }
  if (total > maxBytesTotalFotos) {
    return FalhaValidacaoFoto.totalExcedido;
  }
  return null;
}
