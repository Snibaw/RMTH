import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/router/page_turn.dart' show CurlPainter, PageCurl;
import '../../core/services/book_feedback.dart';
import '../../core/theme/book_theme.dart';
import '../../state/providers.dart';

/// Ouverture du livre au lancement, en trois temps :
/// 1. le ruban noué autour du livre se défait (le nœud tourne, les deux brins glissent hors de l'écran) ;
/// 2. la couverture pivote sur sa reliure et un nuage de poussière dorée s'échappe du livre ;
/// 3. trois pages s'effeuillent d'affilée avant de découvrir l'accueil.
/// On touche n'importe où, ou on tire la couverture du doigt de droite à gauche.
class LaunchCover extends ConsumerStatefulWidget {
  const LaunchCover({super.key, required this.onOpened});

  final VoidCallback onOpened;

  @override
  ConsumerState<LaunchCover> createState() => _LaunchCoverState();
}

class _LaunchCoverState extends ConsumerState<LaunchCover> with SingleTickerProviderStateMixin {
  static const _total = Duration(milliseconds: 2600);

  // Les trois temps de l'animation, sur une échelle de 0 à 1.
  static const _ribbonEnd = 0.17;
  static const _coverStart = 0.15;
  static const _coverEnd = 0.56;
  static const _pages = 3;
  static const _pageStart = 0.5;
  static const _pageStep = 0.12;
  static const _pageLength = 0.22;

