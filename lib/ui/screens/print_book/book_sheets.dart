import 'package:flutter/material.dart';

import '../../../core/theme/book_theme.dart';
import '../../../data/models/book_layout.dart';
import '../../../data/models/models.dart';
import '../../widgets/media.dart' show StoredImage, photoLegend;
import '../../../core/i18n/i18n.dart';

/// Pages du livre à imprimer, dessinées à l'écran à l'échelle du PDF ([BookSpec], en points) :
/// [scale] = pixels par point. Les éléments se touchent pour les régler ([onSelect]).

const _paper = Color(0xFFFFFCF4);
const _ink = Color(0xFF3F3A33);
const _inkSoft = Color(0xFF67574C);
const _faint = Color(0xFF928170);
const _gold = Color(0xFFC3936A);
const _postit = Color(0xFFFFF4B8);

TextStyle lora(double size, double s, {FontWeight? weight, bool italic = false, Color color = _ink, double? height}) =>
    TextStyle(
      fontFamily: 'LivreLora',
      fontSize: size * s,
      fontWeight: weight,
      fontStyle: italic ? FontStyle.italic : FontStyle.normal,
      color: color,
      height: height,
    );

TextStyle caveat(double size, double s, {Color color = _ink}) =>
    TextStyle(fontFamily: 'LivreCaveat', fontSize: size * s, fontWeight: FontWeight.w600, color: color, height: 1.1);

/// Couleur de texte lisible tirée de la couleur d'un chapitre.
Color chapterInk(Color c) => Color.lerp(c, const Color(0xFF4A3D35), 0.45)!;

/// Une feuille de papier de la taille d'une page (ou plus haute si le texte déborde : on voit alors
/// où la page suivante commence).
class BookSheet extends StatelessWidget {
  const BookSheet({super.key, required this.scale, required this.child, this.color = _paper, this.fixed = false, this.label});

  final double scale;
  final Widget child;
  final Color color;

  /// Page d'une seule hauteur (couverture, titre, chapitre).
  final bool fixed;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final w = BookSpec.pageWidth * scale;
    final h = BookSpec.pageHeight * scale;
    final sheet = Container(
      width: w,
      constraints: fixed ? BoxConstraints.tightFor(width: w, height: h) : BoxConstraints(minHeight: h),
      decoration: BoxDecoration(
        color: color,
        boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 14, offset: Offset(0, 5))],
      ),
      child: fixed ? child : CustomPaint(foregroundPainter: _PageBreaks(h), child: child),
    );
    return Column(
      children: [
        if (label != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(label!, style: BookText.caption(size: 13)),
          ),
        sheet,
      ],
    );
  }
}

class _PageBreaks extends CustomPainter {
  _PageBreaks(this.pageHeight);
  final double pageHeight;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0x99D38E68)
      ..strokeWidth = 1;
    for (var y = pageHeight; y < size.height - 4; y += pageHeight) {
      for (var x = 0.0; x < size.width; x += 10) {
        canvas.drawLine(Offset(x, y), Offset(x + 5, y), paint);
      }
      final tp = TextPainter(
        text: TextSpan(text: tr('page suivante'), style: TextStyle(fontSize: 10, color: Color(0xFFB0643C))),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(size.width - tp.width - 6, y + 2));
    }
  }

  @override
  bool shouldRepaint(_PageBreaks old) => old.pageHeight != pageHeight;
}

/// Un élément de page qu'on touche pour le régler : encadré quand il est choisi.
class Pickable extends StatelessWidget {
  const Pickable({super.key, required this.id, required this.selected, required this.onSelect, required this.child, this.label});

  final String id;
  final String? selected;
  final ValueChanged<String> onSelect;
  final Widget child;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final on = selected == id;
    return Semantics(
      button: true,
      selected: on,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onSelect(id),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: on ? BookColors.terracotta : Colors.transparent, width: 1.5),
            borderRadius: BorderRadius.circular(3),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Ce qui est masqué reste visible dans l'appli, en pointillés, pour pouvoir le remettre.
class HiddenStub extends StatelessWidget {
  const HiddenStub({super.key, required this.text, required this.scale, this.postit = false});

  final String text;
  final double scale;
  final bool postit;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 6 * scale, vertical: 4 * scale),
      decoration: BoxDecoration(
        color: postit ? const Color(0xFFFFFBE0) : null,
        border: Border.all(color: postit ? const Color(0xFFE8D98A) : BookColors.paperEdge),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(text, style: lora(8.5, scale, italic: true, color: _faint)),
    );
  }
}

// ---------------------------------------------------------------------------
// Couverture
// ---------------------------------------------------------------------------

