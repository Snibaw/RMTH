import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' hide Family;
import 'package:go_router/go_router.dart';

import '../../core/router/navigation.dart';
import '../../core/theme/book_theme.dart';
import '../../data/library.dart';
import '../../data/models/models.dart';
import '../../core/services/book_feedback.dart';
import '../../state/local_store.dart';
import '../../state/providers.dart';
import '../widgets/celebration.dart';
import 'home_screen.dart' show RibbonProgress;
import '../widgets/book_page.dart';
import '../widgets/ornaments.dart';
import '../widgets/page_swipe.dart';
import '../widgets/media.dart' show MediaAvatarStack;
import '../widgets/paper.dart';
import '../widgets/chapter_icon.dart';
import '../widgets/gamification.dart';
import '../../core/i18n/i18n.dart';

class ChapterScreen extends ConsumerWidget {
  const ChapterScreen({super.key, required this.categoryId});

  final int categoryId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncBook<Library>(
      value: ref.watch(libraryProvider),
      backLabel: tr('Sommaire'),
      builder: (library) {
        final category = library.category(categoryId);
        if (category == null) {
          return BookPage(backLabel: tr('Sommaire'), children: [EmptyNote(tr('Ce chapitre est introuvable.'))]);
        }
        return _ChapterContent(category: category, library: library);
      },
    );
  }
}

enum _Filter { all, blank, written }

class _ChapterContent extends ConsumerStatefulWidget {
  const _ChapterContent({required this.category, required this.library});

  final Category category;
  final Library library;

  @override
  ConsumerState<_ChapterContent> createState() => _ChapterContentState();
}

class _ChapterContentState extends ConsumerState<_ChapterContent> {
  _Filter _filter = _Filter.all;
  bool _confetti = false;

  @override
  void initState() {
    super.initState();
    final store = ref.read(localStoreProvider);
    store.setLastChapter(widget.category.id);
    _checkCelebration(store);
  }

  @override
  void didUpdateWidget(_ChapterContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    _checkCelebration(ref.read(localStoreProvider));
  }

