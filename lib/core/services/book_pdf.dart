import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../data/models/book_layout.dart';
import '../../data/models/models.dart';
import '../utils/formatters.dart' show formatFrenchMonthYear;
import '../../core/i18n/i18n.dart';

/// Fabrique le PDF du livre de famille, page par page comme l'écran d'édition ([BookSpec]) :
/// couverture, page de titre, sommaire, puis chaque chapitre (une page d'ouverture, et une
/// nouvelle page pour chaque question). Les photos sont téléchargées une à une ([photoBytes]).
class BookPdf {
  BookPdf({required this.content, required this.layout, required this.photoBytes, this.onProgress});

  final BookContent content;
  final BookLayout layout;
  final Future<Uint8List?> Function(String path) photoBytes;

  /// Avancement (0 à 1) pendant le téléchargement des photos.
  final void Function(double)? onProgress;

  static const _format = PdfPageFormat(BookSpec.pageWidth, BookSpec.pageHeight);
  static const _paper = PdfColor.fromInt(0xFFFFFCF4);
  static const _ink = PdfColor.fromInt(0xFF3F3A33);
  static const _inkSoft = PdfColor.fromInt(0xFF67574C);
  static const _faint = PdfColor.fromInt(0xFF928170);
  static const _gold = PdfColor.fromInt(0xFFC3936A);
  static const _author = PdfColor.fromInt(0xFF8A6A55);
  static const _postit = PdfColor.fromInt(0xFFFFF4B8);

  late pw.Font _regular;
  late pw.Font _italic;
  late pw.Font _semi;
  late pw.Font _hand;
  late pw.MemoryImage _tree;
  final _photos = <String, pw.MemoryImage>{};

  Future<Uint8List> build() async {
    Future<pw.Font> font(String name) async => pw.Font.ttf(await rootBundle.load('assets/fonts/livre/$name.ttf'));
    _regular = await font('Lora-Regular');
    _italic = await font('Lora-Italic');
    _semi = await font('Lora-SemiBold');
    _hand = await font('Caveat-SemiBold');
    _tree = pw.MemoryImage((await rootBundle.load('assets/images/logo.png')).buffer.asUint8List());
    await _loadPhotos();

    // Deux passes : la première compte les pages de chaque chapitre pour le sommaire.
    final first = _document(null);
    await first.save();
    return _document(List.of(_chapterPages)).save();
  }

  final _chapterPages = <int>[];

  Future<void> _loadPhotos() async {
    final paths = <String>{
      if (layout.coverPhoto case final p? when layout.coverModel != CoverModel.tree && layout.coverModel != CoverModel.plain) p,
      if (layout.showPhotos)
        for (final c in content.printed(layout))
          for (final q in c.questions)
            for (final a in q.answers)
              if (!layout.isHidden(a.key))
                for (final m in a.photos)
                  if (!layout.isHidden('m:${m.id}')) m.path,
    }.toList();
    for (var i = 0; i < paths.length; i++) {
      onProgress?.call(i / paths.length);
      final bytes = await photoBytes(paths[i]);
      if (bytes == null) continue;
      try {
        _photos[paths[i]] = pw.MemoryImage(bytes);
      } catch (_) {
        // Format d'image inconnu : la photo est laissée de côté.
      }
    }
    onProgress?.call(1);
  }

  pw.TextStyle _t(double size, {pw.Font? font, PdfColor color = _ink, double? spacing, double? height}) =>
      pw.TextStyle(font: font ?? _regular, fontSize: size, color: color, letterSpacing: spacing, lineSpacing: height);

  pw.Document _document(List<int>? tocPages) {
    final doc = pw.Document(
      title: content.titleOf(layout),
      author: tr('Raconte Moi Ton Histoire'),
      theme: pw.ThemeData.withFont(base: _regular, italic: _italic, bold: _semi),
    );
    final chapters = content.printed(layout);
    _chapterPages.clear();

    doc.addPage(_cover());
    doc.addPage(_titlePage());
    if (layout.showToc) doc.addPage(_toc(chapters, tocPages));
    for (final (i, chapter) in chapters.indexed) {
      _chapterPages.add(doc.document.pdfPageList.pages.length + 1);
      doc.addPage(_chapterOpening(i + 1, chapter));
      for (final q in chapter.questions) {
        doc.addPage(_question(chapter, q));
      }
    }
    doc.addPage(_colophon());
    return doc;
  }

  pw.Page _page(pw.Widget child, {PdfColor color = _paper}) => pw.Page(
        pageFormat: _format,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Container(width: BookSpec.pageWidth, height: BookSpec.pageHeight, color: color, child: child),
      );