class CoverSheet extends StatelessWidget {
  const CoverSheet({super.key, required this.scale, required this.layout, required this.title, required this.names, required this.selected, required this.onSelect});

  final double scale;
  final BookLayout layout;
  final String title;
  final String names;
  final String? selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final model = layout.coverModel;
    final light = BookSpec.isLightCover(layout.coverColor) && model != CoverModel.full;
    final ink = light ? const Color(0xFF6E2F2A) : const Color(0xFFFBF7EE);
    final ink2 = light ? const Color(0xFF7A5230) : const Color(0xFFE6CDA8);
    final photo = layout.coverPhoto;
    Widget photoBox(double w, double h) => Container(
          width: w,
          height: h,
          decoration: BoxDecoration(
            border: Border.all(color: const Color(0xFFFBF7EE), width: 6 * s),
            boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 10, offset: Offset(0, 4))],
            color: const Color(0xFFB49A7C),
          ),
          child: photo == null
              ? Center(child: Text(tr('Toucher pour choisir une photo'), textAlign: TextAlign.center, style: lora(10, s, italic: true, color: const Color(0xFFFBF7EE))))
              : StoredImage(path: photo),
        );
    return Pickable(
      id: 'cover',
      selected: selected,
      onSelect: onSelect,
      label: tr('Couverture'),
      child: BookSheet(
        scale: s,
        fixed: true,
        color: BookSpec.coverColors[layout.coverColor],
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (model == CoverModel.full) ...[
              if (photo != null) StoredImage(path: photo) else const ColoredBox(color: Color(0xFF9A7B5C)),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x00000000), Color(0x00000000), Color(0xB31E140F)],
                    stops: [0, 0.45, 1],
                  ),
                ),
              ),
            ],
            // Fine bordure dorée des modèles en toile.
            if (model != CoverModel.full)
              Padding(
                padding: EdgeInsets.all(22 * s),
                child: DecoratedBox(decoration: BoxDecoration(border: Border.all(color: _gold.withValues(alpha: 0.8), width: 1))),
              ),
            Padding(
              padding: EdgeInsets.fromLTRB(48 * s, 60 * s, 48 * s, 52 * s),
              child: Column(
                children: [
                  if (model == CoverModel.full) const Spacer(),
                  Text(title, textAlign: TextAlign.center, style: lora(30, s, weight: FontWeight.w600, color: ink, height: 1.15)),
                  if (layout.subtitle.trim().isNotEmpty) ...[
                    SizedBox(height: 10 * s),
                    Text(layout.subtitle, textAlign: TextAlign.center, style: lora(13, s, italic: true, color: ink2)),
                  ],
                  if (model == CoverModel.framed) ...[
                    const Spacer(),
                    photoBox(230 * s, 180 * s),
                    const Spacer(),
                  ],
                  if (model == CoverModel.tree) ...[
                    SizedBox(height: 18 * s),
                    Expanded(child: Image.asset('assets/images/logo.png', fit: BoxFit.contain)),
                    SizedBox(height: 10 * s),
                    Text(names, textAlign: TextAlign.center, style: caveat(17, s, color: light ? const Color(0xFF7A5230) : ink2)),
                  ],
                  if (model == CoverModel.plain) ...[
                    const Spacer(),
                    Container(width: 40 * s, height: 1, color: _gold),
                    SizedBox(height: 12 * s),
                    Text(names, textAlign: TextAlign.center, style: lora(11, s, italic: true, color: ink2)),
                    const Spacer(),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Page de titre, sommaire, ouverture de chapitre
// ---------------------------------------------------------------------------

class TitleSheet extends StatelessWidget {
  const TitleSheet({super.key, required this.scale, required this.title, required this.subtitle, required this.names, required this.printedOn});

  final double scale;
  final String title;
  final String subtitle;
  final String names;
  final String printedOn;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    return BookSheet(
      scale: s,
      fixed: true,
      child: Padding(
        padding: EdgeInsets.fromLTRB(BookSpec.marginX * s, 90 * s, BookSpec.marginX * s, BookSpec.marginBottom * s),
        child: Column(
          children: [
            SizedBox(width: 80 * s, height: 80 * s, child: Image.asset('assets/images/logo.png')),
            SizedBox(height: 18 * s),
            Text(title, textAlign: TextAlign.center, style: lora(26, s, weight: FontWeight.w600, height: 1.15)),
            if (subtitle.trim().isNotEmpty) ...[
              SizedBox(height: 8 * s),
              Text(subtitle, textAlign: TextAlign.center, style: lora(11.5, s, italic: true, color: _inkSoft)),
            ],
            SizedBox(height: 22 * s),
            Container(width: 40 * s, height: 1, color: _gold),
            SizedBox(height: 22 * s),
            if (names.isNotEmpty) ...[
              Text(tr('Raconté par'), style: lora(10, s, color: _inkSoft)),
              SizedBox(height: 4 * s),
              Text(names, textAlign: TextAlign.center, style: lora(11, s, height: 1.5)),
            ],
            const Spacer(),
            Text(printedOn, style: lora(8, s, color: _faint)),
          ],
        ),
      ),
    );
  }
}

class TocSheet extends StatelessWidget {
  const TocSheet({super.key, required this.scale, required this.chapters});

  final double scale;
  final List<BookChapter> chapters;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    return BookSheet(
      scale: s,
      fixed: true,
      child: Padding(
        padding: EdgeInsets.fromLTRB(BookSpec.marginX * s, 70 * s, BookSpec.marginX * s, BookSpec.marginBottom * s),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(tr('Sommaire'), style: lora(20, s, weight: FontWeight.w600)),
            SizedBox(height: 16 * s),
            for (final (i, c) in chapters.indexed)
              Container(
                padding: EdgeInsets.symmetric(vertical: 7 * s),
                decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFDCCFB5), width: 0.6))),
                child: Row(
                  children: [
                    Container(width: 8 * s, height: 8 * s, color: c.color),
                    SizedBox(width: 8 * s),
                    SizedBox(width: 14 * s, child: Text('${i + 1}', style: lora(9, s, color: _faint))),
                    Expanded(child: Text(c.category.title, style: lora(11.5, s))),
                    Text(tr('p. …'), style: lora(10, s, color: _faint)),
                  ],
                ),
              ),
            const Spacer(),
            Text(tr('Les numéros de page sont calculés dans le PDF.'), style: lora(8, s, italic: true, color: _faint)),
          ],
        ),
      ),
    );
  }
}

