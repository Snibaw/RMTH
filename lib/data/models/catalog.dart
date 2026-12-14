part of 'models.dart';

class Category {
  const Category({
    required this.id,
    required this.title,
    String? iconTitle,
    this.color,
    this.pageColor,
    this.icon,
    this.packId,
  }) : iconTitle = iconTitle ?? title;

  /// Chapitre virtuel des questions qu'on se pose à soi-même (« Questions sur mesure »).
  static const customId = -1;

  /// Chapitre virtuel des questions posées à une ou plusieurs familles (« La famille demande »).
  static const familyAskId = -2;

  factory Category.fromJson(Json json) => Category(
        id: asInt(json['id']),
        title: _localized(json['title'], json['title_en'], tr('Chapitre')),
        iconTitle: asString(json['title']),
        color: parseHexColor(json['icon_background_color']?.toString()),
        pageColor: parseHexColor(json['page_background_color']?.toString()),
        icon: _decodeBase64Image(json['icon']),
        packId: json['pack_id'] == null ? null : asInt(json['pack_id']),
      );

  final int id;

  /// Titre dans la langue de l'app.
  final String title;

  /// Titre français, qui choisit le dessin du chapitre (mots-clés en français).
  final String iconTitle;
  final Color? color;
  final Color? pageColor;
  final Uint8List? icon;

  /// Chapitre d'un pack thématique (affiché seulement si le pack est choisi).
  final int? packId;
}

/// Texte du catalogue dans la langue de l'app : la version anglaise si elle existe, sinon le français.
String _localized(Object? fr, Object? en, [String fallback = '']) {
  final english = en?.toString().trim() ?? '';
  if (I18n.isEn && english.isNotEmpty) return english;
  return asString(fr, fallback);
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
    this.familyIds = const [],
    this.createdAt,
    this.availableFrom,
  });

  factory Question.fromJson(Json json) {
    final full = _localized(json['full_title'], json['full_title_en']);
    final short = _localized(json['short_title'], json['short_title_en'], full);
    return Question(
      id: asInt(json['id']),
      shortTitle: short,
      fullTitle: full.isEmpty ? short : full,
      categoryId: asInt(json['category_id']),
      tags: [for (final t in (json['tags'] as List? ?? const [])) t.toString()],
      availableFrom: asDate(json['available_from']),
    );
  }

  /// Question posée à une ou plusieurs familles, ou qu'on se pose à soi-même : ligne de `custom_questions`.
  /// Son identifiant dans l'app est négatif, pour ne pas se mélanger au catalogue.
  factory Question.custom(Json json) {
    final text = asString(json['text'], tr('Question'));
    final families = [for (final f in (json['family_ids'] as List? ?? const [])) asInt(f)];
    return Question(
      id: -asInt(json['id']),
      shortTitle: text.length > 40 ? '${text.substring(0, 38)}…' : text,
      fullTitle: text,
      categoryId: families.isEmpty ? Category.customId : Category.familyAskId,
      askerId: asString(json['asker_id']),
      targetId: json['target_id'] == null ? null : asString(json['target_id']),
      familyIds: families,
      createdAt: asDate(json['created_at']),
    );
  }

  final int id;
  final String shortTitle;
  final String fullTitle;
  final int categoryId;
  final List<String> tags;

  /// Question sur mesure : qui la pose, et à qui (soi-même) ou à quelles familles.
  final UserId? askerId;
  final UserId? targetId;
  final List<int> familyIds;

  /// Question posée à une ou plusieurs familles.
  bool get isFamilyQuestion => familyIds.isNotEmpty;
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
          shortTitle: _localized(json['short_title'], json['short_title_en']),
          fullTitle: _localized(json['full_title'], json['full_title_en']),
          categoryId: asInt(json['category_id']),
        ),
        weekStart: asDate(json['week_start']) ?? DateTime.now(),
      );

  final Question question;
  final DateTime weekStart;

  /// Lundi suivant : la prochaine question.
  DateTime get nextWeek => DateTime(weekStart.year, weekStart.month, weekStart.day + 7);
}
