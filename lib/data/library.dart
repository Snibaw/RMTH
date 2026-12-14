import 'dart:ui' show Color;

import 'models/models.dart';
import '../core/i18n/i18n.dart';

/// Vue agrégée du « livre » : catalogue, réponses visibles, familles et lecteur courant.
/// Toutes les règles métier (pages, progression…) sont ici.
class Library {
  Library({
    required List<Category> categories,
    required List<Question> questions,
    required List<Answer> answers,
    required this.families,
    required this.me,
    List<Question> customQuestions = const [],
    this.skipped = const {},
  })  : _allCategories = categories,
        _customQuestions = customQuestions {
    final allCategories = [
      // Toutes les questions pour tout le monde : plus de packs ni de profil de questions.
      ...categories,
      if (customQuestions.any((q) => q.isFamilyQuestion)) familyAskCategory,
      if (customQuestions.any((q) => !q.isFamilyQuestion && q.targetId == me.id)) customCategory,
    ];
    for (final category in _allCategories) {
      _categoriesById[category.id] = category;
    }
    _categoriesById[Category.customId] = customCategory;
    _categoriesById[Category.familyAskId] = familyAskCategory;
    for (final category in allCategories) {
      _questionsByCategory[category.id] = [];
    }
    for (final question in [...questions, ...customQuestions]) {
      // Une question sans chapitre connu est ignorée.
      if (!question.isCustom && !_categoriesById.containsKey(question.categoryId)) continue;
      _questionsById[question.id] = question;
      // Les questions qu'un proche s'est posées restent hors des chapitres (leurs pages se lisent quand même).
      if (question.isCustom && !question.isFamilyQuestion && question.targetId != me.id) continue;
      // La question de la semaine ne rejoint son chapitre qu'à la fin de sa semaine (le lundi suivant).
      if (!question.isListed) continue;
      _questionsByCategory[question.categoryId]?.add(question);
    }
    // Un chapitre sans question (« Questions de la semaine » au début) n'apparaît pas.
    this.categories = List.unmodifiable([
      for (final c in allCategories)
        if (_questionsByCategory[c.id]!.isNotEmpty) c,
    ]);
    // L'ordre des pages suit l'ordre des chapitres, puis celui des questions.
    this.questions = [for (final c in this.categories) ..._questionsByCategory[c.id]!];
    for (var i = 0; i < this.questions.length; i++) {
      _pageNumbers[this.questions[i].id] = i + 1;
    }

    final known = answers.where((a) => _questionsById.containsKey(a.questionId)).toList();
    trash = known.where((a) => a.isDeleted && a.userId == me.id).toList()
      ..sort((a, b) => b.deletedAt!.compareTo(a.deletedAt!));
    this.answers = known.where((a) => !a.isDeleted).toList();
    for (final answer in this.answers) {
      (_answersByQuestion[answer.questionId] ??= []).add(answer);
    }
    for (final list in _answersByQuestion.values) {
      list.sort((a, b) => _dateOf(a).compareTo(_dateOf(b)));
    }

    _people[me.id] = me;
    for (final family in families) {
      for (final member in family.members) {
        if (member.id != me.id) _people[member.id] = member;
      }
    }
  }

  final List<Category> _allCategories;
  final List<Question> _customQuestions;

  /// Questions marquées « je ne suis pas concerné » par le lecteur courant :
  /// comptées comme faites dans sa progression, mais sans page écrite.
  final Set<int> skipped;

  /// Mes pages mises à la corbeille (les plus récentes d'abord).
  late final List<Answer> trash;

  static Category get customCategory => Category(id: Category.customId, title: tr('Questions sur mesure'), iconTitle: 'Questions sur mesure', color: Color(0xFFB0643C));
  static Category get familyAskCategory => Category(id: Category.familyAskId, title: tr('La famille demande'), iconTitle: 'La famille demande', color: Color(0xFF8A5A9E));

  /// Questions posées à mes familles par d'autres, auxquelles [userId] n'a pas encore répondu
  /// (ni marquées « pas concerné »).
  List<Question> pendingQuestionsFor(UserId userId) => [
        for (final q in _customQuestions)
          if (q.isFamilyQuestion && q.askerId != userId && !skipped.contains(q.id) &&
              !answersFor(q.id).any((a) => a.userId == userId))
            q,
      ];