  late final AnimationController _controller = AnimationController(vsync: this, duration: _total)
    ..addListener(_sounds)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) widget.onOpened();
    });

  bool _started = false;
  bool _coverSounded = false;
  int _pagesSounded = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  static double _interval(double t, double a, double b) => ((t - a) / (b - a)).clamp(0.0, 1.0);

  /// Un bruit pour la couverture, puis un par page qui tourne.
  void _sounds() {
    final t = _controller.value;
    if (!_started && t > 0) {
      _started = true;
      BookFeedback.light();
    }
    if (!_coverSounded && t >= _coverStart) {
      _coverSounded = true;
      BookFeedback.play(BookSound.bookOpen);
    }
    while (_pagesSounded < _pages && t >= _pageStart + _pagesSounded * _pageStep) {
      _pagesSounded++;
      BookFeedback.pageTurn();
    }
  }

  void _open({double velocity = 0}) {
    if (BookMotion.none) {
      BookFeedback.play(BookSound.bookOpen);
      widget.onOpened();
      return;
    }
    final remaining = 1 - _controller.value;
    final fast = velocity.abs() > 600;
    _controller.animateTo(
      1,
      duration: Duration(milliseconds: math.max(1, (_total.inMilliseconds * remaining * (fast ? 0.7 : 1)).round())),
      curve: Curves.linear,
    );
  }

  void _dragUpdate(DragUpdateDetails details, double width) {
    if (BookMotion.none) return;
    // Le doigt mène le ruban et la couverture ; une fois lâchée, la suite se joue seule.
    final next = _controller.value - details.primaryDelta! / (width * 1.6);
    _controller.value = next.clamp(0.0, _coverEnd);
  }

  void _dragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (BookMotion.none || velocity < -250 || _controller.value > 0.12) {
      _open(velocity: velocity);
    } else {
      // Pas assez tirée : tout retombe doucement.
      _controller.animateTo(0, duration: const Duration(milliseconds: 420), curve: Curves.easeOutBack);
      _started = false;
      _coverSounded = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(sessionProvider).valueOrNull;
    final name = me == null ? '' : (me.firstname.isNotEmpty ? me.displayName : '');
    final cover = Material(type: MaterialType.transparency, child: _Cover(name: name));
    return Positioned.fill(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _open(),
            onHorizontalDragUpdate: (d) => _dragUpdate(d, size.width),
            onHorizontalDragEnd: _dragEnd,
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final t = _controller.value;
                final ribbon = Curves.easeInCubic.transform(_interval(t, 0, _ribbonEnd));
                final open = Curves.easeInOutSine.transform(_interval(t, _coverStart, _coverEnd));
                final dust = _interval(t, _coverStart + 0.05, 0.95);
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    // Les pages qui s'effeuillent, la plus profonde en dessous.
                    // Les feuilles se courbent comme du papier ; seule la couverture reste rigide.
                    for (var i = _pages - 1; i >= 0; i--)
                      _curling(
                        size,
                        Curves.easeInOutSine.transform(
                          _interval(t, _pageStart + i * _pageStep, _pageStart + i * _pageStep + _pageLength),
                        ),
                        _LoosePage(seed: i),
                      ),
                    if (open < 1) _turning(size, open, cover, maxAngle: math.pi * 0.5, cover: true),
                    if (dust > 0 && dust < 1)
                      IgnorePointer(child: CustomPaint(painter: _DustBurstPainter(dust), size: size)),
                    if (ribbon < 1) IgnorePointer(child: _Ribbon(progress: ribbon, size: size)),
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  }

  /// Une feuille souple : son coin se soulève, elle se gondole et se replie vers la reliure.
  Widget _curling(Size size, double p, Widget child) {
    if (p >= 1) return const SizedBox.shrink();
    if (p <= 0) return child;
    final curl = PageCurl(size, p);
    return Stack(
      fit: StackFit.expand,
      children: [
        ClipPath(clipper: _UnturnedClipper(curl), child: child),
        IgnorePointer(child: CustomPaint(painter: CurlPainter(curl), size: size)),
      ],
    );
  }

  /// La couverture, rigide, qui pivote sur la reliure, à gauche.
  Widget _turning(Size size, double p, Widget child, {required double maxAngle, bool cover = false}) {
    if (p >= 1) return const SizedBox.shrink();
    final angle = p * maxAngle;
    final light = math.sin(angle);
    return Transform(
      alignment: Alignment.centerLeft,
      transform: Matrix4.identity()
        ..setEntry(3, 2, (cover ? 0.5 : 0.8) / size.width)
        ..rotateY(angle),
      child: Opacity(
        opacity: p < 0.85 ? 1 : (1 - (p - 0.85) / 0.15).clamp(0.0, 1.0),
        child: Stack(
          fit: StackFit.expand,
          children: [
            child,
            // La lumière glisse sur la feuille quand elle se soulève.
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.white.withValues(alpha: 0.10 * light),
                      Colors.black.withValues(alpha: (cover ? 0.28 : 0.16) * light),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Partie de la feuille pas encore tournée : à gauche du pli.
class _UnturnedClipper extends CustomClipper<Path> {
  _UnturnedClipper(this.curl);

  final PageCurl curl;

  @override
  Path getClip(Size size) => Path.combine(PathOperation.difference, Path()..addRect(Offset.zero & size), curl.revealed);

  @override
  bool shouldReclip(_UnturnedClipper oldClipper) => oldClipper.curl.p != curl.p || oldClipper.curl.size != curl.size;
}

/// Une page de garde : papier crème, filet doré et quelques lignes de texte estompées.
class _LoosePage extends StatelessWidget {
  const _LoosePage({required this.seed});

  final int seed;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Color.lerp(BookColors.paper, BookColors.paperLight, seed / 3)!,
        border: const Border(left: BorderSide(color: BookColors.paperEdge, width: 2)),
      ),
      child: CustomPaint(painter: _PageLinesPainter(seed)),
    );
  }
}

class _PageLinesPainter extends CustomPainter {
  const _PageLinesPainter(this.seed);

  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(seed * 17 + 3);
    final ink = Paint()..color = BookColors.inkSoft.withValues(alpha: 0.13);
    const left = 34.0;
    final width = size.width - left - 30;
    var y = size.height * 0.16;
    canvas.drawRRect(
      RRect.fromLTRBR(left, y, left + width * 0.5, y + 14, const Radius.circular(7)),
      Paint()..color = BookColors.ink.withValues(alpha: 0.18),
    );
    y += 46;
    while (y < size.height * 0.86) {
      for (var i = 0; i < 5 && y < size.height * 0.86; i++) {
        final w = i == 4 ? width * (0.3 + random.nextDouble() * 0.3) : width - random.nextDouble() * 20;
        canvas.drawRRect(RRect.fromLTRBR(left, y, left + w, y + 7, const Radius.circular(3.5)), ink);
        y += 22;
      }
      y += 16;
    }
  }

  @override
  bool shouldRepaint(_PageLinesPainter oldDelegate) => oldDelegate.seed != seed;
}

/// Le ruban rose noué autour du livre : le nœud tourne et rétrécit, les brins filent en haut et en bas.
class _Ribbon extends StatelessWidget {
  const _Ribbon({required this.progress, required this.size});

  final double progress;
  final Size size;

  static const _color = Color(0xFFD9A3A8);
  static const _shade = Color(0xFFB97F86);

  @override
  Widget build(BuildContext context) {
    // Le ruban passe dans la marge droite de la couverture et le nœud se pose en bas à droite :
    // ni l'un ni l'autre ne mord plus sur l'étiquette ou sur « Appuie n'importe où ».
    final x = size.width - 42;
    final knotY = size.height * 0.86;
    final slide = progress * size.height * 0.95;
    const band = 24.0;
    Widget strand({required bool top}) => Positioned(
          left: x - band / 2,
          width: band,
          top: top ? -slide : knotY + slide,
          height: top ? knotY : size.height - knotY + 2,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [_shade, _color, _color, _shade], stops: [0, 0.3, 0.7, 1]),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 6, offset: const Offset(2, 0))],
            ),
          ),
        );
    return Stack(
      children: [
        strand(top: true),
        strand(top: false),
        Positioned(
          left: x - 60,
          top: knotY - 40,
          width: 120,
          height: 80,
          child: Opacity(
            opacity: (1 - progress * 1.4).clamp(0.0, 1.0),
            child: Transform.rotate(
              angle: progress * math.pi * 0.9,
              child: Transform.scale(scale: 0.78 * (1 - progress * 0.6), child: const CustomPaint(painter: _BowPainter(_color, _shade))),
            ),
          ),
        ),
      ],
    );
  }
}

