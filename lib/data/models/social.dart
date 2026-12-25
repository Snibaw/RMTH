part of 'models.dart';

// ---------------------------------------------------------------------------
// Nouveautés du back-end Supabase
// ---------------------------------------------------------------------------

/// Réactions possibles sous une page.
enum ReactionKind {
  coeur('❤️', 'J\'adore'),
  rire('😄', 'Ça me fait rire'),
  larme('🥲', 'Ça m\'émeut'),
  merci('🙏', 'Merci'),
  bravo('👏', 'Bravo');

  const ReactionKind(this.emoji, this._label);

  final String emoji;
  final String _label;
  String get label => tr(_label);

  static ReactionKind? fromName(String? name) {
    for (final v in values) {
      if (v.name == name) return v;
    }
    return null;
  }
}

class Reaction {
  const Reaction({required this.answerId, required this.userId, required this.kind});

  factory Reaction.fromJson(Json json) => Reaction(
        answerId: asInt(json['answer_id']),
        userId: asString(json['user_id']),
        kind: ReactionKind.fromName(json['kind']?.toString()) ?? ReactionKind.coeur,
      );

  final int answerId;
  final UserId userId;
  final ReactionKind kind;

  @override
  bool operator ==(Object other) =>
      other is Reaction && other.answerId == answerId && other.userId == userId && other.kind == kind;

  @override
  int get hashCode => Object.hash(answerId, userId, kind);
}

/// Réaction à un post-it (ou à une réponse).
class CommentReaction {
  const CommentReaction({required this.commentId, required this.userId, required this.kind});

  factory CommentReaction.fromJson(Json json) => CommentReaction(
        commentId: asInt(json['comment_id']),
        userId: asString(json['user_id']),
        kind: ReactionKind.fromName(json['kind']?.toString()) ?? ReactionKind.coeur,
      );

  final int commentId;
  final UserId userId;
  final ReactionKind kind;

  @override
  bool operator ==(Object other) =>
      other is CommentReaction && other.commentId == commentId && other.userId == userId && other.kind == kind;

  @override
  int get hashCode => Object.hash(commentId, userId, kind);
}

/// Petit mot sous une page, ou « ma version » du souvenir.
class PageComment {
  const PageComment({
    required this.id,
    required this.answerId,
    required this.userId,
    required this.text,
    this.isVersion = false,
    this.replyTo,
    this.createdAt,
  });

  factory PageComment.fromJson(Json json) => PageComment(
        id: asInt(json['id']),
        answerId: asInt(json['answer_id']),
        userId: asString(json['user_id']),
        text: asString(json['text']),
        isVersion: json['is_version'] == true,
        replyTo: json['reply_to'] == null ? null : asInt(json['reply_to']),
        createdAt: asDate(json['created_at']),
      );

  final int id;
  final int answerId;
  final UserId userId;
  final String text;
  final bool isVersion;

  /// Post-it auquel celui-ci répond (un seul niveau de réponses).
  final int? replyTo;
  final DateTime? createdAt;

  @override
  bool operator ==(Object other) =>
      other is PageComment && other.id == id && other.text == text && other.isVersion == isVersion;

  @override
  int get hashCode => Object.hash(id, text, isVersion);
}

enum MediaKind { photo, audio }

/// Photo ou enregistrement attaché à une page.
class MediaItem {
  const MediaItem({
    required this.id,
    required this.answerId,
    required this.userId,
    required this.kind,
    required this.path,
    this.durationMs,
    this.position = 0,
    this.caption = '',
    this.takenYear,
    this.waveform,
  });

  factory MediaItem.fromJson(Json json) => MediaItem(
        id: asString(json['id']),
        answerId: asInt(json['answer_id']),
        userId: asString(json['user_id']),
        kind: json['kind'] == 'audio' ? MediaKind.audio : MediaKind.photo,
        path: asString(json['path']),
        durationMs: json['duration_ms'] == null ? null : asInt(json['duration_ms']),
        position: asInt(json['position'], 0),
        caption: asString(json['caption']),
        takenYear: json['taken_year'] == null ? null : asInt(json['taken_year']),
        waveform: json['waveform'] is List ? [for (final v in json['waveform'] as List) asInt(v, 0)] : null,
      );