  /// Questions que [userId] a posées à ses familles.
  List<Question> familyQuestionsAskedBy(UserId userId) =>
      [for (final q in _customQuestions) if (q.isFamilyQuestion && q.askerId == userId) q];

  /// « Martin », « Martin » et « Durand »… : les familles (que je connais) à qui la question est posée.
  String familiesLabel(Question q) {
    final names = [
      for (final id in q.familyIds)
        if (families.where((f) => f.id == id).firstOrNull case final f?) '« ${f.name} »',
    ];
    if (names.isEmpty) return tr('la famille');
    if (names.length == 1) return names.first;
    return '${names.sublist(0, names.length - 1).join(', ')} et ${names.last}';
  }

  /// Pages qui parlent de [userId] (mentions).
  List<Answer> pagesMentioning(UserId userId) =>
      answers.where((a) => a.mentions.contains(userId) && a.userId != userId).toList()
        ..sort((a, b) => _dateOf(b).compareTo(_dateOf(a)));

  /// Pages datées de [userId], dans l'ordre de la vie.
  List<Answer> timelineOf(UserId userId) =>
      answersBy(userId).where((a) => a.memoryYear != null).toList()..sort((a, b) => a.memoryYear!.compareTo(b.memoryYear!));

  /// Lieux cités par [userId], avec leurs pages.
  Map<String, List<Answer>> placesOf(UserId userId) {
    final map = <String, List<Answer>>{};
    for (final a in answersBy(userId)) {
      final place = a.memoryPlace.trim();
      if (place.isNotEmpty) (map[place] ??= []).add(a);
    }
    return map;
  }

  /// Anniversaires des proches dans les [days] prochains jours : (personne, date, jours restants).
  List<(Person, DateTime, int)> upcomingBirthdays(DateTime now, {int days = 30}) {
    final today = DateTime(now.year, now.month, now.day);
    final result = <(Person, DateTime, int)>[];
    for (final p in knownPeople) {
      final b = p.birthday;
      if (b == null) continue;
      var next = DateTime(today.year, b.month, b.day);
      if (next.isBefore(today)) next = DateTime(today.year + 1, b.month, b.day);
      final left = next.difference(today).inDays;
      if (left <= days) result.add((p, next, left));
    }
    result.sort((a, b) => a.$3.compareTo(b.$3));
    return result;
  }

  late final List<Category> categories;
  late final List<Question> questions;
  late final List<Answer> answers;
  final List<Family> families;
  final Person me;

  final _categoriesById = <int, Category>{};
  final _questionsById = <int, Question>{};
  final _questionsByCategory = <int, List<Question>>{};
  final _answersByQuestion = <int, List<Answer>>{};
  final _pageNumbers = <int, int>{};
  final _people = <UserId, Person>{};

  static DateTime _dateOf(Answer a) => a.lastUpdated ?? DateTime.fromMillisecondsSinceEpoch(0);

  // Catalogue
  Category? category(int id) => _categoriesById[id];
  Question? question(int id) => _questionsById[id];
  Category? categoryOf(Question q) => _categoriesById[q.categoryId];
  List<Question> questionsOf(int categoryId) => _questionsByCategory[categoryId] ?? const [];
  int chapterNumber(int categoryId) => categories.indexWhere((c) => c.id == categoryId) + 1;
  int pageNumber(int questionId) => _pageNumbers[questionId] ?? 0;
  int get totalPages => questions.length;

  // Réponses
  List<Answer> answersFor(int questionId) => _answersByQuestion[questionId] ?? const [];

  Answer? myAnswerFor(int questionId) {
    for (final answer in answersFor(questionId)) {
      if (answer.userId == me.id) return answer;
    }
    return null;
  }

  List<Answer> othersAnswersFor(int questionId) =>
      answersFor(questionId).where((a) => a.userId != me.id).toList();

  bool isWrittenByMe(int questionId) => myAnswerFor(questionId) != null;

  /// « Je ne suis pas concerné » (et pas de page écrite).
  bool isSkippedByMe(int questionId) => skipped.contains(questionId) && !isWrittenByMe(questionId);

  /// Question faite : page écrite, ou marquée « pas concerné ».
  bool isDoneByMe(int questionId) => isWrittenByMe(questionId) || skipped.contains(questionId);

  int get myDoneCount => questions.where((q) => isDoneByMe(q.id)).length;

