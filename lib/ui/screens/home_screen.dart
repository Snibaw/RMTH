import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/router/navigation.dart';
import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/library.dart';
import '../../data/models/models.dart';
import '../../state/providers.dart';
import '../widgets/avatars.dart';
import '../widgets/book_page.dart';
import '../widgets/ornaments.dart';
import '../widgets/paper.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncBook<Library>(
      value: ref.watch(libraryProvider),
      builder: (library) => _HomeContent(library: library),
    );
  }
}

class _HomeContent extends ConsumerWidget {
  const _HomeContent({required this.library});

  final Library library;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = library.me;
    final firstName = me.firstname.isNotEmpty ? me.firstname : me.displayName;
    final familyPages = library.answers.length;
    final percent = (library.myProgress * 100).round();

    return BookPage(
      onRefresh: () => refreshBook(ref),
      children: [
        SectionLabel('Bienvenue, $firstName'),
        const SizedBox(height: 6),
        Text('Le livre de ton héritage', style: BookText.display(size: 34)),
        const SizedBox(height: 24),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$familyPages', style: BookText.number(size: 48)),
                  const SizedBox(height: 2),
                  Text(
                    familyPages <= 1 ? 'page écrite ensemble' : 'pages écrites ensemble',
                    style: BookText.caption(),
                  ),
                ],
              ),
            ),
            AvatarStack(people: library.knownPeople, size: 32),
          ],
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  style: BookText.body(size: 15, color: BookColors.inkSoft),
                  children: [
                    const TextSpan(text: 'Tu as écrit '),
                    TextSpan(
                      text: '${library.myPagesCount}',
                      style: const TextStyle(fontWeight: FontWeight.w700, color: BookColors.ink),
                    ),
                    TextSpan(text: ' des ${library.totalPages} pages de ton livre.'),
                  ],
                ),
              ),
            ),
            Text('$percent %', style: BookText.label(size: 12, color: BookColors.terracotta)),
          ],
        ),
        const SizedBox(height: 8),
        ProgressThread(value: library.myProgress, color: BookColors.terracotta),
        const SizedBox(height: 34),
        _DailyNote(library: library),
        const OrnamentDivider(label: 'Sommaire', padding: EdgeInsets.only(top: 34, bottom: 6)),
        if (library.categories.isEmpty) const EmptyNote('Le sommaire est encore vide.'),
        for (var i = 0; i < library.categories.length; i++)
          _TableOfContentsEntry(category: library.categories[i], number: i + 1, library: library),
      ],
    );
  }
}

/// La question du jour, présentée comme une note glissée et scotchée dans le livre.
class _DailyNote extends StatelessWidget {
  const _DailyNote({required this.library});

  final Library library;

  @override
  Widget build(BuildContext context) {
    final question = library.dailyQuestion(DateTime.now());

    if (question == null) {
      return PaperSheet(
        child: Column(
          children: [
            const WaxSeal(size: 48, child: Icon(Icons.auto_awesome, color: BookColors.paperLight)),
            const SizedBox(height: 12),
            Text('Ton livre est complet', style: BookText.heading()),
            const SizedBox(height: 6),
            Text(
              'Tu as répondu à toutes les questions. Il ne reste qu\'à relire les pages de ta famille.',
              textAlign: TextAlign.center,
              style: BookText.caption(size: 15),
            ),
          ],
        ),
      );
    }

    final chapter = library.chapterNumber(question.categoryId);
    final category = library.categoryOf(question);
    final familyAnswers = library.answersFor(question.id).length;

    return Transform.rotate(
      angle: -0.012,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          PaperSheet(
            color: const Color(0xFFFBF3DF),
            padding: const EdgeInsets.fromLTRB(22, 28, 22, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Souvenir du jour  ·  ${formatFrenchDate(DateTime.now())}', style: BookText.caption(size: 13)),
                const SizedBox(height: 10),
                Text(question.fullTitle, style: BookText.question(size: 25)),
                const SizedBox(height: 6),
                Text(
                  'Chapitre ${toRoman(chapter)}${category == null ? '' : ' — ${category.title}'}',
                  style: BookText.caption(size: 13.5, color: BookColors.inkFaint),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => context.openWriter(question.id),
                    icon: const Icon(Icons.edit_outlined, size: 19),
                    label: const Text('Écrire ce souvenir'),
                  ),
                ),
                if (familyAnswers > 0)
                  Center(
                    child: TextButton(
                      onPressed: () => context.openQuestion(question.id),
                      child: Text('Lire ce que raconte la famille ($familyAnswers)'),
                    ),
                  ),
              ],
            ),
          ),
          const Positioned(top: -11, left: 0, right: 0, child: Center(child: TapeStrip())),
        ],
      ),
    );
  }
}

class _TableOfContentsEntry extends StatelessWidget {
  const _TableOfContentsEntry({required this.category, required this.number, required this.library});

  final Category category;
  final int number;
  final Library library;

  @override
  Widget build(BuildContext context) {
    final color = category.color ?? BookColors.chapter(number - 1);
    final total = library.questionsOf(category.id).length;
    final done = library.myPagesIn(category.id);
    final progress = library.myProgressIn(category.id);

    return InkWell(
      onTap: () => context.openChapter(category.id),
      borderRadius: BorderRadius.circular(4),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (category.icon != null) ...[
                  Image.memory(
                    category.icon!,
                    width: 18,
                    height: 18,
                    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(child: ChapterLabel(number, color: color)),
                Text('${(progress * 100).round()} %', style: BookText.number(size: 21, color: color)),
              ],
            ),
            const SizedBox(height: 4),
            LeaderLine(
              title: category.title,
              titleStyle: BookText.heading(size: 24),
              trailing: '$done/$total',
              trailingStyle: BookText.caption(size: 15),
            ),
            const SizedBox(height: 10),
            ProgressThread(value: progress, color: color, height: 2.5),
          ],
        ),
      ),
    );
  }
}
