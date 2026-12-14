import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/router/navigation.dart';
import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/library.dart';
import '../widgets/gamification.dart';
import '../../data/models/models.dart';
import '../../state/daily.dart';
import '../../state/local_store.dart';
import '../../state/providers.dart';
import '../widgets/chapter_icon.dart';
import '../widgets/ambiance.dart';
import '../widgets/avatars.dart';
import '../widgets/book_page.dart';
import '../widgets/family_features.dart';
import '../widgets/memory_card.dart';
import '../widgets/ornaments.dart';
import '../widgets/paper.dart';
import '../../core/i18n/i18n.dart';

part 'home_screen/contents.dart';
part 'home_screen/daily_note.dart';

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

class _HomeContent extends ConsumerStatefulWidget {
  const _HomeContent({required this.library});

  final Library library;

  @override
  ConsumerState<_HomeContent> createState() => _HomeContentState();
}

class _HomeContentState extends ConsumerState<_HomeContent> {
  bool _showDone = false;

  @override
  Widget build(BuildContext context) {
    final library = widget.library;
    final store = ref.watch(localStoreProvider);
    final now = DateTime.now();
    final me = library.me;
    final firstName = me.firstname.isNotEmpty ? me.firstname : me.displayName;
    final familyPages = library.answers.length;
    final percent = (library.myProgress * 100).round();
    final quote = library.quoteOfTheDay(now);
    final news = library.answers.where((a) => a.userId != me.id && isNewAnswer(a, store)).toList()
      ..sort((a, b) => (b.lastUpdated ?? now).compareTo(a.lastUpdated ?? now));
    final writtenToday = library.answersBy(me.id).any((a) {
      final d = a.lastUpdated?.toLocal();
      return d != null && d.year == now.year && d.month == now.month && d.day == now.day;
    });
    final yearAgo = library.onThisDay(now).where((a) => a.userId != me.id).toList();
    final started = <Category>[];
    final done = <Category>[];
    for (final c in library.categories) {
      (library.isChapterComplete(c.id) ? done : started).add(c);
    }

    final page = BookPage(
      onRefresh: () => refreshBook(ref),
      children: [
        const ConfigBanner(),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionLabel(tr('Bienvenue, {0}', [firstName])),
                  const SizedBox(height: 6),
                  Text(tr('Le livre de ton héritage'), style: BookText.display(size: 34)),
                ],
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6, left: 2),
          child: Transform.rotate(
            angle: -0.02,
            alignment: Alignment.centerLeft,
            child: Text(
              marginWordFor(now, returning: news.isNotEmpty, writtenToday: writtenToday),
              style: BookText.hand(size: 21, color: BookColors.terracotta),
            ),
          ),
        ),
        if (quote != null) ...[
          const SizedBox(height: 24),
          _QuoteOfTheDay(text: quote.$1, author: library.person(quote.$2.userId), onTap: () => context.openQuestion(quote.$2.questionId)),
        ],
        const SizedBox(height: 34),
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
                    familyPages <= 1 ? tr('page écrite ensemble') : tr('pages écrites ensemble'),
                    style: BookText.caption(),
                  ),
                ],
              ),
            ),
            AvatarStack(people: library.knownPeople, size: 32),
          ],
        ),
        const SizedBox(height: 26),
        Row(
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  style: BookText.body(size: 15, color: BookColors.inkSoft),
                  children: [
                    TextSpan(text: tr('Tu as écrit ')),
                    TextSpan(
                      text: '${library.myPagesCount}',
                      style: const TextStyle(fontWeight: FontWeight.w700, color: BookColors.ink),
                    ),
                    TextSpan(text: tr(' des {0} pages de ton livre.', [library.totalPages])),
                  ],
                ),
              ),
            ),
            Text('$percent %', style: BookText.label(size: 12, color: BookColors.terracotta)),
          ],
        ),
        const SizedBox(height: 8),
        RibbonProgress(value: library.myProgress, color: BookColors.terracotta),
        const SizedBox(height: 18),
        // La bougie de la série : sa flamme grandit chaque jour d'écriture.
        StreakCandleCard(library: library),
        if (news.isNotEmpty) ...[
          const SizedBox(height: 40),
          _NewsSinceLastVisit(news: news, library: library),
        ],
        PendingQuestionsCard(library: library),
        const SizedBox(height: 44),
        const _DailyNote(),
        _ContinueShortcut(library: library, store: store),
        if (yearAgo.isNotEmpty) ...[
          OrnamentDivider(label: tr('Il y a un an'), padding: EdgeInsets.only(top: 44, bottom: 16)),
          _YearAgo(answer: yearAgo.first, library: library),
        ],
        OrnamentDivider(label: tr('Sommaire'), padding: EdgeInsets.only(top: 44, bottom: 14)),
        if (library.categories.isEmpty) EmptyNote(tr('Le sommaire est encore vide.')),
        for (final c in started)
          TableOfContentsEntry(category: c, number: library.chapterNumber(c.id), library: library),
        if (done.isNotEmpty) ...[
          TextButton.icon(
            onPressed: () => setState(() => _showDone = !_showDone),
            icon: Icon(_showDone ? Icons.expand_less_rounded : Icons.expand_more_rounded),
            label: Text(_showDone
                ? tr('Replier les chapitres terminés')
                : pluralize(done.length, tr('chapitre terminé'), tr('chapitres terminés'))),
          ),
          if (_showDone)
            for (final c in done)
              TableOfContentsEntry(category: c, number: library.chapterNumber(c.id), library: library),
        ],
      ],
    );

    return Stack(children: [page, const Positioned.fill(child: DustLayer())]);
  }
}

