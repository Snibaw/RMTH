import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' hide Family;
import 'package:shared_preferences/shared_preferences.dart';

import 'providers.dart';

/// Brouillon d'une page, gardé sur le téléphone tant qu'il n'est pas enregistré.
class Draft {
  const Draft(this.text, this.savedAt);

  final String text;
  final DateTime savedAt;
}

/// Tout ce que l'app garde pour elle sur le téléphone (l'API n'a pas de champ pour ça) :
/// brouillons, signets, notes de marge, recherches récentes, tirages du souvenir du jour…
class LocalStore extends ChangeNotifier {
  LocalStore(this._prefs) {
    // La visite précédente sert à repérer les nouveautés ; on la fige pour toute la séance.
    final last = _prefs.getInt(_lastVisitKey);
    previousVisit = last == null ? null : DateTime.fromMillisecondsSinceEpoch(last);
    touchVisit();
  }

  final SharedPreferences _prefs;

  static const _lastVisitKey = 'lastVisit';
  static const _bookmarksKey = 'bookmarks';
  static const _notesKey = 'marginNotes';
  static const _recentKey = 'recentSearches';
  static const _skippedKey = 'skippedQuestions';
  static const _drawKey = 'dailyDraw';
  static const _lastChapterKey = 'lastChapter';
  static const _spineColorsKey = 'spineColors';
  static const _shelfOrderKey = 'shelfOrder';
  static const _stampsKey = 'stampsSeen';
  static const _backupNoteKey = 'backupNoteDismissed';
  static const _onboardingKey = 'onboardingDone';
  static const _seenKey = 'seenAnswers';
  static const _tipsKey = 'tipsSeen';
  static const _candleKey = 'candleShown';
  static const _shelfPagesKey = 'shelfPagesShown';

  static const maxDrawsPerDay = 3;

  // ---------------------------------------------------------------------------
  // Visites et nouveautés
  // ---------------------------------------------------------------------------

  DateTime? previousVisit;

  void touchVisit() => _prefs.setInt(_lastVisitKey, DateTime.now().millisecondsSinceEpoch);

  /// Pages de la famille déjà ouvertes pendant cette séance ou les précédentes (« nouveau » disparaît).
  Set<String> get _seen => {...?_prefs.getStringList(_seenKey)};

  bool isSeen(int answerId, DateTime? updated) => _seen.contains('$answerId@${updated?.millisecondsSinceEpoch}');

  void markSeen(Iterable<(int, DateTime?)> answers) {
    final seen = _seen;
    var changed = false;
    for (final (id, updated) in answers) {
      changed |= seen.add('$id@${updated?.millisecondsSinceEpoch}');
    }
    if (!changed) return;
    final list = seen.toList();
    _prefs.setStringList(_seenKey, list.length > 600 ? list.sublist(list.length - 600) : list);
    notifyListeners();
  }

  bool get onboardingDone => _prefs.getBool(_onboardingKey) ?? false;

  Future<void> setOnboardingDone() async {
    await _prefs.setBool(_onboardingKey, true);
    notifyListeners();
  }

  bool get backupNoteDismissed => _prefs.getBool(_backupNoteKey) ?? false;

  void dismissBackupNote() {
    _prefs.setBool(_backupNoteKey, true);
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Brouillons
  // ---------------------------------------------------------------------------

  static String _draftKey(int questionId) => 'draft_$questionId';

  Draft? draft(int questionId) {
    final raw = _prefs.getString(_draftKey(questionId));
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return Draft(json['text'] as String, DateTime.fromMillisecondsSinceEpoch(json['at'] as int));
    } catch (_) {
      return null;
    }
  }

  void saveDraft(int questionId, String text) {
    if (text.trim().isEmpty) {
      clearDraft(questionId);
      return;
    }
    _prefs.setString(
      _draftKey(questionId),
      jsonEncode({'text': text, 'at': DateTime.now().millisecondsSinceEpoch}),
    );
  }

  void clearDraft(int questionId) {
    _prefs.remove(_draftKey(questionId));
    notifyListeners();
  }

  /// Le brouillon le plus récent, pour « Continuer » sur l'accueil.
  (int, Draft)? get latestDraft {
    (int, Draft)? best;
    for (final key in _prefs.getKeys()) {
      if (!key.startsWith('draft_')) continue;
      final id = int.tryParse(key.substring(6));
      final d = id == null ? null : draft(id);
      if (d == null) continue;
      if (best == null || d.savedAt.isAfter(best.$2.savedAt)) best = (id!, d);
    }
    return best;
  }

  // ---------------------------------------------------------------------------
  // Notes de marge
  // ---------------------------------------------------------------------------

