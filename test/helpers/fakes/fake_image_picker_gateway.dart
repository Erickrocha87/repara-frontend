import 'package:repara/features/report/data/foto_temporaria.dart';
import 'package:repara/features/report/data/image_picker_gateway.dart';

/// [ImagePickerGateway] falso: devolve [foto] (ou `null` = cancelado).
class FakeImagePickerGateway implements ImagePickerGateway {
  FotoTemporaria? foto;
  Object? erro;
  int chamadas = 0;

  @override
  Future<FotoTemporaria?> escolherDaGaleria() async {
    chamadas++;
    final falha = erro;
    if (falha != null) {
      throw falha;
    }
    return foto;
  }
}
