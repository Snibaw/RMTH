import 'package:flutter/foundation.dart';

/// Petit journal de l'app : les erreurs ne sont plus avalées en silence.
///
/// En mode debug, tout s'affiche dans la console. En release, rien n'est imprimé
/// (pas de détails des pages dans les journaux Android) : les 100 dernières lignes
/// restent en mémoire et se lisent dans Réglages › Administration › Journal de l'app.
class AppLog {
  AppLog._();

  static const _max = 100;
  static final List<AppLogEntry> _entries = [];

  /// Les dernières lignes, les plus récentes d'abord.
  static List<AppLogEntry> get entries => List.unmodifiable(_entries.reversed);

  /// Information utile au débogage seulement.
  static void info(String message) {
    if (kDebugMode) debugPrint(message);
  }

  /// Quelque chose a échoué mais l'app continue (réseau, fichier, son…).
  static void warn(String where, Object error, [StackTrace? stack]) {
    _add(AppLogEntry(DateTime.now(), where, error.toString(), stack?.toString()));
  }

  static void _add(AppLogEntry entry) {
    if (kDebugMode) debugPrint('${entry.where} : ${entry.message}');
    _entries.add(entry);
    if (_entries.length > _max) _entries.removeAt(0);
  }
}

class AppLogEntry {
  const AppLogEntry(this.at, this.where, this.message, this.stack);
  final DateTime at;
  final String where;
  final String message;
  final String? stack;
}
