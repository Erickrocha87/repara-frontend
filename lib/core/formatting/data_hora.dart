/// Data e hora em pt-BR, `dd/MM/yyyy às HH:mm` (hora local do aparelho).
///
/// Manual de propósito: não exige inicializar dados de locale do `intl`.
String formatarDataHora(DateTime data) {
  final local = data.toLocal();
  String dois(int n) => n.toString().padLeft(2, '0');
  return '${dois(local.day)}/${dois(local.month)}/${local.year} '
      'às ${dois(local.hour)}:${dois(local.minute)}';
}

const List<String> _mesesAbreviados = [
  'jan',
  'fev',
  'mar',
  'abr',
  'mai',
  'jun',
  'jul',
  'ago',
  'set',
  'out',
  'nov',
  'dez',
];

/// Dia e mês abreviado em pt-BR, `dd MMM` (ex.: `06 nov`), na hora local do
/// aparelho.
///
/// Manual de propósito, como [formatarDataHora]: não exige inicializar dados de
/// locale do `intl`.
String formatarDiaMes(DateTime data) {
  final local = data.toLocal();
  final dia = local.day.toString().padLeft(2, '0');
  return '$dia ${_mesesAbreviados[local.month - 1]}';
}

/// Dias de calendário (hora local) de [inicio] até [agora]; nunca negativo.
///
/// Conta viradas de dia, não períodos de 24 h: um relato de ontem às 23h58 tem
/// 1 dia às 00h02 de hoje. Imune a horário de verão (compara só a data).
int diasDesde(DateTime inicio, DateTime agora) {
  final a = inicio.toLocal();
  final b = agora.toLocal();
  final dias = DateTime.utc(
    b.year,
    b.month,
    b.day,
  ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
  return dias < 0 ? 0 : dias;
}
