import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/navigation.dart';
import '../../core/services/book_feedback.dart';
import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/library.dart';
import '../../data/models/models.dart';
import '../../state/daily.dart';
import '../../state/local_store.dart';
import '../../state/providers.dart';
import '../../state/settings.dart';
import '../widgets/ambiance.dart';
import '../widgets/avatars.dart';
import '../widgets/book_dialogs.dart';
import '../widgets/book_page.dart';
import '../widgets/memory_card.dart';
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
    final settings = ref.watch(settingsProvider);
    final now = DateTime.now();
    final me = library.me;
    final firstName = me.firstname.isNotEmpty ? me.firstname : me.displayName;
    final familyPages = library.answers.length;
    final percent = (library.myProgress * 100).round();
    final streak = library.streakOf(me.id, now);
    final quote = library.quoteOfTheDay(now);
    final news = library.answers.where((a) => isNewAnswer(a, store)).toList()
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
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionLabel('Bienvenue, $firstName'),
                  const SizedBox(height: 6),
                  Text('Le livre de ton héritage', style: BookText.display(size: 34)),
                ],
              ),
            ),
            Column(
              children: [
                IconButton(
                  tooltip: 'Réglages',
                  onPressed: () => context.push('/reglages'),
                  icon: const Icon(Icons.settings_outlined, color: BookColors.inkSoft),
                ),
                if (settings.seasonal) SeasonalSprig(now: now),
              ],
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
          const SizedBox(height: 14),
          _QuoteOfTheDay(text: quote.$1, author: library.person(quote.$2.userId), onTap: () => context.openQuestion(quote.$2.questionId)),
        ],
        const SizedBox(height: 22),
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
        RibbonProgress(value: library.myProgress, color: BookColors.terracotta),
        if (streak >= 2) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(Icons.local_fire_department_outlined, size: 18, color: BookColors.ochre),
              const SizedBox(width: 6),
              Text('$streak jours d\'affilée, continue comme ça', style: BookText.caption(size: 15)),
            ],
          ),
        ],
        if (news.isNotEmpty) ...[
          const SizedBox(height: 22),
          _NewsSinceLastVisit(news: news, library: library),
        ],
        if (library.myPagesCount >= 3 && !store.backupNoteDismissed) ...[
          const SizedBox(height: 22),
          _BackupNote(onDismiss: store.dismissBackupNote),
        ],
        const SizedBox(height: 28),
        const _DailyNote(),
        _ContinueShortcut(library: library, store: store),
        if (yearAgo.isNotEmpty) ...[
          const OrnamentDivider(label: 'Il y a un an', padding: EdgeInsets.only(top: 26, bottom: 12)),
          _YearAgo(answer: yearAgo.first, library: library),
        ],
        const OrnamentDivider(label: 'Sommaire', padding: EdgeInsets.only(top: 26, bottom: 14)),
        if (library.categories.isEmpty) const EmptyNote('Le sommaire est encore vide.'),
        for (final c in started)
          TableOfContentsEntry(category: c, number: library.chapterNumber(c.id), library: library),
        if (done.isNotEmpty) ...[
          TextButton.icon(
            onPressed: () => setState(() => _showDone = !_showDone),
            icon: Icon(_showDone ? Icons.expand_less_rounded : Icons.expand_more_rounded),
            label: Text(_showDone
                ? 'Replier les chapitres terminés'
                : pluralize(done.length, 'chapitre terminé', 'chapitres terminés')),
          ),
          if (_showDone)
            for (final c in done)
              TableOfContentsEntry(category: c, number: library.chapterNumber(c.id), library: library),
        ],
      ],
    );

    if (!settings.ambientDust) return page;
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
    final authors = <int, Person>{for (final a in widget.news) a.userId: widget.library.person(a.userId)}.values.toList();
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
                    Text('DEPUIS TA DERNIÈRE VISITE', style: BookText.label(size: 10.5, color: BookColors.deepen(BookColors.rose, 0.3))),
                    const SizedBox(height: 4),
                    Text(
                      '${pluralize(widget.news.length, 'nouvelle page', 'nouvelles pages')} dans la famille',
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

class _BackupNote extends StatelessWidget {
  const _BackupNote({required this.onDismiss});

  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return PaperSheet(
      accent: BookColors.slate,
      padding: const EdgeInsets.fromLTRB(26, 14, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Ton livre prend de l\'épaisseur !', style: BookText.heading(size: 19)),
          const SizedBox(height: 4),
          Text(
            'Enregistre ta carte de lecteur : avec elle, tu retrouveras tes pages même sur un nouveau téléphone.',
            style: BookText.caption(size: 14.5),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(onPressed: onDismiss, child: const Text('Plus tard')),
              TextButton.icon(
                onPressed: () {
                  onDismiss();
                  context.push('/carte');
                },
                icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                label: const Text('Ma carte'),
              ),
            ],
          ),
        ],
      ),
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
    final draft = store.latestDraft;
    final draftQuestion = draft == null ? null : library.question(draft.$1);
    final chapter = store.lastChapter == null ? null : library.category(store.lastChapter!);
    if (draftQuestion == null && chapter == null) return const SizedBox.shrink();

    final (icon, title, subtitle, onTap) = draftQuestion != null
        ? (
            Icons.edit_note_rounded,
            'Reprendre ton brouillon',
            draftQuestion.fullTitle,
            () => context.openWriter(draftQuestion.id),
          )
        : (
            Icons.bookmark_outline_rounded,
            'Continuer la lecture',
            'Chapitre ${toRoman(library.chapterNumber(chapter!.id))} · ${chapter.title}',
            () => context.openChapter(chapter.id),
          );

    return Padding(
      padding: const EdgeInsets.only(top: 18),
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
            'Il y a ${years <= 1 ? 'un an' : '$years ans'}, ${author.displayName} écrivait…',
            style: BookText.hand(size: 22, color: BookColors.terracotta),
          ),
          const SizedBox(height: 6),
          Text(answer.text, maxLines: 3, overflow: TextOverflow.ellipsis, style: BookText.prose(size: 15.5, color: BookColors.inkSoft)),
        ],
      ),
    );
  }
}