  pw.Page _cover() {
    final model = layout.coverModel;
    final c = BookSpec.coverColors[layout.coverColor];
    final light = BookSpec.isLightCover(layout.coverColor) && model != CoverModel.full;
    final ink = light ? const PdfColor.fromInt(0xFF6E2F2A) : const PdfColor.fromInt(0xFFFBF7EE);
    final ink2 = light ? const PdfColor.fromInt(0xFF7A5230) : const PdfColor.fromInt(0xFFE6CDA8);
    final photo = _photos[layout.coverPhoto];
    final title = content.titleOf(layout);
    final names = content.namesOf(layout);
    return _page(
      pw.Stack(
        fit: pw.StackFit.expand,
        children: [
          if (model == CoverModel.full) ...[
            if (photo != null) pw.Image(photo, fit: pw.BoxFit.cover) else pw.Container(color: const PdfColor.fromInt(0xFF9A7B5C)),
            pw.Container(
              decoration: const pw.BoxDecoration(
                gradient: pw.LinearGradient(
                  begin: pw.Alignment.topCenter,
                  end: pw.Alignment.bottomCenter,
                  colors: [PdfColor(0, 0, 0, 0), PdfColor(0, 0, 0, 0), PdfColor(0.12, 0.08, 0.06, 0.7)],
                  stops: [0, 0.45, 1],
                ),
              ),
            ),
          ],
          if (model != CoverModel.full)
            pw.Padding(
              padding: const pw.EdgeInsets.all(22),
              child: pw.Container(decoration: pw.BoxDecoration(border: pw.Border.all(color: _gold, width: 0.8))),
            ),
          pw.Padding(
            padding: const pw.EdgeInsets.fromLTRB(48, 60, 48, 52),
            child: pw.Column(
              children: [
                if (model == CoverModel.full) pw.Spacer(),
                pw.Text(title, textAlign: pw.TextAlign.center, style: _t(30, font: _semi, color: ink)),
                if (layout.subtitle.trim().isNotEmpty) ...[
                  pw.SizedBox(height: 10),
                  pw.Text(layout.subtitle, textAlign: pw.TextAlign.center, style: _t(13, font: _italic, color: ink2)),
                ],
                if (model == CoverModel.framed) ...[
                  pw.Spacer(),
                  pw.Container(
                    width: 230,
                    height: 180,
                    decoration: pw.BoxDecoration(
                      color: const PdfColor.fromInt(0xFFB49A7C),
                      border: pw.Border.all(color: const PdfColor.fromInt(0xFFFBF7EE), width: 6),
                    ),
                    child: photo == null ? null : pw.Image(photo, fit: pw.BoxFit.cover),
                  ),
                  pw.Spacer(),
                ],
                if (model == CoverModel.tree) ...[
                  pw.SizedBox(height: 18),
                  pw.Expanded(child: pw.Image(_tree, fit: pw.BoxFit.contain)),
                  pw.SizedBox(height: 10),
                  pw.Text(names, textAlign: pw.TextAlign.center, style: _t(17, font: _hand, color: light ? const PdfColor.fromInt(0xFF7A5230) : ink2)),
                ],
                if (model == CoverModel.plain) ...[
                  pw.Spacer(),
                  pw.Container(width: 40, height: 0.8, color: _gold),
                  pw.SizedBox(height: 12),
                  pw.Text(names, textAlign: pw.TextAlign.center, style: _t(11, font: _italic, color: ink2)),
                  pw.Spacer(),
                ],
              ],
            ),
          ),
        ],
      ),
      color: PdfColor.fromInt(c.toARGB32()),
    );
  }

  pw.Page _titlePage() {
    final names = content.namesOf(layout);
    return _page(pw.Padding(
      padding: const pw.EdgeInsets.fromLTRB(BookSpec.marginX, 90, BookSpec.marginX, BookSpec.marginBottom),
      child: pw.Column(
        children: [
          pw.SizedBox(width: 80, height: 80, child: pw.Image(_tree)),
          pw.SizedBox(height: 18),
          pw.Text(content.titleOf(layout), textAlign: pw.TextAlign.center, style: _t(26, font: _semi)),
          if (layout.subtitle.trim().isNotEmpty) ...[
            pw.SizedBox(height: 8),
            pw.Text(layout.subtitle, textAlign: pw.TextAlign.center, style: _t(11.5, font: _italic, color: _inkSoft)),
          ],
          pw.SizedBox(height: 22),
          pw.Container(width: 40, height: 0.8, color: _gold),
          pw.SizedBox(height: 22),
          if (names.isNotEmpty) ...[
            pw.Text(tr('Raconté par'), style: _t(10, color: _inkSoft)),
            pw.SizedBox(height: 4),
            pw.Text(names, textAlign: pw.TextAlign.center, style: _t(11)),
          ],
          pw.Spacer(),
          pw.Text(tr('Imprimé en {0}', [formatFrenchMonthYear(DateTime.now())]), style: _t(8, color: _faint)),
        ],
      ),
    ));
  }

