import 'package:flutter_riverpod/flutter_riverpod.dart' hide Family;

import '../data/library.dart';
import '../data/models/models.dart';
import 'local_store.dart';
import 'providers.dart';
import 'settings.dart';

/// Le souvenir du jour : une question retenue pour la journée, même une fois écrite.
class DailyPick {
  const DailyPick({required this.question, required this.written, required this.drawsLeft});

  final Question question;
  final bool written;
  final int drawsLeft;
}

const _pinKey = 'daily_question';

String _today(DateTime now) => '${now.year}-${now.month}-${now.day}';

List<Question> _candidates(Library library, LocalStore store, AppSettings settings, DateTime now) {
  var list = library.questions.where((q) => !library.isWrittenByMe(q.id)).toList();
  if (settings.dailyChapters.isNotEmpty) {
    final filtered = list.where((q) => settings.dailyChapters.contains(q.categoryId)).toList();
    if (filtered.isNotEmpty) list = filtered;
  }
  final skipped = store.skippedQuestions(now);
  final kept = list.where((q) => !skipped.contains(q.id)).toList();
  return kept.isNotEmpty ? kept : list;
}

Question? _pick(List<Question> candidates, DateTime now, int salt, {int? avoid}) {
  final pool = candidates.where((q) => q.id != avoid).toList();
  if (pool.isEmpty) return candidates.isEmpty ? null : candidates.first;
  final day = DateTime.utc(now.year, now.month, now.day).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
  return pool[(day * 7 + salt * 13) % pool.length];
}

final dailyPickProvider = Provider<AsyncValue<DailyPick?>>((ref) {
  final store = ref.watch(localStoreProvider);
  final settings = ref.watch(settingsProvider);
  final prefs = ref.watch(sharedPrefsProvider);
  return ref.watch(libraryProvider).whenData((library) {
    final now = DateTime.now();
    final today = _today(now);
    final pinned = prefs.getString(_pinKey)?.split(':');
    Question? question;
    if (pinned != null && pinned.length == 2 && pinned[0] == today) {
      question = library.question(int.tryParse(pinned[1]) ?? -1);
    }
    if (question == null) {
      question = _pick(_candidates(library, store, settings, now), now, 0);
      if (question != null) prefs.setString(_pinKey, '$today:${question.id}');
    }
    if (question == null) return null;
    return DailyPick(
      question: question,
      written: library.isWrittenByMe(question.id),
      drawsLeft: LocalStore.maxDrawsPerDay - store.drawsToday(now),
    );
  });
});

/// Actions du post-it : tirer une autre question, ou passer celle-ci (« pas aujourd'hui »).
class DailyActions {
  DailyActions(this._ref);

  final Ref _ref;

  Question? _repin({required bool skip}) {
    final library = _ref.read(libraryProvider).valueOrNull;
    final current = _ref.read(dailyPickProvider).valueOrNull?.question;
    if (library == null || current == null) return null;
    final store = _ref.read(localStoreProvider);
    final now = DateTime.now();
    if (skip) {
      store.skipQuestion(current.id);
    } else if (!store.drawAnother(now)) {
      return null;
    }
    final settings = _ref.read(settingsProvider);
    final next = _pick(
      _candidates(library, store, settings, now),
      now,
      store.drawsToday(now) + (skip ? 50 : 0),
      avoid: current.id,
    );
    if (next == null) return null;
    _ref.read(sharedPrefsProvider).setString(_pinKey, '${_today(now)}:${next.id}');
    _ref.invalidate(dailyPickProvider);
    return next;
  }

  Question? drawAnother() => _repin(skip: false);

  Question? skipToday() => _repin(skip: true);
}

final dailyActionsProvider = Provider<DailyActions>(DailyActions.new);
