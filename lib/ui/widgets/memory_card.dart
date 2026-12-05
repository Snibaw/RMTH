import 'package:flutter/material.dart';

import '../../core/router/navigation.dart';
import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/library.dart';
import '../../data/models/models.dart';
import 'avatars.dart';
import 'ornaments.dart';
import 'paper.dart';

/// Aperçu d'un souvenir (une réponse) : chapitre, question, extrait, auteur.
class MemoryCard extends StatelessWidget {
  const MemoryCard({super.key, required this.answer, required this.library});

  final Answer answer;
  final Library library;

  @override
  Widget build(BuildContext context) {
    final question = library.question(answer.questionId);
    if (question == null) return const SizedBox.shrink();
    final chapter = library.chapterNumber(question.categoryId);
    final color = library.categoryOf(question)?.color ?? BookColors.chapter(chapter - 1);
    final author = library.person(answer.userId);
    final mine = answer.userId == library.me.id;

    return Padding(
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
                    style: BookText.label(size: 10.5, color: BookColors.deepen(color, 0.3)),
                  ),
                ),
                if (mine) WaxSeal(size: 22, color: color),
              ],
            ),
            const SizedBox(height: 6),
            Text(question.fullTitle, style: BookText.question(size: 19.5)),
            const SizedBox(height: 8),
            Text(
              answer.text,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: BookText.prose(size: 15.5, color: BookColors.inkSoft),
            ),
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
                Text(formatFrenchDate(answer.lastUpdated), style: BookText.caption(size: 13)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
