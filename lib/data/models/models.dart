import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import '../../core/utils/formatters.dart';
import 'json.dart';

/// Identifiant d'un lecteur : l'UUID de son compte Supabase.
typedef UserId = String;

// Les fabriques `fromJson` lisent les lignes renvoyées par Supabase (colonnes en snake_case).

class Category {
  const Category({
    required this.id,
    required this.title,
    this.color,
    this.pageColor,
    this.icon,
    this.packId,
  });

  /// Chapitre virtuel qui rassemble les questions posées par la famille (ou par soi-même).
  static const customId = -1;

  factory Category.fromJson(Json json) => Category(
        id: asInt(json['id']),
        title: asString(json['title'], 'Chapitre'),
        color: parseHexColor(json['icon_background_color']?.toString()),
        pageColor: parseHexColor(json['page_background_color']?.toString()),
        icon: _decodeBase64Image(json['icon']),
        packId: json['pack_id'] == null ? null : asInt(json['pack_id']),
      );

  final int id;
  final String title;
  final Color? color;
  final Color? pageColor;
  final Uint8List? icon;

  /// Chapitre d'un pack thématique (affiché seulement si le pack est choisi).
  final int? packId;
}

Uint8List? _decodeBase64Image(Object? raw) {
  if (raw is! String || raw.length < 64) return null;
  var data = raw.trim();
  final comma = data.indexOf(',');
  if (data.startsWith('data:') && comma > 0) data = data.substring(comma + 1);
  try {
    return base64Decode(data);
  } on FormatException {
    return null;
  }
}

class Question {
  const Question({
    required this.id,
    required this.shortTitle,
    required this.fullTitle,
    required this.categoryId,
    this.tags = const [],
    this.askerId,
    this.targetId,
    this.createdAt,
  });

  factory Question.fromJson(Json json) {
    final full = asString(json['full_title']);
    final short = asString(json['short_title'], full);
    return Question(
      id: asInt(json['id']),
      shortTitle: short,
      fullTitle: full.isEmpty ? short : full,
      categoryId: asInt(json['category_id']),
      tags: [for (final t in (json['tags'] as List? ?? const [])) t.toString()],
    );
  }

  /// Question posée par un proche (ou par soi-même) : ligne de `custom_questions`.
  /// Son identifiant dans l'app est négatif, pour ne pas se mélanger au catalogue.
  factory Question.custom(Json json) {
    final text = asString(json['text'], 'Question');
    return Question(
      id: -asInt(json['id']),
      shortTitle: text.length > 40 ? '${text.substring(0, 38)}…' : text,
      fullTitle: text,
      categoryId: Category.customId,
      askerId: asString(json['asker_id']),
      targetId: asString(json['target_id']),
      createdAt: asDate(json['created_at']),
    );
  }

  final int id;
  final String shortTitle;
  final String fullTitle;
  final int categoryId;
  final List<String> tags;

  /// Pour une question de la famille : qui la pose, et à qui.
  final UserId? askerId;
  final UserId? targetId;
  final DateTime? createdAt;

  bool get isCustom => id < 0;

  /// Identifiant de la ligne `custom_questions`.
  int get customId => -id;
}

class Answer {
  const Answer({
    required this.id,
    required this.questionId,
    required this.userId,
    required this.text,
    this.lastUpdated,
    this.createdAt,
    this.deletedAt,
    this.visibility = PageVisibility.families,
    this.familyId,
    this.sealedUntil,
    this.recipientId,
    this.memoryYear,
    this.memoryPlace = '',
    this.mentions = const [],
    this.toldAloud = false,
    this.memoryPrecision = MemoryPrecision.year,
    this.memorySeason,
  });

