part of 'models.dart';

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
    this.availableFrom,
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
      availableFrom: asDate(json['available_from']),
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

  /// Question de la semaine : elle rejoint son chapitre à partir de cette date (le lundi suivant).
  final DateTime? availableFrom;

  /// Visible dans son chapitre ?
  bool get isListed => availableFrom == null || !availableFrom!.isAfter(DateTime.now());

  bool get isCustom => id < 0;

  /// Identifiant de la ligne `custom_questions`.
  int get customId => -id;
}

/// La question de la semaine, la même pour tout le monde.
class WeeklyQuestion {
  const WeeklyQuestion({required this.question, required this.weekStart});

  factory WeeklyQuestion.fromJson(Json json) => WeeklyQuestion(
        question: Question(
          id: asInt(json['question_id']),
          shortTitle: asString(json['short_title']),
          fullTitle: asString(json['full_title']),
          categoryId: asInt(json['category_id']),
        ),
        weekStart: asDate(json['week_start']) ?? DateTime.now(),
      );

  final Question question;
  final DateTime weekStart;

  /// Lundi suivant : la prochaine question.
  DateTime get nextWeek => DateTime(weekStart.year, weekStart.month, weekStart.day + 7);
}