/// La question du jour, sur un post-it jaune pâle scotché en haut, écrit à la main.
/// Il se soulève quand on le touche ; une fois la page écrite, il se replie en bandeau, avec un
/// compte à rebours jusqu'au prochain souvenir et ce que la famille a répondu.
/// On peut en tirer un autre (quelques fois par jour) ou le passer (« pas aujourd'hui »).
class _DailyNote extends ConsumerStatefulWidget {
  const _DailyNote();

  @override
  ConsumerState<_DailyNote> createState() => _DailyNoteState();
}

class _DailyNoteState extends ConsumerState<_DailyNote> with TickerProviderStateMixin {
  static const _noteColor = Color(0xFFFCEFC7);
  static const _handInk = Color(0xFF5B4636);

  bool _expanded = false;
  Timer? _ticker;

  /// Soulèvement du coin quand on touche le post-it.
  late final AnimationController _peel = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));

  /// Post-it qu'on arrache quand on tire une autre question.
  late final AnimationController _tear = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _peel.dispose();
    _tear.dispose();
    super.dispose();
  }

  void _wiggle() {
    if (!BookMotion.full) return;
    _peel.forward(from: 0).then((_) => _peel.reverse());
  }

  Future<void> _replace(Question? Function() action, {required String failure}) async {
    BookFeedback.play(BookSound.page);
    if (BookMotion.full) await _tear.forward(from: 0);
    final next = action();
    if (next == null) showBookToast(failure);
    if (mounted) {
      setState(() => _expanded = false);
      _tear.value = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final library = ref.watch(libraryProvider).valueOrNull;
    final pick = ref.watch(dailyPickProvider).valueOrNull;
    if (library == null) return const SizedBox.shrink();

    if (pick == null) {
      return PaperSheet(
        child: Column(
          children: [
            const WaxSeal(size: 44, child: Icon(Icons.auto_awesome, color: BookColors.paperLight)),
            const SizedBox(height: 10),
            Text('Ton livre est complet', style: BookText.heading()),
            const SizedBox(height: 4),
            Text(
              'Tu as répondu à toutes les questions. Il ne reste qu\'à relire les pages de ta famille.',
              textAlign: TextAlign.center,
              style: BookText.caption(size: 15),
            ),
          ],
        ),
      );
    }

    final question = pick.question;
    final written = pick.written;
    final family = library.othersAnswersFor(question.id);
    final category = library.categoryOf(question);
    final collapsed = written && !_expanded;
    final actions = ref.read(dailyActionsProvider);

    final now = DateTime.now();
    final midnight = DateTime(now.year, now.month, now.day + 1);
    final left = midnight.difference(now);
    final countdown = left.inHours >= 1 ? '${left.inHours} h' : '${left.inMinutes.clamp(1, 59)} min';

    final header = Row(
      children: [
        Expanded(
          child: Text(
            written ? 'Souvenir du jour  ·  écrit' : 'Souvenir du jour',
            style: BookText.hand(size: 20, color: _handInk.withValues(alpha: 0.75)),
          ),
        ),
        if (written) ...[
          Text('prochain dans $countdown', style: BookText.hand(size: 17, color: _handInk.withValues(alpha: 0.5))),
          Icon(collapsed ? Icons.expand_more_rounded : Icons.expand_less_rounded, color: _handInk.withValues(alpha: 0.6)),
        ] else if (category != null)
          Flexible(
            child: Text(
              category.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BookText.hand(size: 18, color: _handInk.withValues(alpha: 0.55)),
            ),
          ),
      ],
    );

    final smallButton = TextButton.styleFrom(
      foregroundColor: _handInk,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      minimumSize: const Size(0, 32),
      textStyle: BookText.hand(size: 18),
    );

    final body = collapsed
        ? header
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              header,
              const SizedBox(height: 2),
              Text(question.fullTitle, style: BookText.hand(size: 26, color: _handInk)),
              const SizedBox(height: 10),
              Row(
                children: [
                  FilledButton.icon(
                    onPressed: () => written ? context.openQuestion(question.id) : context.openWriter(question.id),
                    style: FilledButton.styleFrom(
                      backgroundColor: BookColors.leather,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      minimumSize: const Size(0, 36),
                      shape: const StadiumBorder(),
                      textStyle: BookText.body(size: 15).copyWith(fontWeight: FontWeight.w600),
                    ),
                    icon: Icon(written ? Icons.menu_book_rounded : Icons.edit_rounded, size: 16),
                    label: Text(written ? 'Relire' : 'Écrire ce souvenir'),
                  ),
                  const Spacer(),
                  if (family.isNotEmpty && !written)
                    TextButton(
                      onPressed: () => context.openQuestion(question.id),
                      style: smallButton,
                      child: Text('La famille (${family.length})'),
                    ),
                ],
              ),
              if (!written)
                Wrap(
                  spacing: 4,
                  children: [
                    TextButton.icon(
                      onPressed: pick.drawsLeft > 0
                          ? () => _replace(actions.drawAnother, failure: 'Plus d\'autre question pour aujourd\'hui.')
                          : null,
                      style: smallButton,
                      icon: const Icon(Icons.casino_outlined, size: 16),
                      label: Text(pick.drawsLeft > 0 ? 'Une autre (${pick.drawsLeft})' : 'Plus de tirage aujourd\'hui'),
                    ),
                    TextButton.icon(
                      onPressed: () => _replace(actions.skipToday, failure: 'Aucune autre question à proposer.'),
                      style: smallButton,
                      icon: const Icon(Icons.bedtime_outlined, size: 16),
                      label: const Text('Pas aujourd\'hui'),
                    ),
                  ],
                ),
            ],
          );

    final note = AnimatedBuilder(
      animation: Listenable.merge([_peel, _tear]),
      builder: (context, child) {
        final peel = Curves.easeOut.transform(_peel.value);
        final tear = Curves.easeInCubic.transform(_tear.value);
        return Transform(
          alignment: Alignment.topCenter,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.0015)
            ..translateByDouble(tear * 60, tear * -40, 0, 1)
            ..rotateZ(-0.012 + tear * 0.35)
            ..rotateX(-peel * 0.18),
          child: Opacity(opacity: 1 - tear, child: child),
        );
      },
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              _wiggle();
              if (written) setState(() => _expanded = !_expanded);
            },
            child: AnimatedSize(
              duration: BookMotion.scaled(const Duration(milliseconds: 260)),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: CustomPaint(
                foregroundPainter: _PeelCornerPainter(_peel),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color.lerp(_noteColor, Colors.white, 0.35)!, _noteColor],
                    ),
                    borderRadius: BorderRadius.circular(3),
                    boxShadow: [
                      BoxShadow(color: BookColors.leatherDark.withValues(alpha: 0.13), blurRadius: 8, offset: const Offset(1, 4)),
                    ],
                  ),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(18, collapsed ? 14 : 18, 14, collapsed ? 10 : 8),
                    child: body,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: -10,
            left: 0,
            right: 0,
            child: Center(child: TapeStrip(width: collapsed ? 64 : 84)),
          ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          note,
          // Une fois la page écrite, ce que la famille a répondu, juste sous le post-it replié.
          if (written && family.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final a in family.take(3))
              _FamilyLine(answer: a, library: library, onTap: () => context.openQuestion(question.id)),
          ],
        ],
      ),
    );
  }
}