  factory Answer.fromJson(Json json) => Answer(
        id: asInt(json['id']),
        questionId: json['question_id'] != null ? asInt(json['question_id']) : -asInt(json['custom_question_id']),
        userId: asString(json['user_id']),
        text: asString(json['text']),
        lastUpdated: asDate(json['updated_at']),
        createdAt: asDate(json['created_at']),
        deletedAt: asDate(json['deleted_at']),
        visibility: PageVisibility.fromName(json['visibility']?.toString()),
        familyId: json['family_id'] == null ? null : asInt(json['family_id']),
        sealedUntil: asDate(json['sealed_until']),
        recipientId: json['recipient_id']?.toString(),
        memoryYear: json['memory_year'] == null ? null : asInt(json['memory_year']),
        memoryPlace: asString(json['memory_place']),
        mentions: [for (final m in (json['mentions'] as List? ?? const [])) m.toString()],
        toldAloud: json['told_aloud'] == true,
        memoryPrecision: MemoryPrecision.fromName(json['memory_precision']?.toString()),
        memorySeason: Season.fromName(json['memory_season']?.toString()),
      );

  /// Colonnes lues par l'app.
  static const columns = 'id, user_id, question_id, custom_question_id, text, created_at, updated_at, deleted_at, '
      'visibility, family_id, sealed_until, recipient_id, memory_year, memory_place, mentions, told_aloud, '
      'memory_precision, memory_season';

  /// Mention des pages enregistrées plutôt qu'écrites.
  static const toldAloudLabel = 'Racontée à voix haute';

  final int id;
  final int questionId;
  final UserId userId;
  final String text;
  final DateTime? lastUpdated;
  final DateTime? createdAt;

  /// Dans la corbeille depuis cette date (effacée pour de bon 30 jours après).
  final DateTime? deletedAt;
  final PageVisibility visibility;

  /// Pour [PageVisibility.family] : la seule famille qui voit la page.
  final int? familyId;

  /// Capsule temporelle : la page reste cachée aux autres jusqu'à cette date.
  final DateTime? sealedUntil;

  /// Capsule adressée à une seule personne.
  final UserId? recipientId;
  final int? memoryYear;
  final String memoryPlace;
  final List<UserId> mentions;

  /// Page racontée à voix haute : un enregistrement à la place du texte.
  final bool toldAloud;

  /// Année exacte, approximative (« vers 1965 ») ou décennie (« années 60 »).
  final MemoryPrecision memoryPrecision;
  final Season? memorySeason;

  /// Page enregistrée, sans texte.
  bool get isVoiceOnly => toldAloud && text.trim().isEmpty;

  /// Texte à montrer dans les aperçus (listes, extraits).
  String get preview => isVoiceOnly ? '« $toldAloudLabel »' : text;

  /// Date du souvenir telle qu'on la lit : « été 1972 », « vers 1965 », « années 60 ».
  String get memoryDate => memoryDateLabel(memoryYear, memoryPrecision, memorySeason);

  bool get isDeleted => deletedAt != null;
  bool get isSealed => sealedUntil != null && sealedUntil!.isAfter(DateTime.now());
}

/// Précision de la date d'un souvenir.
enum MemoryPrecision {
  year('Cette année-là'),
  about('Environ'),
  decade('La décennie');

  const MemoryPrecision(this.label);

  final String label;

  static MemoryPrecision fromName(String? name) =>
      values.firstWhere((v) => v.name == name, orElse: () => MemoryPrecision.year);
}

/// Saison d'un souvenir (facultative).
enum Season {
  printemps('printemps'),
  ete('été'),
  automne('automne'),
  hiver('hiver');

  const Season(this.label);

  final String label;

  static Season? fromName(String? name) => values.where((v) => v.name == name).firstOrNull;
}

/// « 1965 », « vers 1965 », « années 60 », précédé de la saison : « été 1972 », « été, vers 1965 ».
String memoryDateLabel(int? year, [MemoryPrecision precision = MemoryPrecision.year, Season? season]) {
  if (year == null) return '';
  final decade = year ~/ 10 * 10;
  final base = switch (precision) {
    MemoryPrecision.year => '$year',
    MemoryPrecision.about => 'vers $year',
    MemoryPrecision.decade => decade >= 1900 && decade < 2000 ? 'années ${decade % 100}' : 'années $decade',
  };
  if (season == null) return base;
  return precision == MemoryPrecision.year ? '${season.label} $base' : '${season.label}, $base';
}

/// Qui peut lire une page.
enum PageVisibility {
  families('Toutes mes familles'),
  family('Une seule famille'),
  private('Moi seul');

