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
        const SizedBox(height: 28),
        _DailyNote(library: library),
        const OrnamentDivider(label: 'Sommaire', padding: EdgeInsets.only(top: 26, bottom: 14)),
        if (library.categories.isEmpty) const EmptyNote('Le sommaire est encore vide.'),
        for (var i = 0; i < library.categories.length; i++)
          _TableOfContentsEntry(category: library.categories[i], number: i + 1, library: library),
      ],
    );
  }
}

/// La question du jour, sur un post-it jaune pâle scotché en haut, écrit à la main.
/// La question est retenue pour la journée : une fois qu'on y a répondu, le post-it se replie
/// en un bandeau discret qu'on peut rouvrir.
class _DailyNote extends ConsumerStatefulWidget {
  const _DailyNote({required this.library});

  final Library library;

  @override
  ConsumerState<_DailyNote> createState() => _DailyNoteState();
}

class _DailyNoteState extends ConsumerState<_DailyNote> {
  static const _noteColor = Color(0xFFFCEFC7);
  static const _handInk = Color(0xFF5B4636);
  static const _pinKey = 'daily_question';

  bool _expanded = false;

  /// La question du jour reste la même toute la journée, même après y avoir répondu.
  Question? _todayQuestion() {
    final library = widget.library;
    final now = DateTime.now();
    final today = '${now.year}-${now.month}-${now.day}';
    final prefs = ref.read(sharedPrefsProvider);
    final pinned = prefs.getString(_pinKey)?.split(':');
    if (pinned != null && pinned.length == 2 && pinned[0] == today) {
      final question = library.question(int.tryParse(pinned[1]) ?? -1);
      if (question != null) return question;
    }
    final question = library.dailyQuestion(now);
    if (question != null) prefs.setString(_pinKey, '$today:${question.id}');
    return question;
  }

  @override
  Widget build(BuildContext context) {
    final library = widget.library;
    final question = _todayQuestion();

    if (question == null) {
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

    final written = library.isWrittenByMe(question.id);
    final familyAnswers = library.answersFor(question.id).length;
    final category = library.categoryOf(question);
    final collapsed = written && !_expanded;

    final header = Row(
      children: [
        Expanded(
          child: Text(
            written ? 'Souvenir du jour  ·  écrit' : 'Souvenir du jour',
            style: BookText.hand(size: 20, color: _handInk.withValues(alpha: 0.75)),
          ),
        ),
        if (written)
          Icon(collapsed ? Icons.expand_more_rounded : Icons.expand_less_rounded, color: _handInk.withValues(alpha: 0.6))
        else if (category != null)
          Text(category.title, style: BookText.hand(size: 18, color: _handInk.withValues(alpha: 0.55))),
      ],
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
                  if (familyAnswers > 0 && !written)
                    TextButton(
                      onPressed: () => context.openQuestion(question.id),
                      style: TextButton.styleFrom(foregroundColor: _handInk, padding: const EdgeInsets.symmetric(horizontal: 6)),
                      child: Text('La famille ($familyAnswers)'),
                    ),
                ],
              ),
            ],
          );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Transform.rotate(
        angle: -0.012,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: written ? () => setState(() => _expanded = !_expanded) : null,
              child: AnimatedSize(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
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
                    padding: EdgeInsets.fromLTRB(18, collapsed ? 14 : 18, 14, collapsed ? 10 : 12),
                    child: body,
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
      ),
    );
  }
}

/// Entrée du sommaire : une fiche pastel avec liseré de la couleur du chapitre.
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
    final radius = BorderRadius.circular(14);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Color.lerp(BookColors.paperLight, color, 0.06),
        borderRadius: radius,
        elevation: 0,
        child: InkWell(
          onTap: () => context.openChapter(category.id),
          borderRadius: radius,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: BookColors.line),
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
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: progress,
                                minHeight: 6,
                                color: color,
                                backgroundColor: BookColors.paperShade,
                              ),
                            ),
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
      ),
    );
  }
}
