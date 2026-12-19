/// Picks the plural form for [n]: 1 чашка, 2 чашки, 5 чашек.
String pluralRu(int n, String one, String few, String many) {
  final mod10 = n % 10;
  final mod100 = n % 100;
  if (mod10 == 1 && mod100 != 11) return one;
  if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return few;
  return many;
}

String formatCups(int count) =>
    '$count ${pluralRu(count, 'чашка', 'чашки', 'чашек')}';

/// "09:05"
String formatTime(DateTime time) =>
    '${time.hour.toString().padLeft(2, '0')}:'
    '${time.minute.toString().padLeft(2, '0')}';