  final String id;
  final int answerId;
  final UserId userId;
  final MediaKind kind;
  final String path;
  final int? durationMs;
  final int position;

  /// Légende et année d'une photo.
  final String caption;
  final int? takenYear;

  /// Forme de l'onde d'un enregistrement (0 à 100), pour le lecteur.
  final List<int>? waveform;

  /// Deux fichiers sont égaux s'ils ont le même id, la même place et la même légende
  /// (permet de ne redessiner une page que si ses fichiers ont changé).
  @override
  bool operator ==(Object other) =>
      other is MediaItem &&
      other.id == id &&
      other.path == path &&
      other.position == position &&
      other.caption == caption &&
      other.takenYear == takenYear;

  @override
  int get hashCode => Object.hash(id, path, position, caption, takenYear);
}

/// Un évènement du fil d'activité (et des notifications).
class ActivityEvent {
  const ActivityEvent({
    required this.kind,
    required this.actorId,
    this.answerId,
    this.questionId,
    this.familyId,
    this.detail,
    this.createdAt,
  });

  factory ActivityEvent.fromJson(Json json) => ActivityEvent(
        kind: asString(json['kind']),
        actorId: asString(json['actor_id']),
        answerId: json['answer_id'] == null ? null : asInt(json['answer_id']),
        questionId: json['question_id'] != null
            ? asInt(json['question_id'])
            : json['custom_question_id'] != null
                ? -asInt(json['custom_question_id'])
                : null,
        familyId: json['family_id'] == null ? null : asInt(json['family_id']),
        detail: json['detail']?.toString(),
        createdAt: asDate(json['created_at']),
      );

  /// page, reaction, comment_reaction, comment, version, question, answered, mention, capsule, invitation.
  final String kind;
  final UserId actorId;
  final int? answerId;

  /// Question concernée (négative pour une question de la famille).
  final int? questionId;
  final int? familyId;
  final String? detail;
  final DateTime? createdAt;

  String get key => '$kind:$actorId:$answerId:$questionId:${createdAt?.millisecondsSinceEpoch}';
}

/// Capsule pas encore ouverte : on sait qu'elle existe, pas ce qu'elle contient.
class Capsule {
  const Capsule({required this.answerId, required this.authorId, required this.opensAt, this.questionId});

  factory Capsule.fromJson(Json json) => Capsule(
        answerId: asInt(json['answer_id']),
        authorId: asString(json['author_id']),
        opensAt: asDate(json['sealed_until']) ?? DateTime.now(),
        questionId: json['question_id'] != null
            ? asInt(json['question_id'])
            : json['custom_question_id'] != null
                ? -asInt(json['custom_question_id'])
                : null,
      );

  final int answerId;
  final UserId authorId;
  final DateTime opensAt;
  final int? questionId;
}

/// Lien de parenté indiqué par un lecteur (« c'est ma fille »).
class Relation {
  const Relation({required this.userId, required this.relatedId, required this.relation});

  factory Relation.fromJson(Json json) => Relation(
        userId: asString(json['user_id']),
        relatedId: asString(json['related_id']),
        relation: asString(json['relation']),
      );

  final UserId userId;
  final UserId relatedId;
  final String relation;
}

/// Brouillon gardé sur le serveur.
class ServerDraft {
  const ServerDraft({required this.questionId, required this.text, required this.updatedAt});

  factory ServerDraft.fromJson(Json json) => ServerDraft(
        questionId: asInt(json['question_key']),
        text: asString(json['text']),
        updatedAt: asDate(json['updated_at']) ?? DateTime.fromMillisecondsSinceEpoch(0),
      );

  final int questionId;
  final String text;
  final DateTime updatedAt;
}
