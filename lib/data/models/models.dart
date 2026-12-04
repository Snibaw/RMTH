import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import '../../core/utils/formatters.dart';
import 'json.dart';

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
        color: parseHexColor(json['iconBackgroundColor']?.toString()),
        pageColor: parseHexColor(json['pageBackgroundColor']?.toString()),
        icon: _decodeBase64Image(json['name']),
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
    final full = asString(json['fullTitle']);
    final short = asString(json['shortTitle'], full);
    return Question(
      id: asInt(json['id']),
      shortTitle: short,
      fullTitle: full.isEmpty ? short : full,
      categoryId: asInt(json['categoryId']),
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
        questionId: asInt(json['questionId']),
        userId: asInt(json['userId']),
        text: asString(json['allText']),
        lastUpdated: asDate(json['lastUpdated']),
      );

  final int id;
  final int questionId;
  final int userId;
  final String text;
  final DateTime? lastUpdated;
}

/// Un utilisateur de l'appli : le joueur courant ou un membre d'une famille.
class Person {
  const Person({
    required this.id,
    this.firstname = '',
    this.lastname = '',
    this.email = '',
    this.createdAt,
    this.joinedAt,
    this.circlesCount = 0,
  });

  factory Person.fromJson(Json json) => Person(
        id: asInt(json['id']),
        firstname: asString(json['firstname']),
        lastname: asString(json['lastname']),
        email: asString(json['email']),
        createdAt: asDate(json['createdAt']),
        joinedAt: asDate(json['joinedAt']),
        circlesCount: asInt(json['circlesCount'], 0),
      );

  factory Person.unknown(int id) => Person(id: id);

  final int id;
  final String firstname;
  final String lastname;
  final String email;
  final DateTime? createdAt;
  final DateTime? joinedAt;
  final int circlesCount;

  String get fullName => '$firstname $lastname'.trim();

  String get displayName {
    if (fullName.isNotEmpty) return fullName;
    if (email.isNotEmpty) return email;
    return 'Lecteur n°$id';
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

  factory Family.fromJson(Json json) => Family(
        id: asInt(json['id']),
        name: asString(json['name'], 'Famille'),
        ownerId: asInt(json['ownerId']),
        createdAt: asDate(json['createdAt']),
        members: asJsonList(json['members']).map(Person.fromJson).toList(),
      );

  final int id;
  final String name;
  final int ownerId;
  final DateTime? createdAt;
  final List<Person> members;
}

class Invitation {
  const Invitation({
    required this.id,
    required this.circleId,
    required this.circleName,
    required this.inviterId,
    required this.inviterEmail,
    this.createdAt,
  });

  factory Invitation.fromJson(Json json) => Invitation(
        id: asInt(json['id']),
        circleId: asInt(json['circleId']),
        circleName: asString(json['circleName'], 'une famille'),
        inviterId: asInt(json['inviterId']),
        inviterEmail: asString(json['inviterEmail']),
        createdAt: asDate(json['createdAt']),
      );

  final int id;
  final int circleId;
  final String circleName;
  final int inviterId;
  final String inviterEmail;
  final DateTime? createdAt;
}
