part of '../rmth_api.dart';

/// Catalogue des chapitres et des questions.
mixin _CatalogApi on _ApiCore {
  // ---------------------------------------------------------------------------
  // Catalogue
  // ---------------------------------------------------------------------------

  /// Le catalogue n'est retéléchargé que si sa version a changé sur le serveur.
  Future<T> _catalogRead<T>(
      String key, String version, Future<Object?> Function() fetch, T Function(Object? json) parse) async {
    final cache = _cache;
    final cached = cache?.getString('cache_$key');
    if (version.isNotEmpty && cached != null && cache?.getString('catalog_version_$key') == version) {
      return parse(await _ApiCore._decode(cached));
    }
    final result = await _read(key, fetch, parse);
    if (version.isNotEmpty) await cache?.setString('catalog_version_$key', version);
    return result;
  }

  Future<List<Category>> getCategories({String version = ''}) => _catalogRead(
        'categories',
        version,
        () => _db.from('categories').select().order('position').order('id'),
        (json) => asJsonList(json).map(Category.fromJson).toList(),
      );

  Future<List<Question>> getQuestions({String version = ''}) => _catalogRead(
        'questions',
        version,
        () => _db.from('questions').select().order('position').order('id'),
        (json) => asJsonList(json).map(Question.fromJson).toList(),
      );

  /// La question de la semaine, commune à tous (publiée par le serveur chaque lundi).
  Future<WeeklyQuestion?> getWeeklyQuestion() => _read(
        'weekly_question',
        () => _db.rpc('weekly_question'),
        (json) {
          final rows = asJsonList(json);
          return rows.isEmpty ? null : WeeklyQuestion.fromJson(rows.first);
        },
      );

  /// Proposer une question : l'administrateur l'accepte (elle rejoint la file) ou la refuse.
  Future<void> suggestQuestion(String text, int categoryId) => _guard(() => _db.rpc('suggest_question',
      params: {'p_text': text, 'p_lang': I18n.code, 'p_category_id': categoryId}));

  /// Questions du catalogue marquées « je ne suis pas concerné ».
  Future<Set<int>> getSkippedQuestions() => _read(
        'skipped_$myId',
        () => _db.from('skipped_questions').select('question_id').eq('user_id', myId),
        (json) => {for (final r in asJsonList(json)) asInt(r['question_id'])},
      );

  Future<void> setSkipped(int questionId, bool skipped) async {
    final id = myId;
    await _guard(() => skipped
        ? _db.from('skipped_questions').upsert({'user_id': id, 'question_id': questionId})
        : _db.from('skipped_questions').delete().eq('user_id', id).eq('question_id', questionId));
  }
}
