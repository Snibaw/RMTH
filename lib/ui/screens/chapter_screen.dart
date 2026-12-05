import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/router/navigation.dart';
import '../../core/theme/book_theme.dart';
import '../../data/library.dart';
import '../../data/models/models.dart';
import '../../state/providers.dart';
import '../widgets/avatars.dart';
import '../widgets/book_page.dart';
import '../widgets/ornaments.dart';
import '../widgets/paper.dart';

class ChapterScreen extends ConsumerWidget {
  const ChapterScreen({super.key, required this.categoryId});

  final int categoryId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncBook<Library>(
      value: ref.watch(libraryProvider),
      backLabel: 'Sommaire',
      builder: (library) {
        final category = library.category(categoryId);
        if (category == null) {
          return const BookPage(backLabel: 'Sommaire', children: [EmptyNote('Ce chapitre est introuvable.')]);
        }
        return _ChapterContent(category: category, library: library);
      },
    );
  }
}

class _ChapterContent extends ConsumerWidget {
  const _ChapterContent({required this.category, required this.library});

  final Category category;
  final Library library;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final number = library.chapterNumber(category.id);
    final color = category.color ?? BookColors.chapter(number - 1);
    final questions = library.questionsOf(category.id);
    final done = library.myPagesIn(category.id);

    return BookPage(
      backLabel: 'Sommaire',
      tint: category.pageColor,
      onRefresh: () => refreshBook(ref),
      children: [
        const SizedBox(height: 12),
        Center(child: ChapterLabel(number, color: color)),
        const SizedBox(height: 10),
        if (category.icon != null)
          Center(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Image.memory(category.icon!, height: 52, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
            ),
          ),
        Text(category.title, textAlign: TextAlign.center, style: BookText.display(size: 40)),
        const OrnamentDivider(padding: EdgeInsets.symmetric(vertical: 16, horizontal: 40)),
        Text(
          done == 0
              ? 'Aucune page écrite sur ${questions.length} pour l\'instant.'
              : '$done ${done == 1 ? 'page écrite' : 'pages écrites'} sur ${questions.length}',
          textAlign: TextAlign.center,
          style: BookText.caption(size: 15.5),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: ProgressThread(value: library.myProgressIn(category.id), color: color),
        ),
        const SizedBox(height: 30),
        if (questions.isEmpty) const EmptyNote('Ce chapitre n\'a pas encore de questions.'),
        for (final question in questions) _QuestionEntry(question: question, library: library, color: color),
      ],
    );
  }
}

class _QuestionEntry extends StatelessWidget {
  const _QuestionEntry({required this.question, required this.library, required this.color});

  final Question question;
  final Library library;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final mine = library.myAnswerFor(question.id);
    final answers = library.answersFor(question.id);
    final preview = mine ?? (answers.isEmpty ? null : answers.first);
    final page = library.pageNumber(question.id);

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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text(question.fullTitle, style: BookText.question(size: 20.5))),
                if (mine != null) ...[const SizedBox(width: 10), WaxSeal(size: 24, color: color)],
              ],
            ),
            const SizedBox(height: 8),
            if (preview != null)
              Text(
                preview.text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: BookText.prose(size: 15.5, color: BookColors.inkSoft),
              )
            else
              Text('Page encore blanche…', style: BookText.caption(size: 15, color: BookColors.inkFaint)),
            const SizedBox(height: 12),
            Row(
              children: [
                AvatarStack(people: library.authorsOf(question.id), size: 26),
                const Spacer(),
                Text('p. $page', style: BookText.caption(size: 13.5, color: BookColors.inkFaint)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
