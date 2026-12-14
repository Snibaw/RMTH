import 'dart:ui' show Color;

import '../library.dart';
import '../../state/providers.dart' show Social;
import 'models.dart';
import '../../core/i18n/i18n.dart';

/// Format du livre imprimé, en points PDF (1 pt = 1/72 de pouce) : 6 × 9 pouces (15,2 × 22,9 cm).
/// L'écran d'édition dessine les pages à la même échelle, pour que le rendu soit le même.
abstract final class BookSpec {
  static const pageWidth = 432.0;
  static const pageHeight = 648.0;
  static const marginX = 46.0;
  static const marginTop = 50.0;
  static const marginBottom = 54.0;

  /// Espace au-dessus d'un élément, réglable de 0 à 3 (1 par défaut).
  static const gaps = [3.0, 12.0, 24.0, 40.0];

  /// Largeur d'une photo, réglable de 0 à 3 (1 par défaut) ; elle reste au format 4:3.
  static const photoWidths = [120.0, 180.0, 250.0, pageWidth - 2 * marginX];

  /// Couleurs de reliure de la couverture (la dernière : crème).
  static const coverColors = [
    Color(0xFF6E2F2A),
    Color(0xFF2F4A3E),
    Color(0xFF2E3F5C),
    Color(0xFF5A3D5C),
    Color(0xFF7A5230),
    Color(0xFFFBE9D1),
  ];
  static List<String> get coverColorNames => [tr('Bordeaux'), tr('Vert sapin'), tr('Bleu nuit'), tr('Prune'), tr('Noisette'), tr('Crème')];

  static bool isLightCover(int color) => color == coverColors.length - 1;
}

/// Modèles de première de couverture.
enum CoverModel {
  plain('Toile unie'),
  framed('Photo encadrée'),
  full('Photo pleine page'),
  tree('Arbre de famille');

  const CoverModel(this._label);
  final String _label;
  String get label => tr(_label);

  static CoverModel fromName(String? name) => values.firstWhere((v) => v.name == name, orElse: () => CoverModel.tree);
}

/// Réglages de mise en page du livre d'une famille, enregistrés en JSON (table `family_books`).
/// Les clés d'éléments : `q:` + question, `a:` + page, `m:` + photo, `c:` + post-it.
class BookLayout {
  BookLayout({
    this.coverModel = CoverModel.tree,
    this.coverColor = 5,
    this.title,
    this.subtitle = '',
    this.names,
    this.coverPhoto,
    List<int>? chapterOrder,
    Map<int, List<int>>? questionOrder,
    Set<String>? hidden,
    Map<String, int>? gaps,
    Map<String, int>? photoSizes,
    this.showPostits = true,
    this.showPhotos = true,
    this.showAuthors = true,
    this.showDates = false,
    this.showToc = true,
    this.bigText = false,
  })  : chapterOrder = chapterOrder ?? [],
        questionOrder = questionOrder ?? {},
        hidden = hidden ?? {},
        gaps = gaps ?? {},
        photoSizes = photoSizes ?? {};

  factory BookLayout.fromJson(Map<String, dynamic> j) {
    int? i(Object? v) => v is num ? v.toInt() : int.tryParse('$v');
    return BookLayout(
      coverModel: CoverModel.fromName(j['cover_model']?.toString()),
      coverColor: (i(j['cover_color']) ?? 5).clamp(0, BookSpec.coverColors.length - 1),
      title: j['title']?.toString(),
      subtitle: j['subtitle']?.toString() ?? '',
      names: j['names']?.toString(),
      coverPhoto: j['cover_photo']?.toString(),
      chapterOrder: [for (final v in (j['chapter_order'] as List? ?? const [])) if (i(v) case final n?) n],
      questionOrder: {
        for (final e in (j['question_order'] as Map? ?? const {}).entries)
          if (i(e.key) case final k?) k: [for (final v in (e.value as List? ?? const [])) if (i(v) case final n?) n],
      },
      hidden: {for (final v in (j['hidden'] as List? ?? const [])) v.toString()},
      gaps: {for (final e in (j['gaps'] as Map? ?? const {}).entries) e.key.toString(): (i(e.value) ?? 1).clamp(0, 3)},
      photoSizes: {
        for (final e in (j['photo_sizes'] as Map? ?? const {}).entries) e.key.toString(): (i(e.value) ?? 1).clamp(0, 3),
      },
      showPostits: j['show_postits'] != false,
      showPhotos: j['show_photos'] != false,
      showAuthors: j['show_authors'] != false,
      showDates: j['show_dates'] == true,
      showToc: j['show_toc'] != false,
      bigText: j['big_text'] == true,
    );
  }

