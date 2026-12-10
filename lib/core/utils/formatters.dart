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

/// « décembre 2026 ».
String formatFrenchMonthYear(DateTime date) => '${_frenchMonths[date.month - 1]} ${date.year}';

String formatFrenchDate(DateTime? date) {
  if (date == null) return '';
  final local = date.toLocal();
  return '${local.day} ${_frenchMonths[local.month - 1]} ${local.year}';
}

/// Date et heure complètes, à l'heure du téléphone : « 9 décembre 2026 à 11 h 05 ».
String formatFrenchDateTime(DateTime? date) {
  if (date == null) return '';
  final local = date.toLocal();
  return '${formatFrenchDate(local)} à ${local.hour} h ${local.minute.toString().padLeft(2, '0')}';
}

/// Date d'une page ou d'un post-it, toujours avec l'heure : « 3 janvier à 18 h 10 »
/// (l'année seulement si ce n'est pas l'année en cours).
String formatWrittenOn(DateTime? date, {DateTime? now}) {
  if (date == null) return '';
  final local = date.toLocal();
  final year = local.year == (now ?? DateTime.now()).year ? '' : ' ${local.year}';
  return '${local.day} ${_frenchMonths[local.month - 1]}$year à ${local.hour} h ${local.minute.toString().padLeft(2, '0')}';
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

/// « aujourd'hui », « hier », « il y a 3 jours », puis la date complète au-delà d'un mois.
String relativeFrenchDate(DateTime? date, {DateTime? now}) {
  if (date == null) return '';
  final local = date.toLocal();
  final today = now ?? DateTime.now();
  final d0 = DateTime(today.year, today.month, today.day);
  final d1 = DateTime(local.year, local.month, local.day);
  final days = d0.difference(d1).inDays;
  if (days <= 0) return 'aujourd\'hui';
  if (days == 1) return 'hier';
  if (days < 7) return 'il y a $days jours';
  if (days < 14) return 'il y a une semaine';
  if (days < 31) return 'il y a ${days ~/ 7} semaines';
  return formatFrenchDate(date);
}

int wordCount(String text) => RegExp(r"[\p{L}\p{N}'’-]+", unicode: true).allMatches(text).length;

/// Temps de lecture à voix basse (environ 200 mots par minute).
String readingTime(String text) {
  final minutes = (wordCount(text) / 200).ceil();
  return minutes <= 1 ? '1 min de lecture' : '$minutes min de lecture';
}

String frenchMonthYear(DateTime date) => '${_frenchMonths[date.month - 1]} ${date.year}';