class _BowPainter extends CustomPainter {
  const _BowPainter(this.color, this.shade);

  final Color color;
  final Color shade;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final fill = Paint()..color = color;
    final line = Paint()
      ..color = shade
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawShadow(Path()..addOval(Rect.fromCenter(center: c, width: 100, height: 50)), Colors.black, 4, false);
    for (final dir in [-1.0, 1.0]) {
      final loop = Path()
        ..moveTo(c.dx, c.dy)
        ..cubicTo(c.dx + dir * 30, c.dy - 40, c.dx + dir * 60, c.dy - 18, c.dx + dir * 50, c.dy + 4)
        ..cubicTo(c.dx + dir * 44, c.dy + 18, c.dx + dir * 20, c.dy + 10, c.dx, c.dy)
        ..close();
      canvas.drawPath(loop, fill);
      canvas.drawPath(loop, line);
      final tail = Path()
        ..moveTo(c.dx, c.dy)
        ..lineTo(c.dx + dir * 26, c.dy + 38)
        ..lineTo(c.dx + dir * 14, c.dy + 34)
        ..lineTo(c.dx + dir * 4, c.dy + 40)
        ..close();
      canvas.drawPath(tail, fill);
      canvas.drawPath(tail, line);
    }
    canvas.drawCircle(c, 9, Paint()..color = shade);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Poussière dorée qui s'échappe du livre quand la couverture s'ouvre.
class _DustBurstPainter extends CustomPainter {
  _DustBurstPainter(this.t);

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(11);
    final paint = Paint();
    final ease = Curves.easeOutCubic.transform(t);
    for (var i = 0; i < 46; i++) {
      final origin = Offset(size.width * (0.05 + random.nextDouble() * 0.35), size.height * (0.15 + random.nextDouble() * 0.7));
      final angle = -math.pi / 2 + (random.nextDouble() - 0.35) * math.pi * 0.9;
      final speed = size.width * (0.25 + random.nextDouble() * 0.55);
      final drift = Offset(math.cos(angle), math.sin(angle)) * speed * ease;
      final wobble = math.sin(t * math.pi * 4 + i) * 6;
      final pos = origin + drift + Offset(wobble, -size.height * 0.08 * t);
      final fade = t < 0.15 ? t / 0.15 : (1 - t) / 0.85;
      final twinkle = 0.6 + 0.4 * math.sin(t * 30 + i * 1.7);
      paint.color = (i.isEven ? const Color(0xFFFFE6A8) : const Color(0xFFF6D6D9)).withValues(alpha: (0.85 * fade * twinkle).clamp(0.0, 1.0));
      canvas.drawCircle(pos, 1.2 + random.nextDouble() * 2.6, paint);
    }
  }