class _PeelCornerPainter extends CustomPainter {
  _PeelCornerPainter(this.animation) : super(repaint: animation);

  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    final v = Curves.easeOut.transform(animation.value);
    if (v <= 0.01) return;
    final d = 26 * v;
    final corner = Offset(size.width, size.height);
    final fold = Path()
      ..moveTo(corner.dx - d, corner.dy)
      ..lineTo(corner.dx - d * 0.9, corner.dy - d * 0.9)
      ..lineTo(corner.dx, corner.dy - d)
      ..close();
    canvas.drawPath(
      Path()
        ..moveTo(corner.dx - d, corner.dy)
        ..lineTo(corner.dx, corner.dy)
        ..lineTo(corner.dx, corner.dy - d)
        ..close(),
      Paint()..color = BookColors.paper,
    );
    canvas.drawShadow(fold, Colors.black, 2, false);
    canvas.drawPath(fold, Paint()..color = const Color(0xFFF3DFA4));
  }

  @override
  bool shouldRepaint(_PeelCornerPainter oldDelegate) => false;
}

class _FamilyLine extends StatelessWidget {
  const _FamilyLine({required this.answer, required this.library, required this.onTap});

  final Answer answer;
  final Library library;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final author = library.person(answer.userId);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PersonAvatar(person: author, size: 26),
            const SizedBox(width: 10),
            Expanded(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: '${author.displayName}  ', style: const TextStyle(fontWeight: FontWeight.w700, fontStyle: FontStyle.normal)),
                  TextSpan(text: answer.text),
                ]),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: BookText.prose(size: 14.5, color: BookColors.inkSoft),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Entrée du sommaire : une fiche pastel avec liseré de la couleur du chapitre.
