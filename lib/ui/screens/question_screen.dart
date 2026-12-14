
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/navigation.dart';
import '../../core/services/book_feedback.dart';
import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/library.dart';
import '../../data/models/models.dart';
import '../../state/local_store.dart';
import '../../state/outbox.dart';
import '../../state/providers.dart';
import '../widgets/avatars.dart';
import '../widgets/book_dialogs.dart';
import '../widgets/book_page.dart';
import '../widgets/memory_card.dart';
import '../widgets/page_social.dart';
import '../widgets/page_swipe.dart';
import '../widgets/ornaments.dart';
import '../widgets/paper.dart';
import '../../core/i18n/i18n.dart';

part 'question_screen/answer_block.dart';

class QuestionScreen extends ConsumerWidget {
  const QuestionScreen({super.key, required this.questionId});

  final int questionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncBook<Library>(
      value: ref.watch(libraryProvider),
      backLabel: tr('Retour'),
      builder: (library) {
        final question = library.question(questionId);
        if (question == null) {
          return BookPage(backLabel: tr('Retour'), children: [EmptyNote(tr('Cette page est introuvable.'))]);
        }
        return _QuestionContent(question: question, library: library);
      },
    );
  }
}

/// Une page du livre : sa réponse, celles de la famille, et de quoi passer à la page voisine.
class _QuestionContent extends ConsumerStatefulWidget {
  const _QuestionContent({required this.question, required this.library});

  final Question question;
  final Library library;

  @override
  ConsumerState<_QuestionContent> createState() => _QuestionContentState();
}

class _QuestionContentState extends ConsumerState<_QuestionContent> {
  int? _familyFilter;