  int get myPagesCount => answers.where((a) => a.userId == me.id).length;

  int pagesWrittenBy(UserId userId) => answers.where((a) => a.userId == userId).length;

  int myPagesIn(int categoryId) => questionsOf(categoryId).where((q) => isDoneByMe(q.id)).length;

  double myProgressIn(int categoryId) {
    final total = questionsOf(categoryId).length;
    return total == 0 ? 0 : myPagesIn(categoryId) / total;
  }

  double get myProgress => totalPages == 0 ? 0 : myDoneCount / totalPages;

  List<Person> authorsOf(int questionId) {
    final seen = <UserId>{};
    return [
      for (final a in answersFor(questionId))
        if (seen.add(a.userId)) person(a.userId),
    ];
  }

  List<Answer> latestAnswers({UserId? userId, int? familyId, int limit = 20}) {
    Iterable<Answer> source = answers;
    if (userId != null) source = source.where((a) => a.userId == userId);
    if (familyId != null) {
      final ids = memberIdsOf(familyId);
      source = source.where((a) => ids.contains(a.userId));
    }
    final sorted = source.toList()..sort((a, b) => _dateOf(b).compareTo(_dateOf(a)));
    return sorted.take(limit).toList();
  }

  List<Answer> search(String query, {int limit = 50}) {
    final needle = _normalize(query);
    if (needle.isEmpty) return latestAnswers(limit: limit);
    final results = answers.where((a) {
      final q = question(a.questionId);
      return _normalize(a.text).contains(needle) ||
          (q != null && _normalize(q.fullTitle).contains(needle)) ||
          _normalize(person(a.userId).displayName).contains(needle);
    }).toList()
      ..sort((a, b) => _dateOf(b).compareTo(_dateOf(a)));
    return results.take(limit).toList();
  }

  static String _normalize(String input) {
    const from = 'àâäáãåçéèêëíìîïñóòôöõúùûüýÿœæ';
    const to = 'aaaaaaceeeeiiiinooooouuuuyyoa';
    final buffer = StringBuffer();
    for (final char in input.toLowerCase().trim().split('')) {
      final index = from.indexOf(char);
      buffer.write(index >= 0 ? to[index] : char);
    }
    return buffer.toString();
  }

  // Personnes et familles
  Person person(UserId id) => _people[id] ?? Person.unknown(id);

  List<Person> get knownPeople => _people.values.toList();

  Family? family(int id) {
    for (final f in families) {
      if (f.id == id) return f;
    }
    return null;
  }

  Set<UserId> memberIdsOf(int familyId) => {...?family(familyId)?.members.map((m) => m.id)};

  int pagesInFamily(int familyId) {
    final ids = memberIdsOf(familyId);
    return answers.where((a) => ids.contains(a.userId)).length;
  }

  // ---------------------------------------------------------------------------
  // Petits calculs pour l'accueil, le profil et les familles
  // ---------------------------------------------------------------------------

  List<Answer> answersBy(UserId userId) => answers.where((a) => a.userId == userId).toList();

  /// Jours d'affilée avec au moins une page écrite, en comptant aujourd'hui ou hier.
  int streakOf(UserId userId, DateTime now) => streakInfoOf(userId, now).days;

  /// La série (la « bougie ») : jours d'affilée avec au moins une page écrite, en comptant
  /// aujourd'hui ou hier. Un jour d'oubli par semaine (lundi → dimanche) est pardonné :
  /// c'est le marque-page de secours. [saved] donne les jours sauvés ainsi.
  StreakInfo streakInfoOf(UserId userId, DateTime now) {
    final days = <DateTime>{
      for (final a in answersBy(userId))
        if (a.lastUpdated != null) _dayOf(a.lastUpdated!.toLocal()),
    };
    var day = _dayOf(now);
    if (!days.contains(day)) day = _previousDay(day);
    var count = 0;
    final saved = <DateTime>{};
    final usedWeeks = <DateTime>{};
    while (true) {
      if (days.contains(day)) {
        count++;
      } else {
        // Un seul trou, entouré de jours écrits, et une fois par semaine.
        final before = _previousDay(day);
        final week = weekStartOf(day);
        if (count == 0 || !days.contains(before) || usedWeeks.contains(week)) break;
        usedWeeks.add(week);
        saved.add(day);
      }
      day = _previousDay(day);
    }
    return StreakInfo(count, saved, days);
  }

