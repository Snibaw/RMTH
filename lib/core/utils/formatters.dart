import 'dart:ui';

const _frenchMonths = [
  'janvier',
  'février',
  'mars',
  'avril',
  'mai',
  'juin',
  'juillet',
  'août',
  'septembre',
  'octobre',
  'novembre',
  'décembre',
];

String toRoman(int number) {
  if (number <= 0) return '';
  const values = [1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1];
  const symbols = ['M', 'CM', 'D', 'CD', 'C', 'XC', 'L', 'XL', 'X', 'IX', 'V', 'IV', 'I'];
  var remaining = number;
  final buffer = StringBuffer();
  for (var i = 0; i < values.length; i++) {
    while (remaining >= values[i]) {
      buffer.write(symbols[i]);
      remaining -= values[i];
    }
  }
  return buffer.toString();
}

String formatFrenchDate(DateTime? date) {
  if (date == null) return '';
  final local = date.toLocal();
  return '${local.day} ${_frenchMonths[local.month - 1]} ${local.year}';
}

int? daysSince(DateTime? date, {DateTime? now}) {
  if (date == null) return null;
  final days = (now ?? DateTime.now()).toUtc().difference(date.toUtc()).inDays;
  return days < 0 ? 0 : days;
}

/// Accepte #RGB, #RRGGBB et #RRGGBBAA (format Unity, alpha en dernier).
Color? parseHexColor(String? hex) {
  if (hex == null) return null;
  var h = hex.trim().replaceFirst('#', '');
  if (h.length == 3) h = h.split('').map((c) => '$c$c').join();
  if (h.length == 6) {
    h = 'FF$h';
  } else if (h.length == 8) {
    h = h.substring(6) + h.substring(0, 6);
  } else {
    return null;
  }
  final value = int.tryParse(h, radix: 16);
  return value == null ? null : Color(value);
}

String initialOf(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return '?';
  return String.fromCharCode(trimmed.runes.first).toUpperCase();
}

String pluralize(int count, String singular, [String? plural]) =>
    count <= 1 ? '$count $singular' : '$count ${plural ?? '${singular}s'}';
