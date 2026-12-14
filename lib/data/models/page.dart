part of 'models.dart';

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
  static const columns = 'id, user_id, question_id, custom_question_id, text, created_at, updated_at, deleted_at, visibility, family_id, sealed_until, recipient_id, memory_year, memory_place, mentions, told_aloud, memory_precision, memory_season';

  /// Mention des pages enregistrées plutôt qu'écrites.
  static String get toldAloudLabel => tr('Racontée à voix haute');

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

  const MemoryPrecision(this._label);

  final String _label;
  String get label => tr(_label);

  static MemoryPrecision fromName(String? name) =>
      values.firstWhere((v) => v.name == name, orElse: () => MemoryPrecision.year);
}

/// Saison d'un souvenir (facultative).
enum Season {
  printemps('printemps'),
  ete('été'),
  automne('automne'),
  hiver('hiver');

  const Season(this._label);

  final String _label;
  String get label => tr(_label);

  static Season? fromName(String? name) => values.where((v) => v.name == name).firstOrNull;
}

/// « 1965 », « vers 1965 », « années 60 », précédé de la saison : « été 1972 », « été, vers 1965 ».
String memoryDateLabel(int? year, [MemoryPrecision precision = MemoryPrecision.year, Season? season]) {
  if (year == null) return '';
  final decade = year ~/ 10 * 10;
  final base = switch (precision) {
    MemoryPrecision.year => '$year',
    MemoryPrecision.about => tr('vers {0}', [year]),
    MemoryPrecision.decade => decade >= 1900 && decade < 2000 ? tr('années {0}', [decade % 100]) : tr('années {0}', [decade]),
  };
  if (season == null) return base;
  return precision == MemoryPrecision.year ? '${season.label} $base' : '${season.label}, $base';
}

/// Qui peut lire une page.
enum PageVisibility {
  families('Toutes mes familles'),
  family('Une seule famille'),
  private('Seulement moi');

  const PageVisibility(this._label);

  final String _label;
  String get label => tr(_label);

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
