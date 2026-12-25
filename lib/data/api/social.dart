part of '../rmth_api.dart';

/// Réactions, petits mots, photos et voix, activité, capsules et parentés.
mixin _SocialApi on _ApiCore {
  // ---------------------------------------------------------------------------
  // Réactions, petits mots, signalements
  // ---------------------------------------------------------------------------

  Future<List<Reaction>> getReactions() => _read(
        'reactions_$myId',
        () => _allRows(
            () => _db.from('reactions').select('answer_id, user_id, kind').order('answer_id').order('user_id')),
        (json) => asJsonList(json).map(Reaction.fromJson).toList(),
      );

  Future<void> react(int answerId, ReactionKind? kind) => _guard(() => kind == null
      ? _db.from('reactions').delete().eq('answer_id', answerId).eq('user_id', myId)
      : _db.from('reactions').upsert({'answer_id': answerId, 'user_id': myId, 'kind': kind.name}));

  Future<List<CommentReaction>> getCommentReactions() => _read(
        'comment_reactions_$myId',
        () => _allRows(() => _db
            .from('comment_reactions')
            .select('comment_id, user_id, kind')
            .order('comment_id')
            .order('user_id')),
        (json) => asJsonList(json).map(CommentReaction.fromJson).toList(),
      );

  Future<void> reactToComment(int commentId, ReactionKind? kind) => _guard(() => kind == null
      ? _db.from('comment_reactions').delete().eq('comment_id', commentId).eq('user_id', myId)
      : _db.from('comment_reactions').upsert({'comment_id': commentId, 'user_id': myId, 'kind': kind.name}));

  Future<List<PageComment>> getComments() => _read(
        'comments_$myId',
        () => _allRows(() => _db.from('comments').select().order('created_at').order('id')),
        (json) => asJsonList(json).map(PageComment.fromJson).toList(),
      );

  Future<void> addComment(int answerId, String text, {int? replyTo}) => _guard(() => _db
      .from('comments')
      .insert({'answer_id': answerId, 'text': text.trim(), if (replyTo != null) 'reply_to': replyTo}));

  Future<void> deleteComment(int commentId) => _guard(() => _db.from('comments').delete().eq('id', commentId));

  Future<void> report({int? commentId, int? answerId, required String text, String reason = ''}) =>
      _guard(() => _db.from('reports').insert({
            'comment_id': commentId,
            'answer_id': answerId,
            'reported_text': text,
            'reason': reason,
          }));

  // ---------------------------------------------------------------------------
  // Photos et enregistrements
  // ---------------------------------------------------------------------------

  /// Photos et voix lisibles. Celles qui ne le sont plus (page devenue privée, famille quittée,
  /// membre retiré) sont aussi effacées des fichiers gardés sur le téléphone.
  Future<List<MediaItem>> getMedia() async {
    final key = 'media_$myId';
    final before = <String>{};
    final cached = _cache?.getString('cache_$key');
    if (cached != null) {
      try {
        for (final r in asJsonList(await _ApiCore._decode(cached))) {
          before.add(asString(r['path']));
        }
      } catch (_) {}
    }
    final items = await _read(
      key,
      () => _allRows(() => _db.from('media').select().order('answer_id').order('position').order('id')),
      (json) => asJsonList(json).map(MediaItem.fromJson).toList(),
    );
    final now = {for (final m in items) m.path};
    final gone = before.difference(now)..remove('');
    for (final path in gone) {
      try {
        await DefaultCacheManager().removeFile(path);
        _signed.remove(path);
      } catch (e) {
        AppLog.warn('Fichier non retiré du téléphone', e);
      }
    }
    return items;
  }

  /// Fichiers d'une page, lus directement sur le serveur (sans copie locale).
  Future<List<MediaItem>> getMediaOf(int answerId) async {
    final rows = await _guard(() => _db.from('media').select().eq('answer_id', answerId).order('position'));
    return asJsonList(rows).map(MediaItem.fromJson).toList();
  }

  /// Vérifie qu'il reste de la place pour [incoming] octets dans mon livre.
  /// renvoie 'ok', 'full' (limite dépassée) ou 'blocked' (compte suspendu), avec les octets utilisés et la limite.
  Future<MediaSpace> checkMediaSpace(int incoming) async {
    final res = await _guard(() => _db.rpc('request_media_space', params: {'p_incoming': incoming}));
    final data = res is Map ? res : const {};
    return MediaSpace(
      status: data['status'] as String? ?? 'ok',
      used: (data['used'] as num?)?.toInt() ?? 0,
      limit: (data['limit'] as num?)?.toInt() ?? 0,
    );
  }

  /// Envoie un fichier dans le dossier de mon livre ; renvoie son chemin.
  Future<String> uploadFile(Uint8List bytes, {required String extension, required String contentType}) async {
    final folder = myId;
    // Jamais de GPS ni d'autres métadonnées dans une photo envoyée (voir photo_privacy.dart).
    if (contentType.startsWith('image/')) {
      bytes = await stripPhotoMetadata(bytes, quality: 90);
      contentType = 'image/jpeg';
      extension = 'jpg';
    }
    final name = '${DateTime.now().microsecondsSinceEpoch}.$extension';
    final path = '$folder/$name';
    await _guard(() => _db.storage
        .from(RmthApi.mediaBucket)
        .uploadBinary(path, bytes, fileOptions: FileOptions(contentType: contentType, upsert: true)));
    return path;
  }

  Future<void> addMedia(
    int answerId,
    MediaKind kind,
    String path, {
    int? durationMs,
    int position = 0,
    String caption = '',
    int? takenYear,
    List<int>? waveform,
  }) =>
      _guard(() => _db.from('media').insert({
            'answer_id': answerId,
            'user_id': myId,
            'kind': kind.name,
            'path': path,
            'duration_ms': durationMs,
            'position': position,
            if (caption.trim().isNotEmpty) 'caption': caption.trim(),
            if (takenYear != null) 'taken_year': takenYear,
            if (waveform != null && waveform.isNotEmpty) 'waveform': waveform,
          }));

  /// Légende et année d'une photo déjà enregistrée.
  Future<void> updateMedia(String mediaId, {required String caption, int? takenYear}) => _guard(() => _db
      .from('media')
      .update({'caption': caption.trim().isEmpty ? null : caption.trim(), 'taken_year': takenYear}).eq('id', mediaId));

  Future<void> deleteMedia(MediaItem item) async {
    await _guard(() => _db.from('media').delete().eq('id', item.id));
    try {
      await _db.storage.from(RmthApi.mediaBucket).remove([item.path]);
    } catch (e) {
      AppLog.warn('Fichier non effacé', e);
    }
  }

  final _signed = <String, (String, DateTime)>{};

  /// Adresse temporaire (une heure) pour afficher ou écouter un fichier.
  Future<String> fileUrl(String path) async {
    final known = _signed[path];
    if (known != null && known.$2.isAfter(DateTime.now())) return known.$1;
    final url = await _guard(() => _db.storage.from(RmthApi.mediaBucket).createSignedUrl(path, Limits.signedUrlSeconds));
    _signed[path] = (url, DateTime.now().add(Limits.signedUrlReuse));
    return url;
  }

  // ---------------------------------------------------------------------------
  // Fil d'activité, capsules, liens de lecture
  // ---------------------------------------------------------------------------

  Future<List<ActivityEvent>> getActivity({DateTime? since, int limit = 100}) => _read(
        'activity_$myId',
        () => _db.rpc('my_activity', params: {
          'p_since': (since ?? DateTime.now().subtract(const Duration(days: 30))).toUtc().toIso8601String(),
          'p_limit': limit,
        }),
        (json) => asJsonList(json).map(ActivityEvent.fromJson).toList(),
      );

  Future<List<Capsule>> getCapsules() => _read(
        'capsules_$myId',
        () => _db.rpc('sealed_capsules'),
        (json) => asJsonList(json).map(Capsule.fromJson).toList(),
      );

  // ---------------------------------------------------------------------------
  // Parentés
  // ---------------------------------------------------------------------------

  Future<List<Relation>> getRelations() => _read(
        'relations_$myId',
        () => _allRows(() => _db.from('relations').select().order('user_id').order('related_id')),
        (json) => asJsonList(json).map(Relation.fromJson).toList(),
      );

  Future<void> setRelation(UserId relatedId, String relation) => _guard(() => relation.trim().isEmpty
      ? _db.from('relations').delete().eq('user_id', myId).eq('related_id', relatedId)
      : _db.from('relations').upsert({'user_id': myId, 'related_id': relatedId, 'relation': relation.trim()}));
}
