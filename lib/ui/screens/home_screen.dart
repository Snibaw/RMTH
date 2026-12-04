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
        const OrnamentDivider(label: 'Sommaire', padding: EdgeInsets.only(top: 34, bottom: 14)),
        if (library.categories.isEmpty) const EmptyNote('Le sommaire est encore vide.'),
        for (var i = 0; i < library.categories.length; i++)
          _TableOfContentsEntry(category: library.categories[i], number: i + 1, library: library),
      ],
    );
  }
}

/// La question du jour, sur un vrai post-it : papier pastel (couleur du jour), écriture manuscrite,
/// bout de washi tape et coin corné.
class _DailyNote extends StatelessWidget {
  const _DailyNote({required this.library});

  final Library library;

  static const _noteColors = [Color(0xFFFFF1A8), Color(0xFFFFDCE3), Color(0xFFD9F1D2), Color(0xFFD7EAFB)];
  static const _tapeColors = [Color(0xFFF5B8C6), Color(0xFFA9D3F0), Color(0xFFF7CE8A), Color(0xFFBFDDB0)];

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

    final now = DateTime.now();
    final day = now.difference(DateTime(2020)).inDays;
    final noteColor = _noteColors[day % _noteColors.length];
    final tapeColor = _tapeColors[(day + 1) % _tapeColors.length];
    final chapter = library.chapterNumber(question.categoryId);
    final category = library.categoryOf(question);
    final familyAnswers = library.answersFor(question.id).length;
    final handInk = BookColors.deepen(noteColor, 0.78);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Transform.rotate(
        angle: -0.025,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            CustomPaint(
              painter: _PostItPainter(noteColor),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text('Souvenir du jour', style: BookText.hand(size: 21, color: handInk.withValues(alpha: 0.75)))),
                        Text(formatFrenchDate(now), style: BookText.hand(size: 18, color: handInk.withValues(alpha: 0.6))),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(question.fullTitle, style: BookText.hand(size: 31, color: handInk)),
                    const SizedBox(height: 6),
                    Text(
                      'Chapitre ${toRoman(chapter)}${category == null ? '' : ' · ${category.title}'}',
                      style: BookText.hand(size: 19, color: handInk.withValues(alpha: 0.6)),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        FilledButton.icon(
                          onPressed: () => context.openWriter(question.id),
                          style: FilledButton.styleFrom(
                            backgroundColor: BookColors.leather,
                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                            shape: const StadiumBorder(),
                          ),
                          icon: const Icon(Icons.edit_rounded, size: 17),
                          label: const Text('Écrire ce souvenir'),
                        ),
                        if (familyAnswers > 0)
                          TextButton(
                            onPressed: () => context.openQuestion(question.id),
                            style: TextButton.styleFrom(foregroundColor: handInk),
                            child: Text('Lire la famille ($familyAnswers)'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            Positioned(top: -12, left: 18, child: _WashiTape(color: tapeColor)),
          ],
        ),
      ),
    );
  }
}

/// Post-it : papier légèrement ombré en bas, coin inférieur droit corné.
class _PostItPainter extends CustomPainter {
  _PostItPainter(this.color);

  final Color color;

  static const _fold = 26.0;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final note = Path()
      ..moveTo(0, 0)
      ..lineTo(w, 0)
      ..lineTo(w, h - _fold)
      ..quadraticBezierTo(w - 4, h - 6, w - _fold, h)
      ..lineTo(0, h)
      ..close();

    // Ombre plus marquée en bas : le papier se décolle un peu.
    canvas.drawPath(
      note.shift(const Offset(2, 5)),
      Paint()
        ..color = BookColors.leatherDark.withValues(alpha: 0.16)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
    canvas.drawPath(
      note,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color.lerp(color, Colors.white, 0.25)!, color, Color.lerp(color, Colors.black, 0.04)!],
          stops: const [0, 0.25, 1],
        ).createShader(Offset.zero & size),
    );
    // Bande collante un peu plus mate en haut.
    canvas.drawRect(Rect.fromLTWH(0, 0, w, 14), Paint()..color = Colors.black.withValues(alpha: 0.025));

    // Coin corné.
    final corner = Path()
      ..moveTo(w, h - _fold)
      ..quadraticBezierTo(w - _fold * 0.75, h - _fold * 0.8, w - _fold, h)
      ..quadraticBezierTo(w - 4, h - 6, w, h - _fold)
      ..close();
    canvas.drawPath(
      corner.shift(const Offset(-1.5, -1.5)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.12)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );
    canvas.drawPath(
      corner,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomRight,
          end: Alignment.topLeft,
          colors: [Color.lerp(color, Colors.black, 0.12)!, Color.lerp(color, Colors.white, 0.35)!],
        ).createShader(Rect.fromLTWH(w - _fold, h - _fold, _fold, _fold)),
    );
  }

  @override
  bool shouldRepaint(_PostItPainter oldDelegate) => oldDelegate.color != color;
}

/// Bout de washi tape à rayures, posé de travers.
class _WashiTape extends StatelessWidget {
  const _WashiTape({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: -0.18,
      child: CustomPaint(size: const Size(92, 24), painter: _WashiPainter(color)),
    );
  }
}

class _WashiPainter extends CustomPainter {
  _WashiPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // Bords dentelés, comme un ruban déchiré à la main.
    final path = Path()..moveTo(0, 0);
    path.lineTo(size.width, 0);
    for (var y = 0.0; y <= size.height; y += 4) {
      path.lineTo(size.width - ((y ~/ 4).isEven ? 2.5 : 0), y);
    }
    path.lineTo(0, size.height);
    for (var y = size.height; y >= 0; y -= 4) {
      path.lineTo((y ~/ 4).isEven ? 2.5 : 0, y);
    }
    path.close();

    canvas.save();
    canvas.clipPath(path);
    canvas.drawRect(Offset.zero & size, Paint()..color = color.withValues(alpha: 0.82));
    final stripe = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..strokeWidth = 4;
    for (var x = -size.height; x < size.width; x += 11) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), stripe);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_WashiPainter oldDelegate) => oldDelegate.color != color;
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
