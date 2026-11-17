import 'dart:io';
import 'dart:typed_data';

/// Foto num arquivo temporário criado por um plugin (câmera ou galeria).
///
/// Quem recebe uma [FotoTemporaria] deve ler os bytes e chamar [apagar]
/// logo em seguida, inclusive em caso de erro: foto é dado pessoal e só pode
/// existir em memória (R-3, AC-11). O caminho do arquivo nunca é exposto,
/// logado nem incluído em `toString`.
final class FotoTemporaria {
  FotoTemporaria({required this._ler, required this._apagar});

  /// Foto num arquivo do disco (o caminho fica encapsulado).
  ///
  /// [apagarAposLer] diz se o arquivo pode ser apagado. Por padrão só em
  /// Android e iOS ([plataformaComCopiaTemporaria]): lá o `camera` e o
  /// `image_picker` entregam uma cópia no cache do app. Em desktop o
  /// `image_picker` devolve o caminho do arquivo ORIGINAL do usuário, e
  /// apagá-lo seria perda de dados; nesses sistemas só se lê, sem apagar.
  factory FotoTemporaria.arquivo(String caminho, {bool? apagarAposLer}) {
    final arquivo = File(caminho);
    final apagavel = apagarAposLer ?? plataformaComCopiaTemporaria;
    return FotoTemporaria(
      ler: arquivo.readAsBytes,
      apagar: () async {
        if (!apagavel) {
          return;
        }
        try {
          await arquivo.delete();
        } on PathNotFoundException {
          // Já apagado: apagar é idempotente.
        }
      },
    );
  }

  /// `true` em Android e iOS, onde o arquivo entregue pelos plugins é uma
  /// cópia temporária do app. Em qualquer outro sistema (desktop, web) é
  /// `false`: o arquivo pode ser o original do usuário.
  static bool get plataformaComCopiaTemporaria {
    try {
      return Platform.isAndroid || Platform.isIOS;
    } on Object {
      // Web: `Platform` não existe; não há arquivo local a apagar.
      return false;
    }
  }

  final Future<Uint8List> Function() _ler;
  final Future<void> Function() _apagar;

  /// Lê os bytes da foto.
  Future<Uint8List> lerBytes() => _ler();

  /// Apaga o arquivo temporário (idempotente; não faz nada quando o arquivo
  /// não é apagável, ver [FotoTemporaria.arquivo]).
  Future<void> apagar() => _apagar();

  /// Lê os bytes e apaga o arquivo, mesmo que a leitura falhe.
  ///
  /// Qualquer falha ao apagar (inclusive `Error`) é descartada de propósito:
  /// nunca substitui o resultado nem o erro da leitura. O arquivo vive no
  /// cache do app (o SO o recolhe) e nada sensível vai para log.
  Future<Uint8List> consumir() async {
    try {
      return await lerBytes();
    } finally {
      try {
        await apagar();
      } on Object {
        // Melhor esforço; ver a documentação do método.
      }
    }
  }

  @override
  String toString() => 'FotoTemporaria()';
}