/// Un chapitre terminé porte un ruban doré.
class TableOfContentsEntry extends StatelessWidget {
  const TableOfContentsEntry({super.key, required this.category, required this.number, required this.library});

  final Category category;
  final int number;
  final Library library;

  @override
  Widget build(BuildContext context) {
    final color = category.color ?? BookColors.chapter(number - 1);
    final total = library.questionsOf(category.id).length;
    final done = library.myPagesIn(category.id);
    final progress = library.myProgressIn(category.id);
    final complete = library.isChapterComplete(category.id);
    final radius = BorderRadius.circular(14);

    final card = Material(
      color: Color.lerp(BookColors.paperLight, color, 0.06),
      borderRadius: radius,
      elevation: 0,
      child: InkWell(
        onTap: () => context.openChapter(category.id),
        borderRadius: radius,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(color: complete ? BookColors.goldLight : BookColors.line),
            boxShadow: [BoxShadow(color: BookColors.leatherDark.withValues(alpha: 0.06), blurRadius: 8, offset: const Offset(0, 3))],
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(width: 5, color: color),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        if (category.icon != null) ...[
                                          Image.memory(
                                            category.icon!,
                                            width: 16,
                                            height: 16,
                                            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                                          ),
                                          const SizedBox(width: 6),
                                        ],
                                        ChapterLabel(number, color: color),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(category.title, style: BookText.heading(size: 24)),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text('${(progress * 100).round()} %',
                                      style: BookText.number(size: 26, color: BookColors.deepen(color, 0.15))),
                                  const SizedBox(height: 4),
                                  Text('$done/$total', style: BookText.caption(size: 14)),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          RibbonProgress(value: progress, color: color),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: complete
          ? Stack(
              clipBehavior: Clip.none,
              children: [
                card,
                Positioned(top: -3, right: 70, child: Transform.rotate(angle: 0, child: const _GoldRibbon())),
              ],
            )
          : card,
    );
  }
}

class _GoldRibbon extends StatelessWidget {
  const _GoldRibbon();

  @override
  Widget build(BuildContext context) => const BookmarkRibbon(height: 34, color: BookColors.gold);
}

/// Fil de progression en forme de ruban de signet qui s'allonge, avec une pointe en queue d'aronde.
class RibbonProgress extends StatelessWidget {
  const RibbonProgress({super.key, required this.value, required this.color});

  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.clamp(0, 1)),
      duration: BookMotion.scaled(const Duration(milliseconds: 700)),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => CustomPaint(
        size: const Size(double.infinity, 9),
        painter: _RibbonProgressPainter(v, color),
      ),
    );
  }
}

class _RibbonProgressPainter extends CustomPainter {
  _RibbonProgressPainter(this.value, this.color);

  final double value;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(0, h * 0.2, size.width, h * 0.6), const Radius.circular(3)),
      Paint()..color = BookColors.paperShade,
    );
    if (value <= 0) return;
    final w = math.max(h, size.width * value);
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(w, 0)
      ..lineTo(w - h * 0.55, h / 2)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
    canvas.drawLine(
      Offset(0, h * 0.3),
      Offset(w - h * 0.4, h * 0.3),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.35)
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_RibbonProgressPainter oldDelegate) => oldDelegate.value != value || oldDelegate.color != color;
}
