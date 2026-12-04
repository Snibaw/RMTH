import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/router/navigation.dart';
import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/library.dart';
import '../../data/models/models.dart';
import '../../state/providers.dart';
import '../widgets/avatars.dart';
import '../widgets/book_dialogs.dart';
import '../widgets/book_page.dart';
import '../widgets/ornaments.dart';
import '../widgets/paper.dart';

class QuestionScreen extends ConsumerWidget {
  const QuestionScreen({super.key, required this.questionId});

  final int questionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncBook<Library>(
      value: ref.watch(libraryProvider),
      backLabel: 'Retour',
      builder: (library) {
        final question = library.question(questionId);
        if (question == null) {
          return const BookPage(backLabel: 'Retour', children: [EmptyNote('Cette page est introuvable.')]);
        }
        return _QuestionContent(question: question, library: library);
      },
    );
  }
}

class _QuestionContent extends ConsumerWidget {
  const _QuestionContent({required this.question, required this.library});

  final Question question;
  final Library library;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final category = library.categoryOf(question);
    final chapter = library.chapterNumber(question.categoryId);
    final page = library.pageNumber(question.id);
    final color = category?.color ?? BookColors.chapter(chapter - 1);
    final mine = library.myAnswerFor(question.id);
    final others = library.othersAnswersFor(question.id);
    final authors = library.authorsOf(question.id);

    return BookPage(
      backLabel: category?.title ?? 'Retour',
      tint: category?.pageColor,
      onRefresh: () => refreshBook(ref),
      children: [
        ChapterLabel(chapter, suffix: 'PAGE $page', color: color),
        const SizedBox(height: 10),
        Text(question.fullTitle, style: BookText.display(size: 30)),
        if (authors.isNotEmpty) ...[
          const SizedBox(height: 16),
          Row(
            children: [
              AvatarStack(people: authors, size: 30),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  authors.length == 1 ? '1 plume a écrit cette page' : '${authors.length} plumes ont écrit cette page',
                  style: BookText.caption(),
                ),
              ),
            ],
          ),
        ],
        const OrnamentDivider(padding: EdgeInsets.symmetric(vertical: 22)),
        if (mine != null)
          _MyPage(answer: mine, library: library, color: color)
        else
          _BlankPage(questionId: question.id, color: color),
        if (others.isNotEmpty) ...[
          const OrnamentDivider(label: 'La famille raconte', padding: EdgeInsets.only(top: 34, bottom: 22)),
          for (final answer in others) _FamilyAnswer(answer: answer, library: library, color: color),
        ] else
          const Padding(
            padding: EdgeInsets.only(top: 18),
            child: EmptyNote('Personne d\'autre n\'a encore écrit cette page.'),
          ),
        PageFooter(page),
      ],
    );
  }
}

class _MyPage extends ConsumerWidget {
  const _MyPage({required this.answer, required this.library, required this.color});

  final Answer answer;
  final Library library;
  final Color color;

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showBookConfirm(
      context,
      title: 'Arracher cette page ?',
      message: 'Ton souvenir sera définitivement effacé du livre.',
      confirmLabel: 'Effacer',
      destructive: true,
    );
    if (!confirmed) return;
    await runBookAction(() => ref.read(bookActionsProvider).deleteAnswer(answer.id), successFallback: 'Page effacée.');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel('Ta page', color: color),
        const SizedBox(height: 12),
        DropCapText(answer.text, style: BookText.prose(size: 17.5), capColor: color),
        const SizedBox(height: 12),
        Text(
          '— ${library.me.displayName}, ${formatFrenchDate(answer.lastUpdated)}',
          textAlign: TextAlign.right,
          style: BookText.caption(size: 14.5),
        ),
        const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          children: [
            TextButton.icon(
              onPressed: () => _delete(context, ref),
              icon: const Icon(Icons.delete_outline_rounded, size: 19),
              label: const Text('Effacer'),
            ),
            OutlinedButton.icon(
              onPressed: () => context.openWriter(answer.questionId),
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('Réécrire'),
            ),
          ],
        ),
      ],
    );
  }
}

/// Page vierge réglée qui invite à écrire.
class _BlankPage extends StatelessWidget {
  const _BlankPage({required this.questionId, required this.color});

  final int questionId;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return PaperSheet(
      padding: EdgeInsets.zero,
      onTap: () => context.openWriter(questionId),
      child: CustomPaint(
        painter: RuledLinesPainter(lineHeight: 30, topOffset: 8, marginColor: color, marginX: 22),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(36, 22, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Cette page t\'attend…', style: BookText.prose(size: 19, color: BookColors.inkSoft)),
              const SizedBox(height: 40),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  onPressed: () => context.openWriter(questionId),
                  icon: const Icon(Icons.edit_outlined, size: 19),
                  label: const Text('Écrire ma page'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FamilyAnswer extends StatelessWidget {
  const _FamilyAnswer({required this.answer, required this.library, required this.color});

  final Answer answer;
  final Library library;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final author = library.person(answer.userId);
    return Padding(
      padding: const EdgeInsets.only(bottom: 30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(30),
            onTap: () => context.openReader(author.id),
            child: Row(
              children: [
                PersonAvatar(person: author, size: 38),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(author.displayName, style: BookText.body(size: 16).copyWith(fontWeight: FontWeight.w600)),
                      Text(formatFrenchDate(answer.lastUpdated), style: BookText.caption(size: 13)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          DropCapText(answer.text, style: BookText.prose(size: 16.5), capColor: color),
        ],
      ),
    );
  }
}
