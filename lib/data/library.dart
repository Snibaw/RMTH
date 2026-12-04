import 'models/models.dart';

/// Vue agrégée du « livre » : catalogue, réponses visibles, familles et lecteur courant.
/// Toutes les règles métier (pages, progression, question du jour…) sont ici.
class Library {
  Library({
    required List<Category> categories,
    required List<Question> questions,
    required List<Answer> answers,
    required this.families,
    required this.me,
  }) : categories = List.unmodifiable(categories) {
    for (final category in this.categories) {
      _categoriesById[category.id] = category;
      _questionsByCategory[category.id] = [];
    }
    for (final question in questions) {
      final bucket = _questionsByCategory[question.categoryId];
      if (bucket == null) continue;
      bucket.add(question);
      _questionsById[question.id] = question;
    }
    // L'ordre des pages suit l'ordre des chapitres, puis celui des questions.
    this.questions = [for (final c in this.categories) ..._questionsByCategory[c.id]!];
    for (var i = 0; i < this.questions.length; i++) {
      _pageNumbers[this.questions[i].id] = i + 1;
    }

    this.answers = answers.where((a) => _questionsById.containsKey(a.questionId)).toList();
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

  final List<Category> categories;
  late final List<Question> questions;
  late final List<Answer> answers;
  final List<Family> families;
  final Person me;

  final _categoriesById = <int, Category>{};
  final _questionsById = <int, Question>{};
  final _questionsByCategory = <int, List<Question>>{};
  final _answersByQuestion = <int, List<Answer>>{};
  final _pageNumbers = <int, int>{};
  final _people = <int, Person>{};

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

  int get myPagesCount => answers.where((a) => a.userId == me.id).length;

  int pagesWrittenBy(int userId) => answers.where((a) => a.userId == userId).length;

  int myPagesIn(int categoryId) => questionsOf(categoryId).where((q) => isWrittenByMe(q.id)).length;

  double myProgressIn(int categoryId) {
    final total = questionsOf(categoryId).length;
    return total == 0 ? 0 : myPagesIn(categoryId) / total;
  }

  double get myProgress => totalPages == 0 ? 0 : myPagesCount / totalPages;

  List<Person> authorsOf(int questionId) {
    final seen = <int>{};
    return [
      for (final a in answersFor(questionId))
        if (seen.add(a.userId)) person(a.userId),
    ];
  }

  /// Une question non écrite par le lecteur, stable pour toute la journée.
  Question? dailyQuestion(DateTime now) {
    final unwritten = questions.where((q) => !isWrittenByMe(q.id)).toList();
    if (unwritten.isEmpty) return null;
    final day = DateTime.utc(now.year, now.month, now.day).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
    return unwritten[day % unwritten.length];
  }

  List<Answer> latestAnswers({int? userId, int? familyId, int limit = 20}) {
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
  Person person(int id) => _people[id] ?? Person.unknown(id);

  List<Person> get knownPeople => _people.values.toList();

  Family? family(int id) {
    for (final f in families) {
      if (f.id == id) return f;
    }
    return null;
  }

  Set<int> memberIdsOf(int familyId) => {...?family(familyId)?.members.map((m) => m.id)};

  int pagesInFamily(int familyId) {
    final ids = memberIdsOf(familyId);
    return answers.where((a) => ids.contains(a.userId)).length;
  }
}
