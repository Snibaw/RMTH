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
  });

  factory Category.fromJson(Json json) => Category(
        id: asInt(json['id']),
        title: asString(json['title'], 'Chapitre'),
        color: parseHexColor(json['icon_background_color']?.toString()),
        pageColor: parseHexColor(json['page_background_color']?.toString()),
        icon: _decodeBase64Image(json['icon']),
      );

  final int id;
  final String title;
  final Color? color;
  final Color? pageColor;
  final Uint8List? icon;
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
  });

  factory Question.fromJson(Json json) {
    final full = asString(json['full_title']);
    final short = asString(json['short_title'], full);
    return Question(
      id: asInt(json['id']),
      shortTitle: short,
      fullTitle: full.isEmpty ? short : full,
      categoryId: asInt(json['category_id']),
    );
  }

  final int id;
  final String shortTitle;
  final String fullTitle;
  final int categoryId;
}

class Answer {
  const Answer({
    required this.id,
    required this.questionId,
    required this.userId,
    required this.text,
    this.lastUpdated,
  });

  factory Answer.fromJson(Json json) => Answer(
        id: asInt(json['id']),
        questionId: asInt(json['question_id']),
        userId: asString(json['user_id']),
        text: asString(json['text']),
        lastUpdated: asDate(json['updated_at']),
      );

  final int id;
  final int questionId;
  final UserId userId;
  final String text;
  final DateTime? lastUpdated;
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
  });

  /// [json] : une ligne de `profiles`, éventuellement dans une ligne de `family_members` (`joined_at`).
  factory Person.fromJson(Json json, {String email = '', DateTime? joinedAt}) => Person(
        id: asString(json['id']),
        readerCode: asString(json['reader_code']),
        firstname: asString(json['firstname']),
        lastname: asString(json['lastname']),
        email: email,
        createdAt: asDate(json['created_at']),
        joinedAt: joinedAt,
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
              Person.fromJson(Map<String, dynamic>.from(m['profiles'] as Map), joinedAt: asDate(m['joined_at'])),
        ],
      );

  final int id;
  final String name;
  final UserId ownerId;
  final DateTime? createdAt;
  final List<Person> members;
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
