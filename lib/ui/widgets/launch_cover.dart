import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/router/page_turn.dart' show CurlPainter, PageCurl;
import '../../core/services/book_feedback.dart';
import '../../core/theme/book_theme.dart';
import '../../state/providers.dart';
import '../../core/i18n/i18n.dart';

/// Ouverture du livre au lancement, en deux temps :
/// 1. le ruban noué autour du livre se défait (le nœud tourne, les deux brins glissent hors de l'écran) ;
/// 2. la première page (page de titre) se soulève et se courbe comme du papier, et un nuage
///    de poussière dorée s'échappe du livre, puis l'accueil apparaît dessous.
/// On touche n'importe où, ou on tire la page du doigt de droite à gauche.
class LaunchCover extends ConsumerStatefulWidget {
  const LaunchCover({super.key, required this.onOpened});

  final VoidCallback onOpened;

  @override
  ConsumerState<LaunchCover> createState() => _LaunchCoverState();
}

class _LaunchCoverState extends ConsumerState<LaunchCover> with SingleTickerProviderStateMixin {
  // Le ruban se défait, puis la première page se tourne seule, vivement (1,2 s environ).
  static const _total = Duration(milliseconds: 1500);

  // Les deux temps de l'animation, sur une échelle de 0 à 1.
  static const _ribbonEnd = 0.28;
  static const _coverStart = 0.22;
  static const _coverEnd = 1.0;

  static const _nameKey = 'cover_name';

  late final AnimationController _controller = AnimationController(vsync: this, duration: _total)
    ..addListener(_sounds)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) widget.onOpened();
    });

  bool _started = false;
  bool _coverSounded = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  static double _interval(double t, double a, double b) => ((t - a) / (b - a)).clamp(0.0, 1.0);

  /// Un bruit quand la première page se soulève.
  void _sounds() {
    final t = _controller.value;
    if (!_started && t > 0) {
      _started = true;
      BookFeedback.light();
    }
    if (!_coverSounded && t >= _coverStart) {
      _coverSounded = true;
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
    // Le doigt mène le ruban et la première page ; une fois lâchée, la suite se joue seule.
    final next = _controller.value - details.primaryDelta! / (width * 1.3);
    _controller.value = next.clamp(0.0, 0.7);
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
    // Le nom est gardé sur le téléphone : la page de titre l'affiche tout de suite,
    // sans attendre le serveur (et sans le voir changer sous les yeux).
    final prefs = ref.watch(sharedPrefsProvider);
    final me = ref.watch(sessionProvider).valueOrNull;
    final live = me == null || me.firstname.isEmpty ? '' : me.displayName;
    final saved = prefs.getString(_nameKey) ?? '';
    if (live.isNotEmpty && live != saved) prefs.setString(_nameKey, live);
    final name = saved.isNotEmpty ? saved : live;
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
                final dust = _interval(t, _coverStart + 0.05, 0.9);
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    // La première page se courbe comme du papier et découvre l'accueil.
                    _curling(size, open, cover),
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

/// La première page du livre : une page de titre en papier crème, avec un filet doré
/// et une étiquette au centre. Elle se tourne comme les autres feuilles, sans raideur.
class _Cover extends StatelessWidget {
  const _Cover({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [BookColors.paperLight, BookColors.paper, BookColors.paperShade],
          stops: [0, 0.6, 1],
        ),
        border: Border(left: BorderSide(color: BookColors.paperEdge, width: 2)),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Ombre douce de la reliure, à gauche.
          const Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 30,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [Color(0x1F6E5241), Color(0x006E5241)]),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(46, 30, 30, 30),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: BookColors.gold.withValues(alpha: 0.7), width: 1.2),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    const Spacer(flex: 3),
                    // Étiquette au centre, comme sur un album de famille.
                    Container(
                      // Grand écran : l'étiquette garde sa taille au lieu de s'étirer.
                      constraints: const BoxConstraints(maxWidth: 460),
                      margin: const EdgeInsets.symmetric(horizontal: 26),
                      padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFBF2),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: BookColors.goldLight, width: 1),
                        boxShadow: [
                          BoxShadow(color: BookColors.leatherDark.withValues(alpha: 0.14), blurRadius: 12, offset: const Offset(0, 5)),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            tr('Raconte Moi\nTon Histoire'),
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
                            name.isEmpty ? tr('Le livre de mes souvenirs') : tr('Les souvenirs de\n{0}', [name]),
                            textAlign: TextAlign.center,
                            style: BookText.hand(size: 27, color: BookColors.terracotta),
                          ),
                        ],
                      ),
                    ),
                    // L'invitation se pose au début du tiers bas de la page.
                    const Spacer(flex: 2),
                    const _BobbingHint(color: BookColors.inkSoft),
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
        tr('Appuie n\'importe où pour commencer'),
        textAlign: TextAlign.center,
        style: BookText.body(size: 16, color: widget.color),
      ),
    );
  }
}
