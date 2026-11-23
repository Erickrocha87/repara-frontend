import 'package:image_picker/image_picker.dart';
import 'package:repara/features/report/data/foto_temporaria.dart';

/// Redução aplicada às fotos da galeria (AC-18): lado maior de 2560 px e
/// qualidade 85, para caber nos 10 MiB por foto.
const double dimensaoMaximaGaleria = 2560;
const int qualidadeGaleria = 85;

/// Fronteira fina com o plugin `image_picker`, para isolá-lo nos testes.
abstract interface class ImagePickerGateway {
  /// Abre o seletor de fotos do sistema. `null` se o usuário cancelar. Em
  /// Android e iOS o arquivo devolvido é uma cópia temporária (cache do app);
  /// em desktop é o original, e a [FotoTemporaria] não o apaga. Erros do
  /// plugin são lançados como qualquer `Object` (inclusive `Error`, ex.:
  /// `UnsupportedError` na web).
  Future<FotoTemporaria?> escolherDaGaleria();
}

/// Implementação real, sobre `ImagePicker`.
final class PluginImagePickerGateway implements ImagePickerGateway {
  /// [apagarAposLer] só existe para teste; o padrão segue
  /// [FotoTemporaria.plataformaComCopiaTemporaria].
  PluginImagePickerGateway({ImagePicker? picker, this._apagarAposLer})
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;
  final bool? _apagarAposLer;

  @override
  Future<FotoTemporaria?> escolherDaGaleria() async {
    // No Android 13+ usa o photo picker do sistema, sem permissão de
    // armazenamento. `requestFullMetadata: false` evita pedir acesso à
    // biblioteca de fotos no iOS só para ler metadados (EXIF/localização).
    final arquivo = await _picker.pickImage(
      source: ImageSource.gallery,
      requestFullMetadata: false,
      maxWidth: dimensaoMaximaGaleria,
      maxHeight: dimensaoMaximaGaleria,
      imageQuality: qualidadeGaleria,
    );
    if (arquivo == null) {
      return null;
    }
    // Android e iOS devolvem uma cópia no cache/tmp do app: apagar é seguro.
    // Em desktop o caminho é o do arquivo ORIGINAL: só lemos, nunca apagamos.
    return FotoTemporaria.arquivo(arquivo.path, apagarAposLer: _apagarAposLer);
  }
}