  static DateTime _previousDay(DateTime d) => DateTime(d.year, d.month, d.day - 1);

  /// Lundi de la semaine du jour donné.
  static DateTime weekStartOf(DateTime d) => DateTime(d.year, d.month, d.day - (d.weekday - 1));

  static DateTime _dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Pages de la famille écrites le même jour, une année précédente.
  List<Answer> onThisDay(DateTime now) => answers.where((a) {
        final d = a.lastUpdated?.toLocal();
        return d != null && d.year < now.year && d.month == now.month && d.day == now.day;
      }).toList();

  /// Une phrase tirée d'une page de la famille, la même toute la journée.
  (String, Answer)? quoteOfTheDay(DateTime now) {
    final pool = answers.where((a) => a.userId != me.id).toList();
    final source = pool.isNotEmpty ? pool : answers;
    final sentences = <(String, Answer)>[];
    for (final a in source) {
      for (final s in a.text.split(RegExp(r'(?<=[.!?…])\s+'))) {
        final t = s.trim();
        if (t.length >= 40 && t.length <= 170) sentences.add((t, a));
      }
    }
    if (sentences.isEmpty) return null;
    final day = DateTime.utc(now.year, now.month, now.day).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
    return sentences[(day * 31) % sentences.length];
  }

  /// Questions de la semaine auxquelles on a répondu (un timbre daté chacune), de la plus ancienne à la plus récente.
  List<Question> weeklyQuestionsAnsweredBy(UserId userId) {
    final list = [
      for (final a in answersBy(userId))
        if (question(a.questionId)?.availableFrom != null) question(a.questionId)!,
    ]..sort((a, b) => a.availableFrom!.compareTo(b.availableFrom!));
    return list;
  }

  /// Rang de la page parmi les pages de la personne, de la plus longue (1) à la plus courte.
  int lengthRankOf(UserId userId, int questionId) {
    final mine = answersBy(userId)..sort((a, b) => _words(b.text).compareTo(_words(a.text)));
    final i = mine.indexWhere((a) => a.questionId == questionId);
    return i < 0 ? 0 : i + 1;
  }

  int wordsWrittenBy(UserId userId) => answersBy(userId).fold(0, (sum, a) => sum + _words(a.text));

  static int _words(String text) => RegExp(r"[\p{L}\p{N}'’-]+", unicode: true).allMatches(text).length;

  Answer? longestAnswerOf(UserId userId) {
    Answer? best;
    for (final a in answersBy(userId)) {
      if (best == null || a.text.length > best.text.length) best = a;
    }
    return best;
  }

  Answer? firstAnswerOf(UserId userId) {
    final list = answersBy(userId)..sort((a, b) => _dateOf(a).compareTo(_dateOf(b)));
    return list.isEmpty ? null : list.first;
  }

  /// Chapitre où le lecteur a écrit le plus de pages.
  Category? favoriteChapterOf(UserId userId) {
    final counts = <int, int>{};
    for (final a in answersBy(userId)) {
      final q = question(a.questionId);
      if (q != null) counts[q.categoryId] = (counts[q.categoryId] ?? 0) + 1;
    }
    if (counts.isEmpty) return null;
    final best = counts.entries.reduce((a, b) => a.value >= b.value ? a : b);
    return category(best.key);
  }

  bool isChapterComplete(int categoryId) {
    final qs = questionsOf(categoryId);
    return qs.isNotEmpty && qs.every((q) => isDoneByMe(q.id));
  }

  // Familles

  /// Questions auxquelles au moins un membre de la famille a répondu, par chapitre.
  int familyAnsweredIn(int familyId, int categoryId) {
    final ids = memberIdsOf(familyId);
    return questionsOf(categoryId).where((q) => answersFor(q.id).any((a) => ids.contains(a.userId))).length;
  }

  /// Questions sans aucune réponse dans la famille.
  List<Question> unansweredInFamily(int familyId) {
    final ids = memberIdsOf(familyId);
    return questions.where((q) => !answersFor(q.id).any((a) => ids.contains(a.userId))).toList();
  }