class _QuoteOfTheDay extends StatelessWidget {
  const _QuoteOfTheDay({required this.text, required this.author, required this.onTap});

  final String text;
  final Person author;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('“', style: BookText.display(size: 40, color: BookColors.goldLight)),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(text, style: BookText.prose(size: 16, color: BookColors.inkSoft)),
                  const SizedBox(height: 4),
                  Text('— ${author.displayName}', style: BookText.caption(size: 13, color: BookColors.inkFaint)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// « Depuis ta dernière visite : 3 pages » avec les auteurs, et la liste repliable.
class _NewsSinceLastVisit extends StatefulWidget {
  const _NewsSinceLastVisit({required this.news, required this.library});

  final List<Answer> news;
  final Library library;

  @override
  State<_NewsSinceLastVisit> createState() => _NewsSinceLastVisitState();
}

class _NewsSinceLastVisitState extends State<_NewsSinceLastVisit> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final authors = <UserId, Person>{for (final a in widget.news) a.userId: widget.library.person(a.userId)}.values.toList();
    return Column(
      children: [
        PaperSheet(
          accent: BookColors.rose,
          padding: const EdgeInsets.fromLTRB(26, 14, 14, 14),
          onTap: () => setState(() => _open = !_open),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr('DEPUIS TA DERNIÈRE VISITE'), style: BookText.label(size: 10.5, color: BookColors.deepen(BookColors.rose, 0.3))),
                    const SizedBox(height: 4),
                    Text(
                      tr('{0} dans la famille', [pluralize(widget.news.length, tr('nouvelle page'), tr('nouvelles pages'))]),
                      style: BookText.heading(size: 20),
                    ),
                  ],
                ),
              ),
              AvatarStack(people: authors, size: 28, max: 3),
              Icon(_open ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: BookColors.inkFaint),
            ],
          ),
        ),
        if (_open) ...[
          const SizedBox(height: 12),
          for (final a in widget.news.take(6)) MemoryCard(answer: a, library: widget.library),
        ],
      ],
    );
  }
}

/// Raccourci « Continuer » : le dernier brouillon, sinon le dernier chapitre ouvert.
class _ContinueShortcut extends StatelessWidget {
  const _ContinueShortcut({required this.library, required this.store});

  final Library library;
  final LocalStore store;

  @override
  Widget build(BuildContext context) {
    var draft = store.latestDraft;
    // Un brouillon identique à la page déjà enregistrée n'est plus un brouillon.
    final saved = draft == null ? null : library.myAnswerFor(draft.$1);
    if (draft != null && saved != null && saved.text.trim() == draft.$2.text.trim()) {
      draft = null;
    }
    final draftQuestion = draft == null ? null : library.question(draft.$1);
    final chapter = store.lastChapter == null ? null : library.category(store.lastChapter!);
    if (draftQuestion == null && chapter == null) return const SizedBox.shrink();

    final (icon, title, subtitle, onTap) = draftQuestion != null
        ? (
            Icons.edit_note_rounded,
            tr('Reprendre ton brouillon'),
            draftQuestion.fullTitle,
            () => context.openWriter(draftQuestion.id),
          )
        : (
            Icons.bookmark_outline_rounded,
            tr('Continuer la lecture'),
            tr('Chapitre {0} · {1}', [toRoman(library.chapterNumber(chapter!.id)), chapter.title]),
            () => context.openChapter(chapter.id),
          );

    return Padding(
      padding: const EdgeInsets.only(top: 40),
      child: PaperSheet(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        onTap: onTap,
        child: Row(
          children: [
            Icon(icon, color: BookColors.leather),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: BookText.body(size: 15.5).copyWith(fontWeight: FontWeight.w600)),
                  Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: BookText.caption(size: 14)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: BookColors.inkFaint),
          ],
        ),
      ),
    );
  }
}

class _YearAgo extends StatelessWidget {
  const _YearAgo({required this.answer, required this.library});

  final Answer answer;
  final Library library;

  @override
  Widget build(BuildContext context) {
    final author = library.person(answer.userId);
    final years = DateTime.now().year - (answer.lastUpdated?.toLocal().year ?? DateTime.now().year);
    return PaperSheet(
      onTap: () => context.openQuestion(answer.questionId),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Il y a {0}, {1} écrivait…', [years <= 1 ? tr('un an') : tr('{0} ans', [years]), author.displayName]),
            style: BookText.hand(size: 22, color: BookColors.terracotta),
          ),
          const SizedBox(height: 6),
          Text(answer.text, maxLines: 3, overflow: TextOverflow.ellipsis, style: BookText.prose(size: 15.5, color: BookColors.inkSoft)),
        ],
      ),
    );
  }
}