  const PageVisibility(this.label);

  final String label;

  static PageVisibility fromName(String? name) =>
      values.firstWhere((v) => v.name == name, orElse: () => PageVisibility.families);
}

/// Les détails d'une page qu'on enregistre avec son texte.
class PageDetails {
  const PageDetails({
    this.visibility = PageVisibility.families,
    this.familyId,
    this.sealedUntil,
    this.recipientId,
    this.memoryYear,
    this.memoryPlace = '',
    this.mentions = const [],
    this.memoryPrecision = MemoryPrecision.year,
    this.memorySeason,
  });

  factory PageDetails.fromJson(Map<String, dynamic> json) => PageDetails(
        visibility: PageVisibility.fromName(json['visibility']?.toString()),
        familyId: json['family_id'] == null ? null : asInt(json['family_id']),
        sealedUntil: asDate(json['sealed_until']),
        recipientId: json['recipient_id']?.toString(),
        memoryYear: json['memory_year'] == null ? null : asInt(json['memory_year']),
        memoryPlace: asString(json['memory_place']),
        mentions: [for (final m in (json['mentions'] as List? ?? const [])) m.toString()],
        memoryPrecision: MemoryPrecision.fromName(json['memory_precision']?.toString()),
        memorySeason: Season.fromName(json['memory_season']?.toString()),
      );

  factory PageDetails.of(Answer? a) => a == null
      ? const PageDetails()
      : PageDetails(
          visibility: a.visibility,
          familyId: a.familyId,
          sealedUntil: a.sealedUntil,
          recipientId: a.recipientId,
          memoryYear: a.memoryYear,
          memoryPlace: a.memoryPlace,
          mentions: a.mentions,
          memoryPrecision: a.memoryPrecision,
          memorySeason: a.memorySeason,
        );

  final PageVisibility visibility;
  final int? familyId;
  final DateTime? sealedUntil;
  final UserId? recipientId;
  final int? memoryYear;
  final String memoryPlace;
  final List<UserId> mentions;
  final MemoryPrecision memoryPrecision;
  final Season? memorySeason;

  PageDetails copyWith({
    PageVisibility? visibility,
    int? Function()? familyId,
    DateTime? Function()? sealedUntil,
    UserId? Function()? recipientId,
    int? Function()? memoryYear,
    String? memoryPlace,
    List<UserId>? mentions,
    MemoryPrecision? memoryPrecision,
    Season? Function()? memorySeason,
  }) =>
      PageDetails(
        visibility: visibility ?? this.visibility,
        familyId: familyId == null ? this.familyId : familyId(),
        sealedUntil: sealedUntil == null ? this.sealedUntil : sealedUntil(),
        recipientId: recipientId == null ? this.recipientId : recipientId(),
        memoryYear: memoryYear == null ? this.memoryYear : memoryYear(),
        memoryPlace: memoryPlace ?? this.memoryPlace,
        mentions: mentions ?? this.mentions,
        memoryPrecision: memoryPrecision ?? this.memoryPrecision,
        memorySeason: memorySeason == null ? this.memorySeason : memorySeason(),
      );

  Map<String, Object?> toJson() => {
        'visibility': visibility.name,
        'family_id': visibility == PageVisibility.family ? familyId : null,
        'sealed_until': sealedUntil?.toUtc().toIso8601String(),
        'recipient_id': recipientId,
        'memory_year': memoryYear == null
            ? null
            : memoryPrecision == MemoryPrecision.decade
                ? memoryYear! ~/ 10 * 10
                : memoryYear,
        'memory_precision': memoryYear == null ? MemoryPrecision.year.name : memoryPrecision.name,
        'memory_season': memoryYear == null ? null : memorySeason?.name,
        'memory_place': memoryPlace.trim().isEmpty ? null : memoryPlace.trim(),
        'mentions': mentions,
      };
}

/// Un utilisateur de l'appli : le lecteur courant ou un membre d'une famille.
class Person {
  const Person({
    required this.id,
    this.readerCode = '',
    this.firstname = '',
    this.lastname = '',
    this.email = '',
    this.createdAt,
    this.joinedAt,
    this.role = 'member',
    this.coverPath,
    this.avatarPath,
    this.coverTitle = '',
    this.birthday,
    this.traits = const [],
    this.managedFamilyId,
    this.lastSeenAt,
    this.isAnonymous = true,
  });

