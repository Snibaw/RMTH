part of 'models.dart';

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

/// Une personne bannie d'une famille (par son compte ou par une adresse e-mail).
class FamilyBan {
  const FamilyBan({required this.id, required this.label, this.userId, this.createdAt});

  factory FamilyBan.fromJson(Json json) => FamilyBan(
        id: asInt(json['id']),
        label: asString(json['label'], 'Inconnu'),
        userId: json['user_id']?.toString(),
        createdAt: asDate(json['created_at']),
      );

  final int id;
  final String label;
  final UserId? userId;
  final DateTime? createdAt;
}