  /// Le membre qui a le plus écrit ces 30 derniers jours (au moins deux pages).
  (Person, int)? mostActiveThisMonth(int familyId, DateTime now) {
    final since = now.subtract(const Duration(days: 30));
    final counts = <UserId, int>{};
    for (final a in answers) {
      if (!memberIdsOf(familyId).contains(a.userId)) continue;
      if (a.lastUpdated == null || a.lastUpdated!.isBefore(since)) continue;
      counts[a.userId] = (counts[a.userId] ?? 0) + 1;
    }
    if (counts.isEmpty) return null;
    final best = counts.entries.reduce((a, b) => a.value >= b.value ? a : b);
    return best.value < 2 ? null : (person(best.key), best.value);
  }

  DateTime? lastActivityIn(int familyId) {
    final list = latestAnswers(familyId: familyId, limit: 1);
    return list.isEmpty ? null : list.first.lastUpdated;
  }

  /// Toutes les pages d'une famille, dans l'ordre du livre (chapitres puis questions), pour la lecture suivie.
  List<Answer> familyBook(int familyId) {
    final ids = memberIdsOf(familyId);
    return [
      for (final q in questions)
        ...answersFor(q.id).where((a) => ids.contains(a.userId)),
    ];
  }

  /// Mots qui reviennent le plus (prénoms, lieux : mots avec majuscule hors début de phrase).
  List<(String, int)> wordCloud({int? familyId, int limit = 24}) {
    final ids = familyId == null ? null : memberIdsOf(familyId);
    final counts = <String, int>{};
    const stop = {'Je', 'Il', 'Elle', 'On', 'Nous', 'Vous', 'Ils', 'Elles', 'Le', 'La', 'Les', 'Un', 'Une', 'Et', 'Mais',
      'Puis', 'Quand', 'Ce', 'Ça', 'Cette', 'Mon', 'Ma', 'Mes', 'En', 'Au', 'De', 'Des', 'Du', 'À', 'Dans', 'Pour', 'Avec',
      // Anglais
      'The', 'And', 'But', 'When', 'Then', 'This', 'That', 'With', 'From', 'They', 'She', 'You', 'Our', 'His', 'Her',
      'Their', 'There', 'What', 'After', 'Before', 'For', 'Was', 'Were', 'Have', 'Had', 'Not', 'One', 'All'};
    for (final a in answers) {
      if (ids != null && !ids.contains(a.userId)) continue;
      final words = a.text.split(RegExp(r'\s+'));
      for (var i = 1; i < words.length; i++) {
        final prev = words[i - 1];
        if (prev.endsWith('.') || prev.endsWith('!') || prev.endsWith('?')) continue;
        final w = words[i].replaceAll(RegExp(r"[^\p{L}'-]", unicode: true), '');
        if (w.length < 3 || stop.contains(w)) continue;
        final first = w[0];
        if (first != first.toUpperCase() || first == first.toLowerCase()) continue;
        counts[w] = (counts[w] ?? 0) + 1;
      }
    }
    final list = counts.entries.where((e) => e.value >= 2).map((e) => (e.key, e.value)).toList()
      ..sort((a, b) => b.$2.compareTo(a.$2));
    return list.take(limit).toList();
  }
}

/// La bougie : jours d'affilée, jours sauvés par le marque-page de secours, et jours écrits.
class StreakInfo {
  const StreakInfo(this.days, this.saved, this.written);

  final int days;
  final Set<DateTime> saved;
  final Set<DateTime> written;
}

/// Rangs d'écrivain, d'après le nombre de pages écrites : chaque rang ajoute une dorure au volume.
abstract final class WriterRank {
  static List<(int, String)> get steps => [(0, tr('Apprenti conteur')), (10, tr('Conteur')), (50, tr('Mémorialiste')), (150, tr('Grand chroniqueur'))];

  /// Indice du rang (0 à 3).
  static int indexFor(int pages) => steps.lastIndexWhere((s) => pages >= s.$1).clamp(0, steps.length - 1);

  static String nameFor(int pages) => steps[indexFor(pages)].$2;

  /// Prochain rang : (pages qu'il faut, nom), ou null au plus haut rang.
  static (int, String)? nextFor(int pages) {
    final i = indexFor(pages);
    return i + 1 < steps.length ? steps[i + 1] : null;
  }

  /// Avancée vers le prochain rang (0 à 1).
  static double progressFor(int pages) {
    final i = indexFor(pages);
    if (i + 1 >= steps.length) return 1;
    final from = steps[i].$1, to = steps[i + 1].$1;
    return ((pages - from) / (to - from)).clamp(0.0, 1.0);
  }
}