  pw.Page _toc(List<BookChapter> chapters, List<int>? pages) => _page(pw.Padding(
        padding: const pw.EdgeInsets.fromLTRB(BookSpec.marginX, 70, BookSpec.marginX, BookSpec.marginBottom),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Text(tr('Sommaire'), style: _t(20, font: _semi)),
            pw.SizedBox(height: 16),
            for (final (i, c) in chapters.indexed)
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(vertical: 7),
                decoration: const pw.BoxDecoration(
                  border: pw.Border(bottom: pw.BorderSide(color: PdfColor.fromInt(0xFFDCCFB5), width: 0.6)),
                ),
                child: pw.Row(
                  children: [
                    pw.Container(width: 8, height: 8, color: PdfColor.fromInt(c.color.toARGB32())),
                    pw.SizedBox(width: 8),
                    pw.SizedBox(width: 14, child: pw.Text('${i + 1}', style: _t(9, color: _faint))),
                    pw.Expanded(child: pw.Text(c.category.title, style: _t(11.5))),
                    pw.Text(pages == null || i >= pages.length ? '' : '${pages[i]}', style: _t(10, color: _inkSoft)),
                  ],
                ),
              ),
          ],
        ),
      ));

  static PdfColor _lerp(PdfColor a, PdfColor b, double t) =>
      PdfColor(a.red + (b.red - a.red) * t, a.green + (b.green - a.green) * t, a.blue + (b.blue - a.blue) * t);

  pw.Page _chapterOpening(int number, BookChapter chapter) {
    final c = PdfColor.fromInt(chapter.color.toARGB32());
    final deep = _lerp(c, const PdfColor.fromInt(0xFF4A3D35), 0.45);
    final authors = <String>{
      for (final q in chapter.questions)
        for (final a in q.answers)
          if (!layout.isHidden(a.key)) a.author.displayName,
    };
    final answers = chapter.questions.fold<int>(0, (n, q) => n + q.answers.where((a) => !layout.isHidden(a.key)).length);
    return _page(
      pw.Stack(
        children: [
          pw.Positioned(right: 0, top: 150, child: pw.Container(width: 10, height: 70, color: c)),
          pw.Padding(
            padding: const pw.EdgeInsets.fromLTRB(BookSpec.marginX, 170, BookSpec.marginX, 0),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                pw.Text('$number', textAlign: pw.TextAlign.center, style: _t(64, font: _semi, color: deep)),
                pw.SizedBox(height: 8),
                pw.Text(tr('CHAPITRE'), textAlign: pw.TextAlign.center, style: _t(8, color: deep, spacing: 2)),
                pw.SizedBox(height: 10),
                pw.Text(chapter.category.title, textAlign: pw.TextAlign.center, style: _t(26, font: _semi)),
                pw.SizedBox(height: 14),
                pw.Center(child: pw.Container(width: 40, height: 0.8, color: _gold)),
                pw.SizedBox(height: 14),
                pw.Text(
                  chapterSubtitle(chapter.questions.length, answers, authors.toList()),
                  textAlign: pw.TextAlign.center,
                  style: _t(10.5, font: _italic, color: _inkSoft),
                ),
              ],
            ),
          ),
        ],
      ),
      color: _lerp(c, PdfColors.white, 0.86),
    );
  }

  pw.MultiPage _question(BookChapter chapter, BookQuestion q) {
    final body = layout.bodySize;
    final deep = _lerp(PdfColor.fromInt(chapter.color.toARGB32()), const PdfColor.fromInt(0xFF4A3D35), 0.45);
    final widgets = <pw.Widget>[
      pw.Text(chapter.category.title.toUpperCase(), style: _t(7, color: deep, spacing: 1.3)),
      pw.SizedBox(height: 4),
      pw.Padding(
        padding: const pw.EdgeInsets.all(2),
        child: pw.Text(q.question.fullTitle, style: _t(body + 6, font: _semi)),
      ),
      pw.SizedBox(height: layout.gap(q.key)),
    ];
    for (final a in q.answers) {
      if (layout.isHidden(a.key)) continue;
      widgets.add(pw.SizedBox(height: layout.gap(a.key)));
      final date = layout.showDates ? a.answer.memoryDate : '';
      if (layout.showAuthors || date.isNotEmpty) {
        widgets.add(pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 2),
          child: pw.Text(
            [if (layout.showAuthors) a.author.displayName, if (date.isNotEmpty) date].join(' · '),
            style: _t(body - 2.5, font: _semi, color: _author),
          ),
        ));
      }
      // Le texte peut continuer sur la page suivante.
      for (final para in a.answer.text.trim().split(RegExp(r'\n+'))) {
        if (para.trim().isEmpty) continue;
        widgets.add(pw.Paragraph(
          text: para.trim(),
          textAlign: pw.TextAlign.justify,
          margin: pw.EdgeInsets.zero,
          padding: const pw.EdgeInsets.symmetric(horizontal: 2),
          style: _t(body, height: body * 0.55),
        ));
      }
      if (layout.showPhotos) {
        for (final m in a.photos) {
          final key = 'm:${m.id}';
          final image = _photos[m.path];
          if (layout.isHidden(key) || image == null) continue;
          final w = BookSpec.photoWidths[layout.photoSizeOf(key)];
          final legend = [m.caption.trim(), if (m.takenYear != null) '${m.takenYear}'].where((s) => s.isNotEmpty).join(', ');
          widgets.add(pw.SizedBox(height: layout.gap(key)));
          widgets.add(pw.Align(
            alignment: pw.Alignment.centerLeft,
            child: pw.Container(
              width: w,
              padding: const pw.EdgeInsets.all(4),
              color: PdfColors.white,
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                  pw.SizedBox(height: (w - 8) * 3 / 4, child: pw.Image(image, fit: pw.BoxFit.cover)),
                  if (legend.isNotEmpty)
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(top: 2),
                      child: pw.Text(legend, textAlign: pw.TextAlign.center, style: _t(11, font: _hand)),
                    ),
                ],
              ),
            ),
          ));
        }
      }
      if (layout.showPostits) {
        for (final c in a.postits) {
          final key = 'c:${c.id}';
          if (layout.isHidden(key)) continue;
          widgets.add(pw.SizedBox(height: layout.gap(key)));
          widgets.add(pw.Align(
            alignment: pw.Alignment.centerLeft,
            child: pw.Transform.rotate(
              angle: c.id.isEven ? -0.02 : 0.02,
              child: pw.Container(
                constraints: const pw.BoxConstraints(maxWidth: 220),
                padding: const pw.EdgeInsets.fromLTRB(8, 6, 10, 6),
                color: _postit,
                child: pw.Text('${c.text.trim()} – ${authorName(c.userId)}', style: _t(13, font: _hand)),
              ),
            ),
          ));
        }
      }
    }
    return pw.MultiPage(
      pageTheme: pw.PageTheme(
        pageFormat: _format,
        margin: const pw.EdgeInsets.fromLTRB(BookSpec.marginX, BookSpec.marginTop, BookSpec.marginX, 30),
        buildBackground: (_) => pw.FullPage(ignoreMargins: true, child: pw.Container(color: _paper)),
      ),
      maxPages: 60,
      footer: (context) => pw.Container(
        alignment: pw.Alignment.centerRight,
        height: 24,
        child: pw.Text('${context.pageNumber}', style: _t(8, font: _italic, color: _faint)),
      ),
      build: (_) => widgets,
    );
  }

  String authorName(UserId id) {
    for (final c in content.chapters) {
      for (final q in c.questions) {
        for (final a in q.answers) {
          if (a.author.id == id) return a.author.displayName;
        }
      }
    }
    for (final m in content.family.members) {
      if (m.id == id) return m.displayName;
    }
    return tr('un proche');
  }

  pw.Page _colophon() => _page(pw.Center(
        child: pw.Column(
          mainAxisSize: pw.MainAxisSize.min,
          children: [
            pw.SizedBox(width: 50, height: 50, child: pw.Image(_tree)),
            pw.SizedBox(height: 10),
            pw.Text(tr('Livre composé avec l\'application'), style: _t(9, font: _italic, color: _faint)),
            pw.Text(tr('Raconte Moi Ton Histoire'), style: _t(10, color: _inkSoft)),
          ],
        ),
      ));
}

/// « 4 questions, 13 réponses, racontées par Jeanne, Henri et Claire. »
String chapterSubtitle(int questions, int answers, List<String> authors) {
  final q = questions > 1 ? tr('{0} questions', [questions]) : tr('1 question');
  final a = answers > 1 ? tr('{0} réponses', [answers]) : tr('1 réponse');
  if (authors.isEmpty) return '$q, $a.';
  final who = authors.length == 1
      ? authors.first
      : '${authors.sublist(0, authors.length - 1).join(', ')} et ${authors.last}';
  return tr('{0}, {1}, racontées par {2}.', [q, a, who]);
}
