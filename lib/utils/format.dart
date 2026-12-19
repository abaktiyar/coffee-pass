/// Russian-language formatting.
library;

/// Picks the plural form for [n]: 1 чашка, 2 чашки, 5 чашек.
String pluralRu(int n, String one, String few, String many) {
  final mod10 = n % 10;
  final mod100 = n % 100;
  if (mod10 == 1 && mod100 != 11) return one;
  if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return few;
  return many;
}

/// "1 чашка", "22 чашки", "30 чашек"
String formatCups(int count) =>
    '$count ${pluralRu(count, 'чашка', 'чашки', 'чашек')}';

/// 24900 → "24 900 ₸" (with non-breaking spaces).
String formatTenge(int amount) {
  final digits = amount.toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('\u00A0');
    buffer.write(digits[i]);
  }
  return '$buffer\u00A0₸';
}

/// 644 → "640 м", 1530 → "1,5 км".
String formatDistance(double meters) {
  if (meters < 1000) {
    final rounded = ((meters / 10).round() * 10).clamp(10, 990);
    return '$rounded м';
  }
  return '${(meters / 1000).toStringAsFixed(1).replaceAll('.', ',')} км';
}

const _monthsGenitive = [
  'января',
  'февраля',
  'марта',
  'апреля',
  'мая',
  'июня',
  'июля',
  'августа',
  'сентября',
  'октября',
  'ноября',
  'декабря',
];

/// "17 января"
String formatDate(DateTime date) =>
    '${date.day} ${_monthsGenitive[date.month - 1]}';
