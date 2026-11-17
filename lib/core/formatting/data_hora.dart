/// Data e hora em pt-BR, `dd/MM/yyyy às HH:mm` (hora local do aparelho).
///
/// Manual de propósito: não exige inicializar dados de locale do `intl`.
String formatarDataHora(DateTime data) {
  final local = data.toLocal();
  String dois(int n) => n.toString().padLeft(2, '0');
  return '${dois(local.day)}/${dois(local.month)}/${local.year} '
      'às ${dois(local.hour)}:${dois(local.minute)}';
}
