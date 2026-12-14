import 'dart:ui';

import '../i18n/i18n.dart';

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

const _englishMonths = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

const _englishShortMonths = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _frenchShortMonths = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];

/// Nom du mois dans la langue de l'app (« décembre » ou « December »).
String monthName(int month) => (I18n.isEn ? _englishMonths : _frenchMonths)[month - 1];

/// « 3 déc. » ou « Dec 3 ».
String formatDayMonthShort(DateTime date) =>
    I18n.isEn ? '${_englishShortMonths[date.month - 1]} ${date.day}' : '${date.day} ${_frenchShortMonths[date.month - 1]}';

/// Heure : « 18 h 05 » ou « 6:05 PM ».
String formatTime(int hour, int minute) {
  final mm = minute.toString().padLeft(2, '0');
  if (!I18n.isEn) return '$hour h $mm';
  final h12 = hour % 12 == 0 ? 12 : hour % 12;
  return '$h12:$mm ${hour < 12 ? 'AM' : 'PM'}';
}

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
String formatFrenchMonthYear(DateTime date) => '${monthName(date.month)} ${date.year}';

String formatFrenchDate(DateTime? date) {
  if (date == null) return '';
  final local = date.toLocal();
  return I18n.isEn
      ? '${monthName(local.month)} ${local.day}, ${local.year}'
      : '${local.day} ${monthName(local.month)} ${local.year}';
}

/// Date et heure complètes, à l'heure du téléphone : « 9 décembre 2026 à 11 h 05 ».
String formatFrenchDateTime(DateTime? date) {
  if (date == null) return '';
  final local = date.toLocal();
  return tr('{0} à {1}', [formatFrenchDate(local), formatTime(local.hour, local.minute)]);
}

/// Date d'une page ou d'un post-it, toujours avec l'heure : « 3 janvier à 18 h 10 »
/// (l'année seulement si ce n'est pas l'année en cours).
String formatWrittenOn(DateTime? date, {DateTime? now}) {
  if (date == null) return '';
  final local = date.toLocal();
  final sameYear = local.year == (now ?? DateTime.now()).year;
  final day = I18n.isEn
      ? '${monthName(local.month)} ${local.day}${sameYear ? '' : ', ${local.year}'}'
      : '${local.day} ${monthName(local.month)}${sameYear ? '' : ' ${local.year}'}';
  return tr('{0} à {1}', [day, formatTime(local.hour, local.minute)]);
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
    count <= 1 ? '$count ${tr(singular)}' : '$count ${tr(plural ?? '${singular}s')}';

/// « aujourd'hui », « hier », « il y a 3 jours », puis la date complète au-delà d'un mois.
String relativeFrenchDate(DateTime? date, {DateTime? now}) {
  if (date == null) return '';
  final local = date.toLocal();
  final today = now ?? DateTime.now();
  final d0 = DateTime(today.year, today.month, today.day);
  final d1 = DateTime(local.year, local.month, local.day);
  final days = d0.difference(d1).inDays;
  if (days <= 0) return tr('aujourd\'hui');
  if (days == 1) return tr('hier');
  if (days < 7) return tr('il y a {0} jours', [days]);
  if (days < 14) return tr('il y a une semaine');
  if (days < 31) return tr('il y a {0} semaines', [days ~/ 7]);
  return formatFrenchDate(date);
}

int wordCount(String text) => RegExp(r"[\p{L}\p{N}'’-]+", unicode: true).allMatches(text).length;

/// Temps de lecture à voix basse (environ 200 mots par minute).
/// Avec [short] : seulement la durée (« 3 min »).
String readingTime(String text, {bool short = false}) {
  final minutes = (wordCount(text) / 200).ceil();
  final m = minutes <= 1 ? 1 : minutes;
  return short ? '$m min' : tr('{0} min de lecture', [m]);
}

String frenchMonthYear(DateTime date) => '${monthName(date.month)} ${date.year}';
