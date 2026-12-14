import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/book_feedback.dart';
import '../../core/theme/book_theme.dart';
import '../../data/library.dart';
import '../../state/local_store.dart';
import 'book_dialogs.dart';
import 'ornaments.dart';
import 'stamps.dart';
import '../../core/i18n/i18n.dart';

// =============================================================================
// Le marque-page qui se remplit d'encre pendant qu'on écrit
// =============================================================================

/// Ruban de marque-page accroché en haut de la page : il se remplit d'encre au fil des mots,
/// sépia d'abord, puis à la couleur du chapitre, et devient doré quand la page est complète.
/// Un sceau de cire se pose à chaque palier.
class WordRibbon extends StatelessWidget {
  const WordRibbon({super.key, required this.words, required this.color, this.height = 240});

  final int words;
  final Color color;
  final double height;

  /// Une page « bien écrite ».
  static const goal = 150;
  static const marks = [50, 100];
  static const _sepia = Color(0xFFB08A6A);
  static const _width = 24.0;

  @override
  Widget build(BuildContext context) {
    final full = words >= goal;
    final ink = words < marks.first ? _sepia : color;
    return Semantics(
      label: tr('Marque-page : {0} mots sur {1}', [words, goal]),
      child: SizedBox(
        width: _width + 12,
        height: height + 16,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: (words / goal).clamp(0.0, 1.0)),
          duration: BookMotion.scaled(const Duration(milliseconds: 450)),
          curve: Curves.easeOutCubic,
          builder: (context, fill, _) => Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 6,
                top: 0,
                width: _width,
                height: height,
                child: CustomPaint(painter: _RibbonFillPainter(fill: fill, ink: ink, gold: full)),
              ),
              for (final m in marks)
                Positioned(
                  left: 3,
                  top: height * 0.93 * m / goal - 15,
                  child: _PoppingSeal(
                    on: words >= m,
                    child: WaxSeal(
                      size: 30,
                      color: BookColors.seal,
                      child: Text('$m',
                          textScaler: TextScaler.noScaling, style: BookText.label(size: 9.5, color: Colors.white)),
                    ),
                  ),
                ),
              Positioned(
                left: 1,
                top: height * 0.93 - 17,
                child: _PoppingSeal(
                  on: full,
                  child: const WaxSeal(
                    size: 34,
                    color: Color(0xFFD9AA6B),
                    child: Icon(Icons.star_rounded, color: Colors.white, size: 20),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PoppingSeal extends StatelessWidget {
  const _PoppingSeal({required this.on, required this.child});

  final bool on;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: on ? 1 : 0,
      duration: BookMotion.scaled(const Duration(milliseconds: 600)),
      curve: on ? Curves.elasticOut : Curves.easeIn,
      child: AnimatedRotation(
        turns: on ? -0.02 : -0.12,
        duration: BookMotion.scaled(const Duration(milliseconds: 600)),
        curve: Curves.easeOutBack,
        child: child,
      ),
    );
  }
}

class _RibbonFillPainter extends CustomPainter {
  _RibbonFillPainter({required this.fill, required this.ink, required this.gold});

  final double fill;
  final Color ink;
  final bool gold;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final shape = Path()
      ..moveTo(0, 0)
      ..lineTo(w, 0)
      ..lineTo(w, h)
      ..lineTo(w / 2, h * 0.93)
      ..lineTo(0, h)
      ..close();
    canvas.drawShadow(shape, BookColors.leatherDark, 2, false);
    canvas.drawPath(shape, Paint()..color = BookColors.paperShade);
    canvas.save();
    canvas.clipPath(shape);
    final filled = Rect.fromLTWH(0, 0, w, h * fill);
    final paint = Paint();
    if (gold) {
      paint.shader = const LinearGradient(
        colors: [Color(0xFFC3936A), Color(0xFFF3DCAE), Color(0xFFC3936A)],
        stops: [0, 0.45, 1],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    } else {
      paint.color = ink;
    }
    canvas.drawRect(filled, paint);
    // Un peu de relief : le pli du ruban.
    canvas.drawRect(Rect.fromLTWH(w * 0.7, 0, w * 0.3, h), Paint()..color = Colors.black.withValues(alpha: 0.06));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RibbonFillPainter old) => old.fill != fill || old.ink != ink || old.gold != gold;
}

// =============================================================================
// Petit post-it d'explication, affiché une seule fois
// =============================================================================

/// Post-it jaune qui explique une nouveauté la première fois qu'on la voit. « Compris » le range pour de bon.
class PostItTip extends ConsumerStatefulWidget {
  const PostItTip({super.key, required this.id, required this.text});

  final String id;
  final String text;

  @override
  ConsumerState<PostItTip> createState() => _PostItTipState();
}

class _PostItTipState extends ConsumerState<PostItTip> {
  bool _leaving = false;

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(localStoreProvider);
    if (store.tipSeen(widget.id)) return const SizedBox.shrink();
    return AnimatedSlide(
      offset: _leaving ? const Offset(1.2, 0.2) : Offset.zero,
      duration: BookMotion.scaled(const Duration(milliseconds: 380)),
      curve: Curves.easeInBack,
      child: AnimatedRotation(
        turns: _leaving ? 0.03 : -0.004,
        duration: BookMotion.scaled(const Duration(milliseconds: 380)),
        child: Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.fromLTRB(16, 12, 10, 4),
          decoration: BoxDecoration(
            color: const Color(0xFFF8E3A3),
            boxShadow: [
              BoxShadow(
                  color: BookColors.leatherDark.withValues(alpha: 0.22), blurRadius: 10, offset: const Offset(0, 5)),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.text, style: BookText.hand(size: 21)),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _leaving
                      ? null
                      : () async {
                          BookFeedback.play(BookSound.paper);
                          setState(() => _leaving = true);
                          await Future<void>.delayed(BookMotion.scaled(const Duration(milliseconds: 400)));
                          store.markTipSeen(widget.id);
                        },
                  child: Text(tr('Compris')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// La bougie de la série
// =============================================================================

/// La bougie de l'accueil : sa flamme grandit avec la série de jours d'écriture.
/// Les marque-pages de la semaine montrent les jours écrits (et le jour sauvé, en doré).
class StreakCandleCard extends ConsumerStatefulWidget {
  const StreakCandleCard({super.key, required this.library});

  final Library library;

  static String get explanation =>
      tr('Ta bougie grandit chaque jour où tu écris une page. Un jour d\'oubli ? Ton marque-page doré de la semaine la protège.');

  @override
  ConsumerState<StreakCandleCard> createState() => _StreakCandleCardState();
}

class _StreakCandleCardState extends ConsumerState<StreakCandleCard> with SingleTickerProviderStateMixin {
  /// La flamme grandit (0 → 1) quand la série a avancé depuis la dernière fois qu'on a vu la bougie.
  late final AnimationController _grow =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1800), value: 1);
  int _from = 0;
  bool _scheduled = false;

  @override
  void initState() {
    super.initState();
    _from = ref.read(localStoreProvider).candleShown;
  }

  @override
  void dispose() {
    _grow.dispose();
    super.dispose();
  }

  static double flameFor(int days) => days <= 0 ? 0 : 0.55 + math.min(days, 30) / 30 * 0.75;

  /// L'accueil reste en mémoire quand on change d'onglet ou qu'on va écrire : on ne compare donc pas
  /// à l'ouverture de l'écran, mais à chaque fois que la bougie est vraiment visible.
  void _checkGrowth(int days) {
    final store = ref.read(localStoreProvider);
    if (_scheduled || days == store.candleShown || !TickerMode.of(context)) return;
    final from = store.candleShown;
    store.candleShown = days;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted) return;
      setState(() => _from = from);
      if (days > from && days > 0 && !BookMotion.none) {
        _grow.forward(from: 0);
        Future<void>.delayed(const Duration(milliseconds: 250), () {
          BookFeedback.play(BookSound.chime);
          BookFeedback.light();
        });
      } else {
        _grow.value = 1;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final info = widget.library.streakInfoOf(widget.library.me.id, now);
    final days = info.days;
    _checkGrowth(days);
    final today = DateTime(now.year, now.month, now.day);
    final writtenToday = info.written.contains(today);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          label: tr('Bougie : {0} jours d\'affilée', [days]),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              BookFeedback.tap();
              CandleGrowthView.show(context, info);
            },
            child: Row(
              children: [
                AnimatedBuilder(
                  animation: _grow,
                  builder: (context, _) {
                    final v = _grow.value;
                    final flame = _grow.isCompleted
                        ? flameFor(days)
                        : flameFor(_from) + (flameFor(days) - flameFor(_from)) * Curves.elasticOut.transform(v);
                    // Un petit bond de joie : la bougie grossit puis revient.
                    final pop = 1 + 0.35 * math.sin(math.pi * Curves.easeOut.transform(v));
                    return Transform.scale(
                      scale: _grow.isCompleted ? 1 : pop,
                      alignment: Alignment.bottomCenter,
                      child: Candle(flame: flame, size: 64),
                    );
                  },
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        days == 0
                            ? tr('Écris une page pour allumer ta bougie')
                            : days == 1
                                ? tr('1 jour, ta bougie est allumée')
                                : tr('{0} jours d\'affilée', [days]),
                        style: BookText.hand(size: 23),
                      ),
                      if (days > 0 && !writtenToday)
                        Text(tr('Écris aujourd\'hui pour qu\'elle grandisse'), style: BookText.caption(size: 13.5)),
                      const SizedBox(height: 6),
                      _WeekMarks(info: info, today: today),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        PostItTip(id: 'candle', text: StreakCandleCard.explanation),
      ],
    );
  }
}

class _WeekMarks extends StatelessWidget {
  const _WeekMarks({required this.info, required this.today});

  final StreakInfo info;
  final DateTime today;

  static List<String> get _letters => I18n.isEn
      ? const ['M', 'T', 'W', 'T', 'F', 'S', 'S']
      : const ['L', 'M', 'M', 'J', 'V', 'S', 'D'];

  @override
  Widget build(BuildContext context) {
    final monday = Library.weekStartOf(today);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 7; i++)
          Builder(builder: (context) {
            final day = DateTime(monday.year, monday.month, monday.day + i);
            final written = info.written.contains(day);
            final saved = info.saved.contains(day);
            final future = day.isAfter(today);
            final color = saved
                ? BookColors.gold
                : written
                    ? BookColors.seal
                    : future
                        ? BookColors.paperShade.withValues(alpha: 0.5)
                        : BookColors.paperShade;
            return Padding(
              padding: const EdgeInsets.only(right: 5),
              child: CustomPaint(
                painter: _SmallRibbonPainter(color),
                child: SizedBox(
                  width: 20,
                  height: 30,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      _letters[i],
                      textAlign: TextAlign.center,
                      textScaler: TextScaler.noScaling,
                      style: BookText.label(size: 9.5, color: written || saved ? Colors.white : BookColors.inkFaint),
                    ),
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }
}

class _SmallRibbonPainter extends CustomPainter {
  _SmallRibbonPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(size.width / 2, size.height * 0.8)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SmallRibbonPainter old) => old.color != color;
}

/// Une bougie de cire crème ; [flame] donne la taille de la flamme (0 : éteinte).
class Candle extends StatefulWidget {
  const Candle({super.key, required this.flame, this.size = 64});

  final double flame;
  final double size;

  @override
  State<Candle> createState() => _CandleState();
}

class _CandleState extends State<Candle> with SingleTickerProviderStateMixin {
  late final AnimationController _flicker =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  @override
  void initState() {
    super.initState();
    if (BookMotion.full) _flicker.repeat(reverse: true);
  }

  @override
  void dispose() {
    _flicker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        size: Size(widget.size, widget.size * 1.35),
        painter: _CandlePainter(flame: widget.flame, flicker: _flicker),
      ),
    );
  }
}

class _CandlePainter extends CustomPainter {
  _CandlePainter({required this.flame, required this.flicker}) : super(repaint: flicker);

  final double flame;
  final Animation<double> flicker;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final cx = w / 2;
    final bodyTop = h * 0.5;
    final bodyW = w * 0.32;
    // Socle
    canvas.drawOval(Rect.fromCenter(center: Offset(cx, h * 0.95), width: w * 0.8, height: h * 0.08),
        Paint()..color = BookColors.gold);
    canvas.drawOval(Rect.fromCenter(center: Offset(cx, h * 0.93), width: w * 0.8, height: h * 0.08),
        Paint()..color = BookColors.goldLight);
    // Cire
    final body = Rect.fromLTRB(cx - bodyW / 2, bodyTop, cx + bodyW / 2, h * 0.93);
    canvas.drawRect(
      body,
      Paint()
        ..shader =
            const LinearGradient(colors: [Color(0xFFF6ECD8), Color(0xFFFBF7EE), Color(0xFFE2D3B6)]).createShader(body),
    );
    canvas.drawOval(Rect.fromCenter(center: Offset(cx, bodyTop), width: bodyW, height: h * 0.04),
        Paint()..color = const Color(0xFFFFF8EA));
    // Mèche
    canvas.drawLine(
        Offset(cx, bodyTop),
        Offset(cx, bodyTop - h * 0.05),
        Paint()
          ..color = BookColors.ink
          ..strokeWidth = 1.6);
    if (flame <= 0) return;
    final f = flame * (1 + (flicker.value - 0.5) * 0.08);
    final base = Offset(cx, bodyTop - h * 0.035);
    // Halo
    canvas.drawCircle(
      base.translate(0, -h * 0.14 * f),
      w * 0.42 * f,
      Paint()
        ..shader = RadialGradient(colors: [const Color(0xFFFFD98A).withValues(alpha: 0.55), const Color(0x00FFD98A)])
            .createShader(Rect.fromCircle(center: base.translate(0, -h * 0.14 * f), radius: w * 0.42 * f)),
    );
    Path drop(double scale) {
      final fh = h * 0.3 * f * scale, fw = w * 0.2 * f * scale;
      final sway = (flicker.value - 0.5) * fw * 0.3;
      return Path()
        ..moveTo(base.dx + sway, base.dy - fh)
        ..cubicTo(base.dx + fw * 0.6, base.dy - fh * 0.55, base.dx + fw, base.dy - fh * 0.2, base.dx, base.dy)
        ..cubicTo(
            base.dx - fw, base.dy - fh * 0.2, base.dx - fw * 0.6, base.dy - fh * 0.55, base.dx + sway, base.dy - fh);
    }

    canvas.drawPath(drop(1), Paint()..color = const Color(0xFFF4A77E));
    canvas.drawPath(drop(0.55), Paint()..color = const Color(0xFFFBE6A8));
  }

  @override
  bool shouldRepaint(_CandlePainter old) => old.flame != flame;
}

// =============================================================================
// Écran bilan après « Enregistrer »
// =============================================================================

/// Ce qu'affiche le bilan d'une page enregistrée.
class SaveSummaryData {
  const SaveSummaryData({
    required this.words,
    required this.toldAloud,
    required this.chapterTitle,
    required this.pageLabel,
    required this.color,
    required this.chapterBefore,
    required this.chapterAfter,
    required this.chapterLeft,
    required this.pagesBefore,
    required this.pagesAfter,
    required this.lengthRank,
    required this.newPage,
    required this.newStamps,
  });

  final int words;
  final bool toldAloud;
  final String chapterTitle;
  final String pageLabel;
  final Color color;

  /// Avancée du chapitre avant et après (0 à 1), et pages qu'il reste.
  final double chapterBefore;
  final double chapterAfter;
  final int chapterLeft;
  final int pagesBefore;
  final int pagesAfter;

  /// Place de la page parmi ses plus longues (1 : la plus longue), 0 si inconnue.
  final int lengthRank;
  final bool newPage;
  final List<StampInfo> newStamps;
}

/// Le parchemin qui se déroule vers le bas ([progress] de 0 à 1), avec son rouleau de bois au bord.
/// À l'envers, il s'enroule vers le haut.
class ScrollRoll extends StatelessWidget {
  const ScrollRoll({super.key, required this.progress, required this.child});

  final double progress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = progress.clamp(0.0, 1.0);
    // Toujours le même arbre (le contenu garde son état) : déroulé, le rouleau disparaît.
    final rolled = p < 0.999;
    return LayoutBuilder(
      builder: (context, constraints) {
        final h = constraints.maxHeight;
        const roller = 26.0;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            ClipRect(
              child: Align(alignment: Alignment.topCenter, heightFactor: math.max(p, 0.0001), child: child),
            ),
            if (rolled) ...[
              // Ombre portée du papier sur la page du dessous.
              Positioned(
                left: 0,
                right: 0,
                top: h * p,
                height: 18,
                child: const IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x40000000), Color(0x00000000)],
                      ),
                    ),
                  ),
                ),
              ),
              // Le rouleau : il grossit un peu tant qu'il reste du papier enroulé.
              Positioned(
                left: -4,
                right: -4,
                top: h * p - roller / 2,
                height: roller + 10 * (1 - p),
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(roller),
                      gradient: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xFFE9DCC2), Color(0xFFFBF7EE), Color(0xFFD9C8A8), Color(0xFFB59B76)],
                        stops: [0, 0.35, 0.75, 1],
                      ),
                      boxShadow: [
                        BoxShadow(
                            color: BookColors.leatherDark.withValues(alpha: 0.3),
                            blurRadius: 6,
                            offset: const Offset(0, 3)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Le bilan, posé par-dessus la page d'écriture : un cachet de la poste tamponne les mots,
/// puis les jauges se remplissent. [onDone] quand on le quitte.
class SaveSummaryView extends StatefulWidget {
  const SaveSummaryView({super.key, required this.data, required this.onDone});

  final SaveSummaryData data;
  final VoidCallback onDone;

  @override
  State<SaveSummaryView> createState() => _SaveSummaryState();
}

class _SaveSummaryState extends State<SaveSummaryView> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: widget.data.newStamps.isEmpty ? 2600 : 3400),
  );

  @override
  void initState() {
    super.initState();
    if (BookMotion.none) {
      _c.value = 1;
    } else {
      _c.forward();
      _at(0.10, () {
        BookFeedback.play(BookSound.stamp);
        BookFeedback.thump();
      });
      _at(0.45, BookFeedback.light);
      _at(0.65, BookFeedback.light);
      if (widget.data.newStamps.isNotEmpty) {
        _at(0.84, () {
          BookFeedback.play(BookSound.wax);
          BookFeedback.thump();
        });
      }
    }
  }

  void _at(double t, VoidCallback action) {
    Future<void>.delayed(_c.duration! * t, () {
      if (mounted) action();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  bool _closed = false;

  void _close() {
    if (_closed) return;
    _closed = true;
    widget.onDone();
  }

  double _phase(double from, double to, [Curve curve = Curves.easeOutCubic]) =>
      curve.transform(((_c.value - from) / (to - from)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final rank = WriterRank.indexFor(d.pagesAfter);
    final rankUp = rank > WriterRank.indexFor(d.pagesBefore);
    final next = WriterRank.nextFor(d.pagesAfter);
    final stamp = d.newStamps.firstOrNull;
    return Material(
      color: BookColors.paper,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _c.isCompleted ? _close() : _c.value = 1,
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: AnimatedBuilder(
                animation: _c,
                builder: (context, _) {
                  final postmark = _phase(0.05, 0.2, Curves.easeOutBack);
                  final row1 = _phase(0.28, 0.4);
                  final row2 = _phase(0.48, 0.6);
                  final row3 = _phase(0.66, 0.76);
                  final stampIn = _phase(0.8, 0.92, Curves.easeOutBack);
                  final gauge1 = _phase(0.36, 0.56);
                  final gauge2 = _phase(0.56, 0.74);
                  return Column(
                    children: [
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(28, 28, 28, 16),
                          children: [
                            Text(tr('PAGE ENREGISTRÉE'), style: BookText.label(size: 12, color: BookColors.inkFaint)),
                            const SizedBox(height: 8),
                            SizedBox(
                              height: 170,
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Center(
                                    child: Opacity(
                                      opacity: postmark.clamp(0, 1),
                                      child: Transform.scale(
                                        scale: 2.2 - 1.2 * postmark,
                                        child: Transform.rotate(
                                          angle: -0.12,
                                          child: Postmark(
                                            size: 160,
                                            words: d.words,
                                            toldAloud: d.toldAloud,
                                            top: d.pageLabel,
                                            date: DateTime.now(),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 18),
                            _Reveal(
                              t: row1,
                              child: _GaugeRow(
                                title: tr('Chapitre {0}', [d.chapterTitle]),
                                trailing: '${(_lerp(d.chapterBefore, d.chapterAfter, gauge1) * 100).round()} %',
                                value: _lerp(d.chapterBefore, d.chapterAfter, gauge1),
                                color: d.color,
                                note: d.chapterLeft == 0
                                    ? tr('Chapitre complet : le sceau doré est à toi !')
                                    : d.chapterLeft == 1
                                        ? tr('Plus qu\'une page pour le sceau doré')
                                        : tr('Plus que {0} pages pour le sceau doré', [d.chapterLeft]),
                              ),
                            ),
                            _Reveal(
                              t: row2,
                              child: _GaugeRow(
                                title: WriterRank.steps[rank].$2,
                                trailing: next == null ? tr('{0} pages', [d.pagesAfter]) : tr('{0} / {1} pages', [d.pagesAfter, next.$1]),
                                value: next == null
                                    ? 1
                                    : _lerp(rankUp ? 0 : WriterRank.progressFor(d.pagesBefore),
                                        WriterRank.progressFor(d.pagesAfter), gauge2),
                                color: const Color(0xFF86BDEB),
                                note: rankUp
                                    ? tr('Nouveau rang : une dorure de plus sur ton livre !')
                                    : d.newPage
                                        ? tr('Ton livre s\'est épaissi sur l\'étagère')
                                        : tr('Page mise à jour dans ton livre'),
                              ),
                            ),
                            if (!d.toldAloud && d.lengthRank > 0 && d.lengthRank <= 3)
                              _Reveal(
                                t: row3,
                                child: Wrap(
                                  children: [
                                    _Chip(d.lengthRank == 1
                                        ? tr('Ta plus longue page !')
                                        : tr('Ta {0}e plus longue page', [d.lengthRank])),
                                  ],
                                ),
                              ),
                            if (stamp != null) ...[
                              const SizedBox(height: 20),
                              Center(
                                child: Opacity(
                                  opacity: stampIn.clamp(0, 1),
                                  child: Transform.scale(
                                    scale: 2.4 - 1.4 * stampIn,
                                    child: Transform.rotate(angle: -0.08, child: PostageStamp(info: stamp, scale: 1.5)),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Opacity(
                                opacity: stampIn.clamp(0, 1),
                                child: Text(
                                  d.newStamps.length > 1
                                      ? tr('{0} (et {1} autre{2} dans ton album)', [StampInk.nameOf(stamp.color), d.newStamps.length - 1, d.newStamps.length > 2 ? 's' : ''])
                                      : StampInk.nameOf(stamp.color),
                                  textAlign: TextAlign.center,
                                  style: BookText.hand(size: 22, color: BookColors.inkSoft),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      // « Continuer » toujours au même endroit, en bas de l'écran.
                      Padding(
                        padding: const EdgeInsets.fromLTRB(28, 8, 28, 24),
                        child: Opacity(
                          opacity: _c.isCompleted ? 1 : 0.4,
                          child: SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: _close,
                              child: Text(tr('Continuer')),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;
}

/// Après la première page du jour : la bougie en grand, sa flamme qui grandit, et la semaine.
class CandleGrowthView extends StatefulWidget {
  const CandleGrowthView({
    super.key,
    required this.from,
    required this.info,
    required this.onDone,
    this.fromHome = false,
  });

  final int from;
  final StreakInfo info;
  final VoidCallback onDone;

  /// Ouverte en touchant la bougie de l'accueil (et non après une page) : la flamme s'allume
  /// depuis zéro et le texte s'adapte (pas encore écrit aujourd'hui, bougie éteinte…).
  final bool fromHome;

  /// La bougie de l'accueil touchée : la même animation qu'après la première page du jour.
  static Future<void> show(BuildContext context, StreakInfo info) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.transparent,
      transitionDuration: BookMotion.none ? Duration.zero : const Duration(milliseconds: 260),
      pageBuilder: (dialogContext, _, __) => CandleGrowthView(
        from: 0,
        info: info,
        fromHome: true,
        onDone: () => Navigator.of(dialogContext).pop(),
      ),
      transitionBuilder: (context, animation, _, child) => FadeTransition(opacity: animation, child: child),
    );
  }

  @override
  State<CandleGrowthView> createState() => _CandleGrowthViewState();
}

class _CandleGrowthViewState extends State<CandleGrowthView> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    if (BookMotion.none || widget.info.days <= 0) {
      _c.value = 1;
    } else {
      // La flamme grandit une fois la page tournée.
      Future<void>.delayed(Duration(milliseconds: widget.fromHome ? 250 : 450), () {
        if (!mounted) return;
        _c.forward();
        BookFeedback.play(BookSound.chime);
        BookFeedback.light();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _close() {
    if (_closed) return;
    _closed = true;
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final days = widget.info.days;
    final now = DateTime.now();
    return Material(
      color: BookColors.paper,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _close,
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                children: [
                  Expanded(
                    child: Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(28, 28, 28, 16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AnimatedBuilder(
                              animation: _c,
                              builder: (context, _) {
                                final from = _StreakCandleCardState.flameFor(widget.from);
                                final to = _StreakCandleCardState.flameFor(days);
                                final v = _c.value;
                                final flame = from + (to - from) * Curves.elasticOut.transform(v);
                                final pop = 1 + 0.18 * math.sin(math.pi * Curves.easeOut.transform(v));
                                return Transform.scale(
                                  scale: pop,
                                  alignment: Alignment.bottomCenter,
                                  child: Candle(flame: flame, size: 150),
                                );
                              },
                            ),
                            const SizedBox(height: 18),
                            Text(
                              days <= 0
                                  ? tr('Ta bougie t\'attend')
                                  : days <= 1
                                      ? tr('Ta bougie est allumée !')
                                      : tr('{0} jours d\'affilée !', [days]),
                              textAlign: TextAlign.center,
                              style: BookText.display(size: 32),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              days <= 0
                                  ? tr('Écris une page aujourd\'hui pour l\'allumer.')
                                  : widget.fromHome &&
                                          !widget.info.written.contains(DateTime(now.year, now.month, now.day))
                                      ? tr('Écris une page aujourd\'hui pour qu\'elle grandisse encore.')
                                      : widget.info.saved.isNotEmpty
                                          ? tr('Ton marque-page doré a sauvé un jour d\'oubli cette semaine.')
                                          : tr('Reviens écrire demain pour qu\'elle grandisse encore.'),
                              textAlign: TextAlign.center,
                              style: BookText.hand(size: 22, color: BookColors.inkSoft),
                            ),
                            const SizedBox(height: 18),
                            Center(
                              child: _WeekMarks(info: widget.info, today: DateTime(now.year, now.month, now.day)),
                            ),
                            if (widget.fromHome) ...[
                              const SizedBox(height: 16),
                              Text(
                                StreakCandleCard.explanation,
                                textAlign: TextAlign.center,
                                style: BookText.caption(size: 14),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                  // « Continuer » toujours en bas, comme dans le bilan.
                  Padding(
                    padding: const EdgeInsets.fromLTRB(28, 8, 28, 24),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(onPressed: _close, child: Text(tr('Continuer'))),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Reveal extends StatelessWidget {
  const _Reveal({required this.t, required this.child});

  final double t;
  final Widget child;

  @override
  Widget build(BuildContext context) => Opacity(
        opacity: t.clamp(0, 1),
        child: Transform.translate(offset: Offset(0, (1 - t) * 12), child: child),
      );
}

class _GaugeRow extends StatelessWidget {
  const _GaugeRow({
    required this.title,
    required this.trailing,
    required this.value,
    required this.color,
    required this.note,
  });

  final String title;
  final String trailing;
  final double value;
  final Color color;
  final String note;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(child: Text(title, style: BookText.heading(size: 19))),
              Text(trailing, style: BookText.hand(size: 21, color: BookColors.inkSoft)),
            ],
          ),
          const SizedBox(height: 6),
          Container(
            height: 16,
            decoration: BoxDecoration(color: BookColors.paperShade, borderRadius: BorderRadius.circular(9)),
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: value.clamp(0.0, 1.0),
              child: Container(decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(9))),
            ),
          ),
          const SizedBox(height: 4),
          Text(note, style: BookText.hand(size: 19, color: BookColors.inkSoft)),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: BookColors.paperShade, borderRadius: BorderRadius.circular(14)),
        child: Text(text, style: BookText.label(size: 12.5, color: BookColors.leatherDark)),
      );
}

/// Cachet de la poste : le nombre de mots au centre, le chapitre et la page en arc, la date en bas.
class Postmark extends StatelessWidget {
  const Postmark({
    super.key,
    required this.words,
    required this.top,
    required this.date,
    this.toldAloud = false,
    this.size = 160,
  });

  final int words;
  final String top;
  final DateTime date;
  final bool toldAloud;
  final double size;

  static const ink = Color(0xFF6F92B8);
  static List<String> get _months => [
    tr('JANV.'),
    tr('FÉVR.'),
    tr('MARS'),
    tr('AVR.'),
    tr('MAI'),
    tr('JUIN'),
    tr('JUIL.'),
    tr('AOÛT'),
    tr('SEPT.'),
    tr('OCT.'),
    tr('NOV.'),
    tr('DÉC.')
  ];

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: toldAloud ? tr('Page racontée à voix haute') : (words > 1 ? tr('{0} mots', [words]) : tr('{0} mot', [words])),
      child: CustomPaint(
        size: Size.square(size),
        painter: _PostmarkPainter(
          center: toldAloud ? '♪' : '$words',
          under: toldAloud ? tr('À VOIX HAUTE') : (words > 1 ? tr('MOTS') : tr('MOT')),
          top: top.toUpperCase(),
          date: '${date.day} ${_months[date.month - 1]} ${date.year}',
        ),
      ),
    );
  }
}

class _PostmarkPainter extends CustomPainter {
  _PostmarkPainter({required this.center, required this.under, required this.top, required this.date});

  final String center;
  final String under;
  final String top;
  final String date;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..color = Postmark.ink.withValues(alpha: 0.9);
    canvas.drawCircle(c, r * 0.94, stroke..strokeWidth = r * 0.05);
    canvas.drawCircle(c, r * 0.64, stroke..strokeWidth = r * 0.025);

    TextPainter text(String s, double fontSize, {FontWeight weight = FontWeight.w800, bool serif = false}) {
      final style = serif
          ? BookText.heading(size: fontSize, color: Postmark.ink)
          : BookText.label(size: fontSize, color: Postmark.ink).copyWith(fontWeight: weight, letterSpacing: 1.2);
      return TextPainter(text: TextSpan(text: s, style: style), textDirection: TextDirection.ltr)..layout();
    }

    final big = text(center, r * 0.42, serif: true);
    big.paint(canvas, c - Offset(big.width / 2, big.height * 0.62));
    final small = text(under, r * 0.13);
    small.paint(canvas, c + Offset(-small.width / 2, r * 0.26));

    // Le haut, en arc entre les deux cercles.
    _arcText(canvas, c, r * 0.79, top, r * 0.13, upper: true);
    _arcText(canvas, c, r * 0.79, date, r * 0.12, upper: false);
  }

  void _arcText(Canvas canvas, Offset c, double radius, String s, double fontSize, {required bool upper}) {
    final style = BookText.label(size: fontSize, color: Postmark.ink).copyWith(letterSpacing: 0);
    final painters = [
      for (final ch in s.characters)
        TextPainter(text: TextSpan(text: ch, style: style), textDirection: TextDirection.ltr)..layout()
    ];
    const spacing = 1.18;
    final total = painters.fold<double>(0, (sum, p) => sum + p.width * spacing);
    final sweep = math.min(total / radius, math.pi * 0.85);
    final scale = sweep / (total / radius);
    var angle = (upper ? -math.pi / 2 : math.pi / 2) + (upper ? -sweep / 2 : sweep / 2);
    for (final p in painters) {
      final step = p.width * spacing * scale / radius;
      final mid = angle + (upper ? step / 2 : -step / 2);
      canvas.save();
      canvas.translate(c.dx + radius * math.cos(mid), c.dy + radius * math.sin(mid));
      canvas.rotate(upper ? mid + math.pi / 2 : mid - math.pi / 2);
      p.paint(canvas, Offset(-p.width / 2, -p.height / 2));
      canvas.restore();
      angle += upper ? step : -step;
    }
  }

  @override
  bool shouldRepaint(_PostmarkPainter old) =>
      old.center != center || old.under != under || old.top != top || old.date != date;
}

// =============================================================================
// Sceau doré du chapitre terminé
// =============================================================================

/// Sceau de cire doré posé sur un chapitre terminé. [stamp] le fait tomber (la première fois).
class GoldChapterSeal extends StatelessWidget {
  const GoldChapterSeal({super.key, this.size = 34, this.stamp = false});

  final double size;
  final bool stamp;

  static const color = Color(0xFFD9AA6B);

  @override
  Widget build(BuildContext context) {
    final seal = Transform.rotate(
      angle: -0.14,
      child: WaxSeal(
        size: size,
        color: color,
        child: Icon(Icons.star_rounded, color: Colors.white, size: size * 0.58),
      ),
    );
    if (!stamp || !BookMotion.full) return Semantics(label: tr('Chapitre terminé'), child: seal);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 1300),
      builder: (context, v, child) {
        // Un temps d'attente (les confettis d'abord), puis le sceau tombe et presse.
        final t = Curves.easeOutBack.transform(((v - 0.45) / 0.55).clamp(0.0, 1.0));
        return Opacity(opacity: t.clamp(0, 1), child: Transform.scale(scale: 3 - 2 * t, child: child));
      },
      child: seal,
    );
  }
}
