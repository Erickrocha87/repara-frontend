import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/report/domain/validacao_foto.dart';

import '../../../helpers/fotos_para_testes.dart';

void main() {
  group('detectarFormatoFoto', () {
    test('reconhece JPEG pelos três primeiros bytes', () {
      expect(detectarFormatoFoto(jpegParaTestes()), FormatoFoto.jpeg);
      expect(FormatoFoto.jpeg.contentType, 'image/jpeg');
    });

    test('reconhece PNG pela assinatura de 8 bytes', () {
      expect(detectarFormatoFoto(pngMagicParaTestes()), FormatoFoto.png);
      expect(FormatoFoto.png.contentType, 'image/png');
    });

    test('recusa PNG com a assinatura truncada ou alterada', () {
      final truncado = pngMagicParaTestes().sublist(0, 7);
      final alterado = pngMagicParaTestes()..[7] = 0x0B;
      expect(detectarFormatoFoto(truncado), isNull);
      expect(detectarFormatoFoto(alterado), isNull);
    });

    test('recusa GIF, WebP, HEIC e texto mesmo com extensão de imagem', () {
      final gif = Uint8List.fromList('GIF89a....'.codeUnits);
      final webp = Uint8List.fromList('RIFF....WEBP'.codeUnits);
      final heic = Uint8List.fromList(<int>[
        0,
        0,
        0,
        0x18,
        0x66,
        0x74,
        0x79,
        0x70,
      ]);
      final texto = Uint8List.fromList('não sou imagem'.codeUnits);
      for (final bytes in [gif, webp, heic, texto]) {
        expect(detectarFormatoFoto(bytes), isNull);
      }
    });

    test('recusa bytes vazios ou curtos demais', () {
      expect(detectarFormatoFoto(Uint8List(0)), isNull);
      expect(detectarFormatoFoto(Uint8List.fromList([0xFF, 0xD8])), isNull);
    });
  });

  group('validarFoto', () {
    test('aceita JPEG e PNG pequenos', () {
      expect(validarFoto(jpegParaTestes(), const []), isNull);
      expect(validarFoto(pngMagicParaTestes(), const []), isNull);
    });

    test('recusa vazia, com mensagem pt-BR', () {
      final falha = validarFoto(Uint8List(0), const []);
      expect(falha, FalhaValidacaoFoto.vazia);
      expect(falha!.mensagem, 'Não foi possível ler a foto. Tente outra.');
    });

    test('recusa formato não suportado, com mensagem pt-BR', () {
      final falha = validarFoto(Uint8List.fromList([1, 2, 3, 4]), const []);
      expect(falha, FalhaValidacaoFoto.formatoNaoSuportado);
      expect(falha!.mensagem, contains('JPEG ou PNG'));
    });

    test('10 MiB exatos passam; um byte a mais é recusado', () {
      expect(
        validarFoto(jpegComTamanhoParaTestes(maxBytesPorFoto), const []),
        isNull,
      );
      final falha = validarFoto(
        jpegComTamanhoParaTestes(maxBytesPorFoto + 1),
        const [],
      );
      expect(falha, FalhaValidacaoFoto.grandeDemais);
      expect(falha!.mensagem, contains('10 MB'));
    });

    test('o formato é checado antes do tamanho', () {
      final grandeSemAssinatura = Uint8List(maxBytesPorFoto + 1);
      expect(
        validarFoto(grandeSemAssinatura, const []),
        FalhaValidacaoFoto.formatoNaoSuportado,
      );
    });

    test('45 MiB no total passam; acima disso a foto é recusada', () {
      final quatro = [
        for (var i = 0; i < 4; i++) jpegComTamanhoParaTestes(maxBytesPorFoto),
      ];
      // 40 MiB acumulados + 5 MiB = 45 MiB exatos.
      expect(
        validarFoto(jpegComTamanhoParaTestes(5 * 1024 * 1024), quatro),
        isNull,
      );
      final falha = validarFoto(
        jpegComTamanhoParaTestes(5 * 1024 * 1024 + 1),
        quatro,
      );
      expect(falha, FalhaValidacaoFoto.totalExcedido);
      expect(falha!.mensagem, contains('45 MB'));
    });

    test('a 6ª foto é recusada com o aviso de limite', () {
      final cinco = [for (var i = 0; i < 5; i++) jpegParaTestes(i)];
      final falha = validarFoto(jpegParaTestes(9), cinco);
      expect(falha, FalhaValidacaoFoto.limiteDeFotos);
      expect(falha!.mensagem, contains('5 fotos'));
    });
  });
}