  /// [json] : une ligne de `profiles`, éventuellement dans une ligne de `family_members` (`joined_at`, `role`).
  factory Person.fromJson(Json json, {String email = '', DateTime? joinedAt, String? role, bool isAnonymous = true}) =>
      Person(
        id: asString(json['id']),
        readerCode: asString(json['reader_code']),
        firstname: asString(json['firstname']),
        lastname: asString(json['lastname']),
        email: email,
        createdAt: asDate(json['created_at']),
        joinedAt: joinedAt,
        role: role ?? 'member',
        coverPath: json['cover_path']?.toString(),
        avatarPath: json['avatar_path']?.toString(),
        coverTitle: asString(json['cover_title']),
        birthday: asDate(json['birthday']),
        traits: [for (final t in (json['traits'] as List? ?? const [])) t.toString()],
        managedFamilyId: json['managed_family_id'] == null ? null : asInt(json['managed_family_id']),
        lastSeenAt: asDate(json['last_seen_at']),
        isAnonymous: isAnonymous,
      );

  factory Person.unknown(UserId id) => Person(id: id);

  final UserId id;

  /// Code à donner aux proches pour être invité dans une famille (6 caractères).
  final String readerCode;
  final String firstname;
  final String lastname;

  /// Seulement pour le lecteur courant, s'il a relié une adresse à son livre.
  final String email;
  final DateTime? createdAt;
  final DateTime? joinedAt;

  /// Rôle dans la famille d'où vient cette fiche : admin, member ou reader.
  final String role;

  /// Couverture du livre (chemin dans le stockage) et son titre.
  final String? coverPath;
  final String coverTitle;

  /// Photo de profil (chemin dans le stockage).
  final String? avatarPath;
  final DateTime? birthday;

  /// Réponses au petit profil (« sans_enfants »…) qui masquent des questions.
  final List<String> traits;

  /// Livre d'un proche sans compte, tenu par cette famille.
  final int? managedFamilyId;
  final DateTime? lastSeenAt;

  /// Pour le lecteur courant : livre pas encore relié à un compte Google.
  final bool isAnonymous;

  bool get isManaged => managedFamilyId != null;

  String get fullName => '$firstname $lastname'.trim();

  String get displayName {
    if (fullName.isNotEmpty) return fullName;
    if (readerCode.isNotEmpty) return 'Lecteur $readerCode';
    return 'Un lecteur';
  }
}

class Family {
  const Family({
    required this.id,
    required this.name,
    required this.ownerId,
    required this.members,
    this.createdAt,
  });

  /// Ligne de `families` avec `family_members(joined_at, profiles(*))`.
  factory Family.fromJson(Json json) => Family(
        id: asInt(json['id']),
        name: asString(json['name'], 'Famille'),
        ownerId: asString(json['owner_id']),
        createdAt: asDate(json['created_at']),
        members: [
          for (final m in asJsonList(json['family_members']))
            if (m['profiles'] is Map)
              Person.fromJson(
                Map<String, dynamic>.from(m['profiles'] as Map),
                joinedAt: asDate(m['joined_at']),
                role: m['role']?.toString(),
              ),
        ],
      );

  final int id;
  final String name;
  final UserId ownerId;
  final DateTime? createdAt;
  final List<Person> members;

  /// Rôle de [userId] : owner, admin, member ou reader (null s'il n'en fait pas partie).
  String? roleOf(UserId userId) {
    if (userId == ownerId) return 'owner';
    for (final m in members) {
      if (m.id == userId) return m.role;
    }
    return null;
  }

  bool canManage(UserId userId) => const {'owner', 'admin'}.contains(roleOf(userId));
  bool canInvite(UserId userId) => const {'owner', 'admin', 'member'}.contains(roleOf(userId));
}

class Invitation {
  const Invitation({
    required this.id,
    required this.familyId,
    required this.familyName,
    required this.inviter,
    this.createdAt,
  });