  @override
  bool shouldRepaint(_DustBurstPainter oldDelegate) => oldDelegate.t != t;
}

/// La couverture : une toile bleu ardoise, une reliure plus sombre à gauche, et une étiquette crème.
class _Cover extends StatelessWidget {
  const _Cover({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    const cloth = Color(0xFF5E7586);
    const clothDeep = Color(0xFF4A5F6F);
    const gilt = Color(0xFFF3DDB3);
    const label = Color(0xFFFFF8EA);
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF7189A0), cloth, clothDeep],
          stops: [0, 0.55, 1],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const CustomPaint(painter: _ClothPainter()),
          // Reliure : bande plus sombre avec deux nervures et une couture.
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 34,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [clothDeep.withValues(alpha: 1), const Color(0xFF53697A), clothDeep.withValues(alpha: 0.0)],
                  stops: const [0, 0.7, 1],
                ),
              ),
              child: const CustomPaint(painter: _StitchPainter()),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(58, 30, 30, 30),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: gilt.withValues(alpha: 0.75), width: 1.2),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    const Spacer(flex: 3),
                    // Étiquette crème collée au centre, comme sur un album de famille.
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 26),
                      padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
                      decoration: BoxDecoration(
                        color: label,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: BookColors.goldLight, width: 1),
                        boxShadow: [
                          BoxShadow(color: BookColors.leatherDark.withValues(alpha: 0.22), blurRadius: 14, offset: const Offset(0, 6)),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Raconte Moi\nTon Histoire',
                            textAlign: TextAlign.center,
                            style: BookText.display(size: 36, color: BookColors.ink).copyWith(height: 1.15),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(width: 40, height: 1, color: BookColors.terracotta.withValues(alpha: 0.6)),
                              const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 10),
                                child: Icon(Icons.auto_stories_outlined, size: 16, color: BookColors.terracotta),
                              ),
                              Container(width: 40, height: 1, color: BookColors.terracotta.withValues(alpha: 0.6)),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            name.isEmpty ? 'Le livre de mes souvenirs' : 'Les souvenirs de\n$name',
                            textAlign: TextAlign.center,
                            style: BookText.hand(size: 27, color: BookColors.terracotta),
                          ),
                        ],
                      ),
                    ),
                    // L'invitation se pose au début du tiers bas de la couverture.
                    const Spacer(flex: 2),
                    const _BobbingHint(color: label),
                    const Spacer(flex: 3),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Grain très léger de la toile.
class _ClothPainter extends CustomPainter {
  const _ClothPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.05)
      ..strokeWidth = 1;
    for (double y = 0; y < size.height; y += 4) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
    paint.color = Colors.black.withValues(alpha: 0.025);
    for (double x = 0; x < size.width; x += 5) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Couture et nervures de la reliure.
class _StitchPainter extends CustomPainter {
  const _StitchPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final stitch = Paint()
      ..color = const Color(0xFFF3DDB3).withValues(alpha: 0.7)
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    final x = size.width - 8;
    for (double y = 12; y < size.height - 12; y += 14) {
      canvas.drawLine(Offset(x, y), Offset(x, y + 7), stitch);
    }
    final rib = Paint()
      ..color = Colors.black.withValues(alpha: 0.10)
      ..strokeWidth = 3;
    for (final f in [0.18, 0.82]) {
      canvas.drawLine(Offset(0, size.height * f), Offset(size.width - 12, size.height * f), rib);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// « Appuie n'importe où pour commencer », qui flotte doucement de haut en bas.
class _BobbingHint extends StatefulWidget {
  const _BobbingHint({required this.color});

  final Color color;

  @override
  State<_BobbingHint> createState() => _BobbingHintState();
}

class _BobbingHintState extends State<_BobbingHint> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void initState() {
    super.initState();
    if (!BookMotion.none) _controller.repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = Curves.easeInOutSine.transform(_controller.value);
        return Transform.translate(
          offset: Offset(0, -8 * t),
          child: Opacity(opacity: 0.7 + 0.3 * t, child: child),
        );
      },
      child: Text(
        "Appuie n'importe où pour commencer",
        textAlign: TextAlign.center,
        style: BookText.body(size: 16, color: widget.color),
      ),
    );
  }
}
