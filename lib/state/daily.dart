import 'package:flutter_riverpod/flutter_riverpod.dart' hide Family;

import '../data/models/models.dart';
import 'providers.dart';

/// La question de la semaine (la même pour tout le monde), telle qu'on la montre à l'accueil.
class DailyPick {
  const DailyPick({required this.question, required this.written, required this.weekStart});

  final Question question;
  final bool written;
  final DateTime weekStart;

  /// Lundi prochain, à minuit : la question suivante.
  DateTime get nextWeek => DateTime(weekStart.year, weekStart.month, weekStart.day + 7);
}

var _catalogRefreshed = false;

final dailyPickProvider = Provider<AsyncValue<DailyPick?>>((ref) {
  final weekly = ref.watch(weeklyQuestionProvider);
  return ref.watch(libraryProvider).whenData((library) {
    final w = weekly.valueOrNull;
    if (w == null) return null;
    final known = library.question(w.question.id);
    if (known == null && !_catalogRefreshed) {
      // Nouvelle question publiée depuis le dernier chargement du catalogue : on le recharge une fois.
      _catalogRefreshed = true;
      Future.microtask(() => ref.invalidate(configProvider));
    }
    final question = known ?? w.question;
    return DailyPick(question: question, written: library.isDoneByMe(question.id), weekStart: w.weekStart);
  });
});