  /// Chapitre terminé pour la première fois : confettis et petite clochette.
  void _checkCelebration(LocalStore store) {
    final id = 'chapter_${widget.category.id}';
    if (!widget.library.isChapterComplete(widget.category.id) || store.stampsSeen.contains(id)) return;
    store.markStampsSeen([id]);
    _confetti = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      BookFeedback.play(BookSound.chime);
      BookFeedback.thump();
    });
  }

  @override
  Widget build(BuildContext context) {
    final category = widget.category;
    final library = widget.library;
    final number = library.chapterNumber(category.id);
    final color = category.color ?? BookColors.chapter(number - 1);
    final all = library.questionsOf(category.id);
    final questions = switch (_filter) {
      _Filter.all => all,
      _Filter.blank => all.where((q) => !library.isDoneByMe(q.id)).toList(),
      _Filter.written => all.where((q) => library.isWrittenByMe(q.id)).toList(),
    };
    final done = library.myPagesIn(category.id);
    final complete = library.isChapterComplete(category.id);

    final index = library.categories.indexWhere((c) => c.id == category.id);
    final previous = index > 0 ? library.categories[index - 1] : null;
    final next = index >= 0 && index < library.categories.length - 1 ? library.categories[index + 1] : null;

    final page = BookPage(
      backLabel: tr('Sommaire'),
      tint: category.pageColor,
      onRefresh: () => refreshBook(ref),
      bottom: PageTurnerBar(
        color: color,
        previousLabel: tr('Chapitre précédent'),
        nextLabel: tr('Chapitre suivant'),
        onPrevious: previous == null ? null : () => _goTo(previous, back: true),
        onNext: next == null ? null : () => _goTo(next, back: false),
      ),
      children: [
        const SizedBox(height: 12),
        Center(child: ChapterLabel(number, color: color)),
        const SizedBox(height: 10),
        Center(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: ChapterIcon(category: category, size: 52, color: BookColors.deepen(color, 0.25)),
          ),
        ),
        Text(category.title, textAlign: TextAlign.center, style: BookText.display(size: 40)),
        const OrnamentDivider(padding: EdgeInsets.symmetric(vertical: 16, horizontal: 40)),
        Text(
          done == 0
              ? tr('Aucune page écrite sur {0} pour l\'instant.', [all.length])
              : (done == 1 ? tr('{0} page faite sur {1}', [done, all.length]) : tr('{0} pages faites sur {1}', [done, all.length])),
          textAlign: TextAlign.center,
          style: BookText.caption(size: 15.5),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: RibbonProgress(value: library.myProgressIn(category.id), color: color),
        ),
        if (complete) ...[
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              GoldChapterSeal(size: 40, stamp: _confetti),
              const SizedBox(width: 10),
              GoldenBanner(text: tr('CHAPITRE TERMINÉ')),
            ],
          ),
        ],
        const SizedBox(height: 22),
        if (all.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Wrap(
              spacing: 6,
              children: [
                for (final (f, label) in [(_Filter.all, tr('Toutes')), (_Filter.blank, tr('Non répondues')), (_Filter.written, tr('Déjà répondues'))])
                  ChoiceChip(
                    label: Text(label),
                    selected: _filter == f,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _filter = f),
                    labelStyle: BookText.label(size: 12, color: _filter == f ? Colors.white : BookColors.inkSoft).copyWith(letterSpacing: 0.3),
                    selectedColor: color,
                    backgroundColor: BookColors.paperLight,
                    side: BorderSide(color: _filter == f ? color : BookColors.line),
                    shape: const StadiumBorder(),
                  ),
              ],
            ),
          ),
        if (all.isEmpty) EmptyNote(tr('Ce chapitre n\'a pas encore de questions.')),
        if (all.isNotEmpty && questions.isEmpty)
          EmptyNote(_filter == _Filter.blank ? tr('Toutes les pages de ce chapitre sont écrites !') : tr('Aucune page écrite ici pour l\'instant.')),
        for (final question in questions) _QuestionEntry(question: question, library: library, color: color),
      ],
    );

    // Glisser vers la gauche : chapitre suivant ; vers la droite : chapitre précédent.
    final body = HorizontalPageSwipe(
      onNext: next == null ? null : () => _goTo(next, back: false),
      onPrevious: previous == null ? null : () => _goTo(previous, back: true),
      child: page,
    );
    if (!_confetti) return body;
    return Stack(
      children: [
        body,
        Positioned.fill(child: PaperConfetti(onDone: () => setState(() => _confetti = false))),
      ],
    );
  }

  void _goTo(Category target, {required bool back}) {
    final segments = GoRouterState.of(context).uri.pathSegments;
    final root = segments.isEmpty ? '/accueil' : '/${segments.first}';
    context.pushReplacement('$root/chapitre/${target.id}', extra: {'back': back});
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
                if (mine == null && library.isSkippedByMe(question.id)) ...[
                  const SizedBox(width: 10),
                  const Icon(Icons.do_not_disturb_on_outlined, size: 22, color: BookColors.inkFaint),
                ],
              ],
            ),
            const SizedBox(height: 8),
            if (preview != null)
              Text(
                preview.preview,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: BookText.prose(size: 15.5, color: BookColors.inkSoft),
              )
            else if (library.isSkippedByMe(question.id))
              Text(tr('Pas concerné'), style: BookText.caption(size: 15, color: BookColors.inkFaint))
            else
              Text(tr('Page encore blanche…'), style: BookText.caption(size: 15, color: BookColors.inkFaint)),
            const SizedBox(height: 12),
            Row(
              children: [
                MediaAvatarStack(people: library.authorsOf(question.id), answers: answers, size: 26),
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
