import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/router/navigation.dart';
import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/library.dart';
import '../../data/models/models.dart';
import '../../state/local_store.dart';
import 'avatars.dart';
import 'media.dart' show AnswerMediaIcons;
import 'ornaments.dart';
import 'paper.dart';

/// Aperçu d'un souvenir (une réponse) : chapitre, question, extrait, auteur.
/// Un ruban « nouveau » signale une page de la famille écrite depuis la dernière visite,
/// un signet rouge une page mise en favori ; [highlight] surligne le mot cherché.
class MemoryCard extends ConsumerWidget {
  const MemoryCard({super.key, required this.answer, required this.library, this.highlight});

  final Answer answer;
  final Library library;
  final String? highlight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(localStoreProvider);
    final question = library.question(answer.questionId);
    if (question == null) return const SizedBox.shrink();
    final chapter = library.chapterNumber(question.categoryId);
    final color = library.categoryOf(question)?.color ?? BookColors.chapter(chapter - 1);
    final author = library.person(answer.userId);
    final mine = answer.userId == library.me.id;
    final isNew = !mine && isNewAnswer(answer, store);
    final note = store.marginNote(answer.id);

    final card = Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: PaperSheet(
        accent: color,
        padding: const EdgeInsets.fromLTRB(26, 16, 16, 14),
        onTap: () => context.openQuestion(question.id),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'CHAPITRE ${toRoman(chapter)}  ·  PAGE ${library.pageNumber(question.id)}',
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: BookText.label(size: 10.5, color: BookColors.deepen(color, 0.3)),
                  ),
                ),
                if (mine) WaxSeal(size: 22, color: color),
              ],
            ),
            const SizedBox(height: 6),
            Text(question.fullTitle, style: BookText.question(size: 19.5)),
            const SizedBox(height: 8),
            HighlightedText(
              excerptAround(answer.preview, highlight),
              query: highlight,
              maxLines: 3,
              style: BookText.prose(size: 15.5, color: BookColors.inkSoft),
            ),
            if (note != null) ...[
              const SizedBox(height: 8),
              Text('✎ $note', maxLines: 2, overflow: TextOverflow.ellipsis, style: BookText.hand(size: 18, color: BookColors.slate)),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                PersonAvatar(person: author, size: 26),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    author.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BookText.body(size: 14.5).copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                AnswerMediaIcons(answerId: answer.id),
                const SizedBox(width: 10),
                Text(relativeFrenchDate(answer.lastUpdated), style: BookText.caption(size: 13)),
              ],
            ),
          ],
        ),
      ),
    );
    if (!isNew) return card;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        card,
        const Positioned(top: 8, right: -4, child: NewRibbon()),
      ],
    );
  }
}

/// Page d'un proche écrite depuis la dernière visite, et pas encore ouverte.
bool isNewAnswer(Answer answer, LocalStore store) {
  final previous = store.previousVisit;
  final updated = answer.lastUpdated;
  if (previous == null || updated == null) return false;
  return updated.isAfter(previous) && !store.isSeen(answer.id, updated);
}

/// Petit ruban « nouveau » qui dépasse du bord de la carte.
class NewRibbon extends StatelessWidget {
  const NewRibbon({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 3, 8, 3),
      decoration: BoxDecoration(
        color: BookColors.rose,
        borderRadius: const BorderRadius.horizontal(left: Radius.circular(10)),
        boxShadow: [BoxShadow(color: BookColors.leatherDark.withValues(alpha: 0.2), blurRadius: 3, offset: const Offset(0, 1))],
      ),
      child: Text('NOUVEAU', style: BookText.label(size: 10, color: Colors.white)),
    );
  }
}

/// Signet rouge qui pend en haut d'une page mise de côté.
class BookmarkRibbon extends StatelessWidget {
  const BookmarkRibbon({super.key, this.height = 30, this.color = BookColors.seal});

  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: Size(height * 0.5, height), painter: _RibbonPainter(color));
  }
}

class _RibbonPainter extends CustomPainter {
  _RibbonPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(size.width / 2, size.height * 0.78)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawShadow(path, Colors.black, 2, false);
    canvas.drawPath(path, Paint()..color = color);
    canvas.drawLine(
      Offset(size.width * 0.2, 0),
      Offset(size.width * 0.2, size.height * 0.85),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.25)
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_RibbonPainter oldDelegate) => oldDelegate.color != color;
}

/// Extrait centré sur le mot cherché, pour qu'il soit visible dans les trois lignes.
String excerptAround(String text, String? query) {
  final q = query?.trim().toLowerCase() ?? '';
  if (q.length < 2) return text;
  final index = text.toLowerCase().indexOf(q);
  if (index < 90) return text;
  final start = text.lastIndexOf(' ', index - 40);
  return '…${text.substring(start < 0 ? index - 40 : start + 1)}';
}

/// Texte où les occurrences de [query] sont surlignées d'un trait de stabilo.
class HighlightedText extends StatelessWidget {
  const HighlightedText(this.text, {super.key, required this.style, this.query, this.maxLines});

  final String text;
  final String? query;
  final TextStyle style;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final q = query?.trim().toLowerCase() ?? '';
    if (q.length < 2) {
      return Text(text, maxLines: maxLines, overflow: maxLines == null ? null : TextOverflow.ellipsis, style: style);
    }
    final lower = text.toLowerCase();
    final spans = <TextSpan>[];
    var from = 0;
    while (true) {
      final i = lower.indexOf(q, from);
      if (i < 0) break;
      if (i > from) spans.add(TextSpan(text: text.substring(from, i)));
      spans.add(TextSpan(
        text: text.substring(i, i + q.length),
        style: TextStyle(
          background: Paint()
            ..color = const Color(0xFFFFE27A).withValues(alpha: 0.75)
            ..style = PaintingStyle.fill,
          color: BookColors.ink,
        ),
      ));
      from = i + q.length;
    }
    spans.add(TextSpan(text: text.substring(from)));
    return Text.rich(
      TextSpan(style: style, children: spans),
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
    );
  }
}