  CoverModel coverModel;
  int coverColor;

  /// Titre choisi ; sinon « Le livre des » suivi du nom de la famille.
  String? title;
  String subtitle;

  /// Prénoms sous l'arbre et sur la page de titre ; sinon ceux des auteurs du livre.
  String? names;

  /// Chemin de la photo de couverture (une photo du livre).
  String? coverPhoto;

  List<int> chapterOrder;
  Map<int, List<int>> questionOrder;
  Set<String> hidden;
  Map<String, int> gaps;
  Map<String, int> photoSizes;
  bool showPostits;
  bool showPhotos;
  bool showAuthors;
  bool showDates;
  bool showToc;
  bool bigText;

  Map<String, dynamic> toJson() => {
        'cover_model': coverModel.name,
        'cover_color': coverColor,
        if (title != null) 'title': title,
        'subtitle': subtitle,
        if (names != null) 'names': names,
        if (coverPhoto != null) 'cover_photo': coverPhoto,
        'chapter_order': chapterOrder,
        'question_order': {for (final e in questionOrder.entries) '${e.key}': e.value},
        'hidden': hidden.toList(),
        'gaps': gaps,
        'photo_sizes': photoSizes,
        'show_postits': showPostits,
        'show_photos': showPhotos,
        'show_authors': showAuthors,
        'show_dates': showDates,
        'show_toc': showToc,
        'big_text': bigText,
      };

  bool isHidden(String key) => hidden.contains(key);
  int gapOf(String key) => gaps[key] ?? 1;
  double gap(String key) => BookSpec.gaps[gapOf(key)];
  int photoSizeOf(String key) => photoSizes[key] ?? 1;

  /// Taille du texte courant, en points.
  double get bodySize => bigText ? 13.5 : 11.0;
}

class BookAnswer {
  BookAnswer({required this.answer, required this.author, required this.photos, required this.postits});

  final Answer answer;
  final Person author;
  final List<MediaItem> photos;
  final List<PageComment> postits;

  String get key => 'a:${answer.id}';
}

class BookQuestion {
  BookQuestion({required this.question, required this.answers});

  final Question question;
  final List<BookAnswer> answers;

  String get key => 'q:${question.id}';
}

class BookChapter {
  BookChapter({required this.category, required this.questions});

  final Category category;
  final List<BookQuestion> questions;

  Color get color => category.color ?? const Color(0xFFC3936A);
}

/// Le contenu du livre d'une famille, dans l'ordre choisi : les questions auxquelles au moins
/// un membre a répondu, avec leurs pages, leurs photos et leurs post-it.
/// Les pages privées, scellées (capsules) ou seulement racontées à voix haute n'y sont pas.
class BookContent {
  BookContent({required this.family, required this.chapters, required this.authors});

  final Family family;

  /// Tous les chapitres, y compris les questions masquées (l'écran les montre en pointillés).
  final List<BookChapter> chapters;

  /// Les membres qui ont écrit au moins une page du livre.
  final List<Person> authors;