  @override
  void initState() {
    super.initState();
    // Les pages de la famille ouvertes ici ne sont plus « nouvelles ».
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Une capsule qui s'ouvre sous nos yeux : le sceau de cire craque.
      final store = ref.read(localStoreProvider);
      final opened = widget.library
          .othersAnswersFor(widget.question.id)
          .any((a) => a.sealedUntil != null && !a.isSealed && isNewAnswer(a, store));
      if (opened) BookFeedback.play(BookSound.wax);
      ref.read(localStoreProvider).markSeen([
        for (final a in widget.library.othersAnswersFor(widget.question.id)) (a.id, a.lastUpdated),
      ]);
    });
  }

  void _goTo(Question? target, {required bool back}) {
    if (target == null) return;
    final segments = GoRouterState.of(context).uri.pathSegments;
    final root = segments.isEmpty ? '/accueil' : '/${segments.first}';
    context.pushReplacement('$root/question/${target.id}', extra: {'back': back});
  }

  @override
  Widget build(BuildContext context) {
    final library = widget.library;
    final question = widget.question;
    final category = library.categoryOf(question);
    final chapter = library.chapterNumber(question.categoryId);
    final page = library.pageNumber(question.id);
    final color = category?.color ?? BookColors.chapter(chapter - 1);
    final mine = library.myAnswerFor(question.id);
    final filterIds = _familyFilter == null ? null : library.memberIdsOf(_familyFilter!);
    final others = library.othersAnswersFor(question.id).where((a) => filterIds == null || filterIds.contains(a.userId)).toList();
    final authors = library.authorsOf(question.id);
    final index = library.questions.indexWhere((q) => q.id == question.id);
    final previous = index > 0 ? library.questions[index - 1] : null;
    final next = index >= 0 && index < library.questions.length - 1 ? library.questions[index + 1] : null;

    final waiting = ref.watch(outboxProvider).pendingFor(question.id);
    final turner = PageTurnerBar(
      color: color,
      onPrevious: previous == null ? null : () => _goTo(previous, back: true),
      onNext: next == null ? null : () => _goTo(next, back: false),
    );
    final children = <Widget>[
        Row(
          children: [
            Expanded(child: ChapterLabel(chapter, suffix: tr('PAGE {0}', [page]), color: color)),
            // « Pas concerné » : questions du catalogue, dans son propre livre, page pas encore écrite.
            if (question.id > 0 &&
                !library.me.isManaged &&
                mine == null &&
                waiting == null &&
                !library.isSkippedByMe(question.id))
              _SkipMenu(questionId: question.id),
          ],
        ),
        const SizedBox(height: 10),
        Text(question.fullTitle, style: BookText.display(size: 30)),
        if (question.isCustom)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                const Icon(Icons.forum_outlined, size: 18, color: BookColors.leather),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    question.isFamilyQuestion
                        ? tr('Question de {0} à {1}', [library.person(question.askerId!).displayName, library.familiesLabel(question)])
                        : tr('Une question que {0} s\'est posée', [library.person(question.targetId ?? question.askerId!).displayName]),
                    style: BookText.caption(size: 14),
                  ),
                ),
                if (question.askerId == library.me.id || (!question.isFamilyQuestion && question.targetId == library.me.id))
                  IconButton(
                    tooltip: tr('Retirer cette question'),
                    icon: const Icon(Icons.delete_outline_rounded, size: 20, color: BookColors.inkFaint),
                    onPressed: () async {
                      final ok = await showBookConfirm(
                        context,
                        title: tr('Retirer cette question ?'),
                        message: tr('La question et ses réponses disparaîtront du livre.'),
                        confirmLabel: tr('Retirer'),
                        destructive: true,
                      );
                      if (!ok) return;
                      final done = await runBookAction(() async {
                        await ref.read(bookActionsProvider).deleteCustomQuestion(question.customId);
                        return tr('Question retirée.');
                      });
                      if (done && context.mounted) context.pop();
                    },
                  ),
              ],
            ),
          ),
        if (authors.isNotEmpty) ...[
          const SizedBox(height: 16),
          Row(
            children: [
              AvatarStack(people: authors, size: 30),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  authors.length == 1 ? tr('1 plume a écrit cette page') : tr('{0} plumes ont écrit cette page', [authors.length]),
                  style: BookText.caption(),
                ),
              ),
            ],
          ),
        ],
        const OrnamentDivider(padding: EdgeInsets.symmetric(vertical: 22)),
        if (waiting != null) _WaitingPage(page: waiting, color: color),
        if (mine != null)
          _AnswerBlock(answer: mine, library: library, color: color, mine: true)
        else if (waiting == null)
          _BlankPage(questionId: question.id, color: color, library: library),
    ];
    // Sur une tablette en paysage : double page, la question et ma page à gauche, la famille à droite.
    final family = <Widget>[
        if (library.othersAnswersFor(question.id).isNotEmpty) ...[
          OrnamentDivider(label: tr('La famille raconte'), padding: EdgeInsets.only(top: 34, bottom: 14)),
          if (library.families.length > 1)
            Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _FilterChip(label: tr('Toutes les familles'), selected: _familyFilter == null, onTap: () => setState(() => _familyFilter = null)),
                  for (final f in library.families)
                    _FilterChip(label: f.name, selected: _familyFilter == f.id, onTap: () => setState(() => _familyFilter = f.id)),
                ],
              ),
            ),
          if (others.isEmpty) EmptyNote(tr('Personne de cette famille n\'a encore écrit cette page.')),
          for (final answer in others)
            _AnswerBlock(answer: answer, library: library, color: color, mine: false),
        ] else
          Padding(
            padding: EdgeInsets.only(top: 18),
            child: EmptyNote(tr('Personne d\'autre n\'a encore écrit cette page.')),
          ),
        PageFooter(page),
    ];

    final spread = MediaQuery.sizeOf(context).width >= 900;
    final Widget content;
    if (spread) {
      content = Column(
        children: [
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: BookPage(
                    backLabel: category?.title ?? tr('Retour'),
                    tint: category?.pageColor,
                    onRefresh: () => refreshBook(ref),
                    children: children,
                  ),
                ),
                // La reliure entre les deux pages.
                Container(
                  width: 18,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [
                      Colors.transparent,
                      BookColors.leatherDark.withValues(alpha: 0.16),
                      Colors.transparent,
                    ]),
                  ),
                ),
                Expanded(
                  child: BookPage(
                    tint: category?.pageColor,
                    onRefresh: () => refreshBook(ref),
                    padding: const EdgeInsets.fromLTRB(22, 70, 26, 28),
                    children: family.isEmpty ? const [SizedBox.shrink()] : family,
                  ),
                ),
              ],
            ),
          ),
          ColoredBox(color: category?.pageColor ?? BookColors.paper, child: turner),
        ],
      );
    } else {
      content = BookPage(
        backLabel: category?.title ?? tr('Retour'),
        tint: category?.pageColor,
        onRefresh: () => refreshBook(ref),
        bottom: turner,
        children: [...children, ...family],
      );
    }

    // Glisser vers la gauche : page suivante ; vers la droite : page précédente.
    return HorizontalPageSwipe(
      onNext: next == null ? null : () => _goTo(next, back: false),
      onPrevious: previous == null ? null : () => _goTo(previous, back: true),
      child: content,
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      showCheckmark: false,
      labelStyle: BookText.label(size: 12, color: selected ? Colors.white : BookColors.inkSoft).copyWith(letterSpacing: 0.3),
      selectedColor: BookColors.rose,
      backgroundColor: BookColors.paperLight,
      side: BorderSide(color: selected ? BookColors.rose : BookColors.line),
      shape: const StadiumBorder(),
    );
  }
}
