part of '../home_screen.dart';

// Sommaire de l'accueil : lignes de famille, entrées de chapitre et ruban de progression.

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
                                        ChapterIcon(category: category, size: 18, color: BookColors.deepen(color, 0.25)),
                                        const SizedBox(width: 6),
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
                // Le sceau doré du chapitre terminé, posé sur le bord de la carte.
                const Positioned(left: -10, top: -10, child: GoldChapterSeal(size: 32)),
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