  Map<String, dynamic> get _notes {
    try {
      return jsonDecode(_prefs.getString(_notesKey) ?? '{}') as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  String? marginNote(int answerId) => _notes['$answerId'] as String?;

  void setMarginNote(int answerId, String? note) {
    final notes = _notes;
    if (note == null || note.trim().isEmpty) {
      notes.remove('$answerId');
    } else {
      notes['$answerId'] = note.trim();
    }
    _prefs.setString(_notesKey, jsonEncode(notes));
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Recherches récentes
  // ---------------------------------------------------------------------------

  List<String> get recentSearches => [...?_prefs.getStringList(_recentKey)];

  void addRecentSearch(String query) {
    final q = query.trim();
    if (q.length < 2) return;
    final list = recentSearches..removeWhere((e) => e.toLowerCase() == q.toLowerCase());
    list.insert(0, q);
    _prefs.setStringList(_recentKey, list.take(6).toList());
    notifyListeners();
  }

  void clearRecentSearches() {
    _prefs.remove(_recentKey);
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Souvenir du jour : questions passées et tirages
  // ---------------------------------------------------------------------------

  static String _day(DateTime d) => '${d.year}-${d.month}-${d.day}';

  /// Questions mises de côté (« pas aujourd'hui ») : elles ne reviennent pas avant deux semaines.
  Set<int> skippedQuestions(DateTime now) {
    final out = <int>{};
    for (final entry in _prefs.getStringList(_skippedKey) ?? const <String>[]) {
      final parts = entry.split('@');
      final id = int.tryParse(parts.first);
      final at = parts.length > 1 ? int.tryParse(parts[1]) : null;
      if (id == null || at == null) continue;
      if (now.difference(DateTime.fromMillisecondsSinceEpoch(at)).inDays < 14) out.add(id);
    }
    return out;
  }

  void skipQuestion(int questionId) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final list = [...?_prefs.getStringList(_skippedKey)]..removeWhere((e) => e.startsWith('$questionId@'));
    list.add('$questionId@$now');
    _prefs.setStringList(_skippedKey, list);
    notifyListeners();
  }

  /// Nombre de « une autre question » tirées aujourd'hui.
  int drawsToday(DateTime now) {
    final raw = _prefs.getString(_drawKey);
    if (raw == null) return 0;
    final parts = raw.split('|');
    return parts.first == _day(now) ? int.tryParse(parts.last) ?? 0 : 0;
  }

  bool drawAnother(DateTime now) {
    final count = drawsToday(now);
    if (count >= maxDrawsPerDay) return false;
    _prefs.setString(_drawKey, '${_day(now)}|${count + 1}');
    notifyListeners();
    return true;
  }

  // ---------------------------------------------------------------------------
  // Dernier chapitre ouvert, étagère
  // ---------------------------------------------------------------------------

  int? get lastChapter => _prefs.getInt(_lastChapterKey);

  void setLastChapter(int categoryId) => _prefs.setInt(_lastChapterKey, categoryId);

  int? spineColor(int familyId) {
    try {
      return (jsonDecode(_prefs.getString(_spineColorsKey) ?? '{}') as Map<String, dynamic>)['$familyId'] as int?;
    } catch (_) {
      return null;
    }
  }

  void setSpineColor(int familyId, int colorValue) {
    Map<String, dynamic> map;
    try {
      map = jsonDecode(_prefs.getString(_spineColorsKey) ?? '{}') as Map<String, dynamic>;
    } catch (_) {
      map = {};
    }
    map['$familyId'] = colorValue;
    _prefs.setString(_spineColorsKey, jsonEncode(map));
    notifyListeners();
  }

  List<int> get shelfOrder => [...?_prefs.getStringList(_shelfOrderKey)?.map(int.tryParse).whereType<int>()];

  void setShelfOrder(List<int> ids) {
    _prefs.setStringList(_shelfOrderKey, [for (final id in ids) '$id']);
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Timbres déjà tamponnés (pour n'animer que les nouveaux)
  // ---------------------------------------------------------------------------

  Set<String> get stampsSeen => {...?_prefs.getStringList(_stampsKey)};

  void markStampsSeen(Iterable<String> ids) {
    final seen = stampsSeen..addAll(ids);
    _prefs.setStringList(_stampsKey, seen.toList());
  }

  // ---------------------------------------------------------------------------
  // Gamification : petits post-it déjà lus, bougie et volume déjà vus (pour n'animer que ce qui change)
  // ---------------------------------------------------------------------------

  bool tipSeen(String id) => _prefs.getStringList(_tipsKey)?.contains(id) ?? false;

  void markTipSeen(String id) {
    _prefs.setStringList(_tipsKey, {...?_prefs.getStringList(_tipsKey), id}.toList());
    notifyListeners();
  }

  /// Dernière série affichée par la bougie de l'accueil.
  int get candleShown => _prefs.getInt(_candleKey) ?? 0;
  set candleShown(int days) => _prefs.setInt(_candleKey, days);

  /// Nombre de pages de son volume au dernier passage sur l'étagère.
  int get shelfPagesShown => _prefs.getInt(_shelfPagesKey) ?? -1;
  set shelfPagesShown(int pages) => _prefs.setInt(_shelfPagesKey, pages);

  /// Efface tout ce qui est propre au lecteur (changement de livre).
  Future<void> clearReaderData() async {
    for (final key in _prefs.getKeys().toList()) {
      if (key.startsWith('draft_') ||
          {_bookmarksKey, _notesKey, _recentKey, _skippedKey, _drawKey, _lastChapterKey, _stampsKey, _seenKey, _backupNoteKey, _candleKey, _shelfPagesKey}
              .contains(key)) {
        await _prefs.remove(key);
      }
    }
    notifyListeners();
  }
}

final localStoreProvider = ChangeNotifierProvider<LocalStore>((ref) => LocalStore(ref.watch(sharedPrefsProvider)));