class ChapterSheet extends StatelessWidget {
  const ChapterSheet({super.key, required this.scale, required this.number, required this.chapter, required this.subtitle});

  final double scale;
  final int number;
  final BookChapter chapter;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final c = chapter.color;
    return BookSheet(
      scale: s,
      fixed: true,
      color: Color.lerp(c, Colors.white, 0.86)!,
      child: Stack(
        children: [
          Positioned(right: 0, top: 150 * s, child: Container(width: 10 * s, height: 70 * s, color: c)),
          Padding(
            padding: EdgeInsets.fromLTRB(BookSpec.marginX * s, 170 * s, BookSpec.marginX * s, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('$number', textAlign: TextAlign.center, style: lora(64, s, weight: FontWeight.w600, color: chapterInk(c), height: 1)),
                SizedBox(height: 8 * s),
                Text(tr('CHAPITRE'), textAlign: TextAlign.center, style: lora(8, s, color: chapterInk(c)).copyWith(letterSpacing: 2 * s)),
                SizedBox(height: 10 * s),
                Text(chapter.category.title, textAlign: TextAlign.center, style: lora(26, s, weight: FontWeight.w600, height: 1.2)),
                SizedBox(height: 14 * s),
                Center(child: Container(width: 40 * s, height: 1, color: _gold)),
                SizedBox(height: 14 * s),
                Text(subtitle, textAlign: TextAlign.center, style: lora(10.5, s, italic: true, color: _inkSoft, height: 1.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Page d'une question
// ---------------------------------------------------------------------------

class QuestionSheet extends StatelessWidget {
  const QuestionSheet({
    super.key,
    required this.scale,
    required this.chapter,
    required this.question,
    required this.layout,
    required this.selected,
    required this.onSelect,
    required this.onHide,
    required this.authorOf,
  });

  final double scale;
  final BookChapter chapter;
  final BookQuestion question;
  final BookLayout layout;
  final String? selected;
  final ValueChanged<String> onSelect;

  /// Masquer d'un geste (le × d'un post-it).
  final ValueChanged<String> onHide;
  final String Function(UserId) authorOf;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final hiddenQuestion = layout.isHidden(question.key);
    final body = layout.bodySize;
    Widget pick(String id, Widget child, {String? label}) =>
        Pickable(id: id, selected: selected, onSelect: onSelect, label: label, child: child);

    final children = <Widget>[
      Text(chapter.category.title.toUpperCase(), style: lora(7, s, color: chapterInk(chapter.color)).copyWith(letterSpacing: 1.3 * s)),
      SizedBox(height: 4 * s),
      pick(
        question.key,
        Padding(
          padding: EdgeInsets.all(2 * s),
          child: Text(question.question.fullTitle, style: lora(body + 6, s, weight: FontWeight.w600, height: 1.25)),
        ),
        label: tr('Question'),
      ),
      if (hiddenQuestion) ...[
        SizedBox(height: 6 * s),
        HiddenStub(scale: s, text: tr('Question masquée : elle ne sera pas imprimée. La toucher pour la remettre.')),
      ],
      SizedBox(height: layout.gap(question.key) * s),
    ];

    for (final a in question.answers) {
      final hidden = layout.isHidden(a.key);
      final who = authorOf(a.answer.userId);
      children.add(SizedBox(height: layout.gap(a.key) * s));
      if (hidden) {
        children.add(pick(a.key, HiddenStub(scale: s, text: tr('Réponse de {0} masquée (non imprimée)', [who]))));
        continue;
      }
      final date = layout.showDates ? a.answer.memoryDate : '';
      children.add(pick(
        a.key,
        Padding(
          padding: EdgeInsets.all(2 * s),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (layout.showAuthors || date.isNotEmpty)
                Text(
                  [if (layout.showAuthors) who, if (date.isNotEmpty) date].join(' · '),
                  style: lora(body - 2.5, s, weight: FontWeight.w600, color: const Color(0xFF8A6A55)),
                ),
              Text(a.answer.text.trim(), textAlign: TextAlign.justify, style: lora(body, s, height: 1.55)),
            ],
          ),
        ),
        label: tr('Réponse de {0}', [who]),
      ));
      if (layout.showPhotos) {
        for (final m in a.photos) {
          final key = 'm:${m.id}';
          children.add(SizedBox(height: layout.gap(key) * s));
          if (layout.isHidden(key)) {
            children.add(pick(key, HiddenStub(scale: s, text: tr('Photo masquée (non imprimée)'))));
            continue;
          }
          final w = BookSpec.photoWidths[layout.photoSizeOf(key)] * s;
          final legend = photoLegend(m.caption, m.takenYear);
          children.add(Align(
            alignment: Alignment.centerLeft,
            child: pick(
              key,
              Container(
                width: w,
                padding: EdgeInsets.fromLTRB(4 * s, 4 * s, 4 * s, legend.isEmpty ? 4 * s : 2 * s),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 3, offset: Offset(0, 1))],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AspectRatio(aspectRatio: 4 / 3, child: StoredImage(path: m.path)),
                    if (legend.isNotEmpty)
                      Padding(
                        padding: EdgeInsets.only(top: 2 * s),
                        child: Text(legend, textAlign: TextAlign.center, style: caveat(11, s)),
                      ),
                  ],
                ),
              ),
              label: tr('Photo'),
            ),
          ));
        }
      }
      if (layout.showPostits) {
        for (final c in a.postits) {
          final key = 'c:${c.id}';
          children.add(SizedBox(height: layout.gap(key) * s));
          if (layout.isHidden(key)) {
            children.add(pick(key, HiddenStub(scale: s, postit: true, text: tr('Post-it de {0} masqué · le toucher pour le remettre', [authorOf(c.userId)]))));
            continue;
          }
          children.add(Align(
            alignment: Alignment.centerLeft,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                pick(
                  key,
                  Transform.rotate(
                    angle: c.id.isEven ? 0.02 : -0.02,
                    child: Container(
                      constraints: BoxConstraints(maxWidth: 220 * s),
                      padding: EdgeInsets.fromLTRB(8 * s, 6 * s, 10 * s, 6 * s),
                      decoration: const BoxDecoration(
                        color: _postit,
                        boxShadow: [BoxShadow(color: Color(0x24000000), blurRadius: 4, offset: Offset(0, 2))],
                      ),
                      child: Text('${c.text.trim()} – ${authorOf(c.userId)}', style: caveat(13, s)),
                    ),
                  ),
                  label: tr('Post-it'),
                ),
                Positioned(
                  top: -14,
                  right: -14,
                  child: IconButton(
                    tooltip: tr('Masquer ce post-it'),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => onHide(key),
                    icon: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: BookColors.paperLight,
                        border: Border.all(color: BookColors.paperEdge),
                      ),
                      child: const Icon(Icons.close_rounded, size: 14, color: BookColors.inkSoft),
                    ),
                  ),
                ),
              ],
            ),
          ));
        }
      }
    }

    return BookSheet(
      scale: s,
      child: Opacity(
        opacity: hiddenQuestion ? 0.5 : 1,
        child: Padding(
          padding: EdgeInsets.fromLTRB(BookSpec.marginX * s, BookSpec.marginTop * s, BookSpec.marginX * s, BookSpec.marginBottom * s),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      ),
    );
  }
}