  static BookContent build({
    required Library library,
    required Social? social,
    required Family family,
    required BookLayout layout,
  }) {
    final members = {for (final m in family.members) m.id};
    final byQuestion = <int, List<BookAnswer>>{};
    final authorIds = <UserId>[];
    for (final a in library.answers) {
      if (!members.contains(a.userId) || a.isSealed || a.isVoiceOnly || a.text.trim().isEmpty) continue;
      if (a.visibility == PageVisibility.private) continue;
      if (a.visibility == PageVisibility.family && a.familyId != family.id) continue;
      final media = social?.mediaOf(a.id) ?? const <MediaItem>[];
      final comments = social?.commentsOn(a.id) ?? const <PageComment>[];
      (byQuestion[a.questionId] ??= []).add(BookAnswer(
        answer: a,
        author: library.person(a.userId),
        photos: [for (final m in media) if (m.kind == MediaKind.photo) m],
        postits: [for (final c in comments) if (!c.isVersion && c.text.trim().isNotEmpty) c],
      ));
      if (!authorIds.contains(a.userId)) authorIds.add(a.userId);
    }
    for (final list in byQuestion.values) {
      list.sort((x, y) => (x.answer.createdAt ?? DateTime(2000)).compareTo(y.answer.createdAt ?? DateTime(2000)));
    }

    // Ordre par défaut : celui de l'appli.
    final defaultChapters = <int>[];
    final defaultQuestions = <int, List<int>>{};
    for (final q in library.questions) {
      if (!byQuestion.containsKey(q.id)) continue;
      if (!defaultChapters.contains(q.categoryId)) defaultChapters.add(q.categoryId);
      (defaultQuestions[q.categoryId] ??= []).add(q.id);
    }
    // Les questions posées aux familles hors chapitre listé (déjà lues) rejoignent « La famille demande ».
    for (final id in byQuestion.keys) {
      final q = library.question(id);
      if (q == null || defaultQuestions.values.any((l) => l.contains(id))) continue;
      if (!defaultChapters.contains(q.categoryId)) defaultChapters.add(q.categoryId);
      (defaultQuestions[q.categoryId] ??= []).add(id);
    }

    // On applique l'ordre choisi : chapitres connus d'abord, puis les nouveaux.
    final chapterIds = [
      for (final id in layout.chapterOrder) if (defaultChapters.contains(id)) id,
      for (final id in defaultChapters) if (!layout.chapterOrder.contains(id)) id,
    ];
    final placed = <int>{};
    final perChapter = <int, List<int>>{for (final c in chapterIds) c: []};
    for (final c in chapterIds) {
      for (final q in layout.questionOrder[c] ?? const <int>[]) {
        if (byQuestion.containsKey(q) && placed.add(q)) perChapter[c]!.add(q);
      }
    }
    for (final c in defaultChapters) {
      for (final q in defaultQuestions[c]!) {
        if (placed.add(q)) perChapter[c]!.add(q);
      }
    }

    final chapters = <BookChapter>[];
    for (final c in chapterIds) {
      final category = library.category(c);
      final ids = perChapter[c]!;
      if (category == null || ids.isEmpty) continue;
      chapters.add(BookChapter(
        category: category,
        questions: [
          for (final id in ids)
            if (library.question(id) case final q?) BookQuestion(question: q, answers: byQuestion[id]!),
        ],
      ));
    }
    return BookContent(
      family: family,
      chapters: chapters,
      authors: [for (final id in authorIds) library.person(id)],
    );
  }

  String titleOf(BookLayout layout) {
    final t = layout.title?.trim() ?? '';
    return t.isEmpty ? tr('Le livre des {0}', [family.name]) : t;
  }

  String namesOf(BookLayout layout) {
    final n = layout.names?.trim();
    if (n != null && n.isNotEmpty) return n;
    final names = [for (final p in authors) p.displayName];
    if (names.isEmpty) return '';
    if (names.length == 1) return names.first;
    return '${names.sublist(0, names.length - 1).join(', ')} et ${names.last}';
  }

  /// Chapitres et questions qui seront imprimés.
  List<BookChapter> printed(BookLayout layout) => [
        for (final c in chapters)
          if (c.questions.where((q) => isPrinted(q, layout)).toList() case final qs when qs.isNotEmpty)
            BookChapter(category: c.category, questions: qs),
      ];

  static bool isPrinted(BookQuestion q, BookLayout layout) =>
      !layout.isHidden(q.key) && q.answers.any((a) => !layout.isHidden(a.key));

  /// Photos de toutes les pages, pour choisir celle de la couverture.
  List<MediaItem> get allPhotos => [
        for (final c in chapters)
          for (final q in c.questions)
            for (final a in q.answers) ...a.photos,
      ];
}
