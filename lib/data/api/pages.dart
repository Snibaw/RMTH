part of '../rmth_api.dart';

/// Pages du livre (synchronisées par différences) et brouillons.
mixin _PagesApi on _ApiCore {
  // ---------------------------------------------------------------------------
  // Pages
  // ---------------------------------------------------------------------------

  /// Mes pages et celles de mes familles (le serveur filtre).
  /// Pages lisibles, synchronisées par différences : on ne redemande que les pages modifiées
  /// depuis la dernière fois (updated_at), plus celles devenues lisibles sans être modifiées
  /// (capsule ouverte, nouvelle famille) ; celles qui ne sont plus lisibles sont retirées.
  /// Le serveur ne renvoie pas plus de 1 000 lignes d'un coup : on lit par tranches.
  Future<List<Answer>> getAnswers() {
    final key = 'answers_$myId';
    return _read(key, () => _syncAnswers(key), (json) => asJsonList(json).map(Answer.fromJson).toList());
  }

  Future<Object?> _syncAnswers(String key) async {
    final cachedText = _cache?.getString('cache_$key');
    List<Json> cached = const [];
    if (cachedText != null) {
      try {
        cached = [for (final r in asJsonList(await _ApiCore._decode(cachedText))) r];
      } catch (e) {
        AppLog.warn('Copie locale des pages illisible', e);
      }
    }
    // Première fois (ou copie illisible) : tout lire.
    if (cached.isEmpty) return _allRows(() => _db.from('answers').select(Answer.columns).order('id'));

    DateTime? newest;
    for (final r in cached) {
      final d = asDate(r['updated_at']);
      if (d != null && (newest == null || d.isAfter(newest))) newest = d;
    }
    // Deux minutes de marge pour les horloges et les écritures concurrentes.
    final since = (newest ?? DateTime.fromMillisecondsSinceEpoch(0)).subtract(const Duration(minutes: 2));

    final ids = {
      for (final r in await _allRows(() => _db.from('answers').select('id').order('id'))) asInt((r as Map)['id']),
    };
    final changed = await _allRows(
        () => _db.from('answers').select(Answer.columns).gt('updated_at', since.toUtc().toIso8601String()).order('id'));
    final byId = <int, Object?>{
      for (final r in cached)
        if (ids.contains(asInt(r['id']))) asInt(r['id']): r,
      for (final r in changed) asInt((r as Map)['id']): r,
    };
    final missing = ids.where((id) => !byId.containsKey(id)).toList();
    for (var i = 0; i < missing.length; i += 200) {
      final part = missing.sublist(i, math.min(i + 200, missing.length));
      for (final r in await _db.from('answers').select(Answer.columns).inFilter('id', part)) {
        byId[asInt(r['id'])] = r;
      }
    }
    return byId.values.toList();
  }

  /// Questions posées à mes familles, et celles que je me suis posées.
  Future<List<Question>> getCustomQuestions() => _read(
        'custom_questions_$myId',
        () => _allRows(() => _db.from('custom_questions').select().order('created_at').order('id')),
        (json) => asJsonList(json).map(Question.custom).toList(),
      );

  /// Une question qu'on se pose à soi-même (ou à un livre qu'on tient pour un proche).
  Future<void> askQuestion(UserId targetId, String text) =>
      _guard(() => _db.from('custom_questions').insert({'target_id': targetId, 'text': text.trim()}));

  /// Une question posée à une ou plusieurs de mes familles.
  Future<void> askFamilies(List<int> familyIds, String text) =>
      _guard(() => _db.from('custom_questions').insert({'family_ids': familyIds, 'text': text.trim()}));

  Future<void> deleteCustomQuestion(int customId) =>
      _guard(() => _db.from('custom_questions').delete().eq('id', customId));

  /// Écrit ou remplace ma page pour [questionId] ; renvoie son id.
  /// [toldAloud] : page racontée à voix haute (son enregistrement remplace le texte).
  Future<int> saveAnswer(
    int questionId,
    String text, {
    PageDetails details = const PageDetails(),
    bool toldAloud = false,
  }) async {
    final id = myId;
    final custom = questionId < 0;
    final row = <String, Object?>{
      'user_id': id,
      if (custom) 'custom_question_id': -questionId else 'question_id': questionId,
      'text': toldAloud ? '' : text,
      'told_aloud': toldAloud,
      'deleted_at': null,
      ...details.toJson(),
    };
    final saved = await _guard(() => _db
        .from('answers')
        .upsert(row, onConflict: custom ? 'user_id,custom_question_id' : 'user_id,question_id')
        .select('id')
        .single());
    return asInt(saved['id']);
  }

  /// Met la page à la corbeille (effacée pour de bon au bout de 30 jours).
  Future<String?> deleteAnswer(int answerId) async {
    await _guard(
        () => _db.from('answers').update({'deleted_at': DateTime.now().toUtc().toIso8601String()}).eq('id', answerId));
    return null;
  }

  Future<void> restoreAnswer(int answerId) =>
      _guard(() => _db.from('answers').update({'deleted_at': null}).eq('id', answerId));

  Future<void> purgeAnswer(int answerId) => _guard(() => _db.from('answers').delete().eq('id', answerId));

  /// Met toutes mes pages à la corbeille, renvoie leur nombre.
  Future<int> deleteAllMyAnswers() async {
    final id = myId;
    final rows = await _guard(() => _db
        .from('answers')
        .update({'deleted_at': DateTime.now().toUtc().toIso8601String()})
        .eq('user_id', id)
        .isFilter('deleted_at', null)
        .select('id'));
    return rows.length;
  }

  // ---------------------------------------------------------------------------
  // Brouillons sur le serveur
  // ---------------------------------------------------------------------------

  Future<List<ServerDraft>> getDrafts() => _read(
        'drafts_$myId',
        () => _db.from('drafts').select('question_key, text, updated_at'),
        (json) => asJsonList(json).map(ServerDraft.fromJson).toList(),
      );

  Future<void> saveDraft(int questionId, String text) => _guard(
        () => text.trim().isEmpty
            ? _db.from('drafts').delete().eq('user_id', myId).eq('question_key', questionId)
            : _db.from('drafts').upsert({
                'user_id': myId,
                'question_key': questionId,
                'text': text,
                'updated_at': DateTime.now().toUtc().toIso8601String(),
              }),
        silent: true,
      );
}