  /// Ligne de `invitations` avec `families(name)` et `inviter:profiles!inviter_id(*)`.
  factory Invitation.fromJson(Json json) {
    final family = json['families'];
    final inviter = json['inviter'];
    return Invitation(
      id: asInt(json['id']),
      familyId: asInt(json['family_id']),
      familyName: family is Map ? asString(family['name'], 'une famille') : 'une famille',
      inviter: inviter is Map
          ? Person.fromJson(Map<String, dynamic>.from(inviter))
          : Person.unknown(asString(json['inviter_id'])),
      createdAt: asDate(json['created_at']),
    );
  }

  final int id;
  final int familyId;
  final String familyName;
  final Person inviter;
  final DateTime? createdAt;
}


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

  const ReactionKind(this.emoji, this.label);

  final String emoji;
  final String label;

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

/// Petit mot sous une page, ou « ma version » du souvenir.
class PageComment {
  const PageComment({
    required this.id,
    required this.answerId,
    required this.userId,
    required this.text,
    this.isVersion = false,
    this.createdAt,
  });

  factory PageComment.fromJson(Json json) => PageComment(
        id: asInt(json['id']),
        answerId: asInt(json['answer_id']),
        userId: asString(json['user_id']),
        text: asString(json['text']),
        isVersion: json['is_version'] == true,
        createdAt: asDate(json['created_at']),
      );

  final int id;
  final int answerId;
  final UserId userId;
  final String text;
  final bool isVersion;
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

/// Pack thématique de questions.
class Pack {
  const Pack({required this.id, required this.title, this.description = '', this.premium = false});

  factory Pack.fromJson(Json json) => Pack(
        id: asInt(json['id']),
        title: asString(json['title'], 'Pack'),
        description: asString(json['description']),
        premium: json['premium'] == true,
      );

  final int id;
  final String title;
  final String description;
  final bool premium;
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

  /// page, reaction, comment, version, question, answered, mention, capsule, invitation.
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

/// Ancienne version d'une page.
class AnswerVersion {
  const AnswerVersion({required this.id, required this.text, this.createdAt});

  factory AnswerVersion.fromJson(Json json) =>
      AnswerVersion(id: asInt(json['id']), text: asString(json['text']), createdAt: asDate(json['created_at']));

  final int id;
  final String text;
  final DateTime? createdAt;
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

/// Identifiant OAuth Google « Application Web » (public) : la connexion marche avant même de lire la configuration.
const defaultGoogleWebClientId = '594243369625-0srvj33327sg2v0qu1omtup4b5ates64.apps.googleusercontent.com';

/// Configuration lue au démarrage (table `app_config`).
class AppConfig {
  const AppConfig({
    this.message,
    this.messageLevel = 'info',
    this.minVersion = '0.0.0',
    this.googleWebClientId = defaultGoogleWebClientId,
    this.features = const {},
    this.catalogVersion = '',
    this.sounds = const {},
  });

  factory AppConfig.fromRows(List<Json> rows) {
    final map = {for (final r in rows) asString(r['key']): r['value']};
    final message = map['message'];
    final features = map['features'];
    return AppConfig(
      message: message is Map ? asString(message['text']) : (message is String ? message : null),
      messageLevel: message is Map ? asString(message['level'], 'info') : 'info',
      minVersion: asString(map['min_version'], '0.0.0'),
      googleWebClientId: asString(map['google_web_client_id'], defaultGoogleWebClientId),
      features: features is Map ? {for (final e in features.entries) e.key.toString(): e.value == true} : const {},
      catalogVersion: asString(map['catalog_version']),
      sounds: map['sounds'] is Map ? Map<String, dynamic>.from(map['sounds'] as Map) : const {},
    );
  }

  final String? message;
  final String messageLevel;
  final String minVersion;
  final String googleWebClientId;
  final Map<String, bool> features;
  final String catalogVersion;

  /// Sons choisis par l'administrateur (banc d'essai) : {"page": ["page/a.wav"], "papy_mode": "babble"}.
  final Map<String, dynamic> sounds;

  bool feature(String name) => features[name] ?? false;
}
