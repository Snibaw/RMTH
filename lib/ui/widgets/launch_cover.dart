import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/book_feedback.dart';
import '../../core/theme/book_theme.dart';
import '../../state/providers.dart';

/// Couverture du livre au lancement. Elle pivote sur sa reliure (à gauche) en s'ouvrant :
/// on touche n'importe où, ou on la tire du doigt de droite à gauche.
class LaunchCover extends ConsumerStatefulWidget {
  const LaunchCover({super.key, required this.onOpened});

  final VoidCallback onOpened;

  @override
  ConsumerState<LaunchCover> createState() => _LaunchCoverState();
}

class _LaunchCoverState extends ConsumerState<LaunchCover> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) widget.onOpened();
    });

  bool _played = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _feedback() {
    if (_played) return;
    _played = true;
    BookFeedback.play(BookSound.page);
    BookFeedback.light();
  }

  void _open({double velocity = 0}) {
    _feedback();
    if (BookMotion.none) {
      widget.onOpened();
      return;
    }
    final remaining = 1 - _controller.value;
    final base = BookMotion.scaled(const Duration(milliseconds: 1250)).inMilliseconds;
    final fast = velocity.abs() > 600;
    _controller.animateTo(
      1,
      duration: Duration(milliseconds: math.max(1, (base * remaining * (fast ? 0.6 : 1)).round())),
      curve: _controller.value == 0 ? Curves.easeInOutSine : Curves.easeOutCubic,
    );
  }

  void _dragUpdate(DragUpdateDetails details, double width) {
    if (BookMotion.none) return;
    _feedback();
    _controller.value = (_controller.value - details.primaryDelta! / (width * 0.8)).clamp(0.0, 1.0);
  }

  void _dragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (BookMotion.none || velocity < -250 || _controller.value > 0.3) {
      _open(velocity: velocity);
    } else {
      // Pas assez tirée : la couverture retombe doucement.
      _controller.animateTo(0, duration: const Duration(milliseconds: 420), curve: Curves.easeOutBack);
      _played = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(sessionProvider).valueOrNull;
    final name = me == null ? '' : (me.firstname.isNotEmpty ? me.displayName : '');
    return Positioned.fill(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _open(),
            onHorizontalDragUpdate: (d) => _dragUpdate(d, width),
            onHorizontalDragEnd: _dragEnd,
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, child) {
                final t = _controller.value;
                final angle = t * math.pi * 0.5;
                // Ombre portée par la couverture sur la première page, qui s'efface en l'ouvrant.
                final shade = (1 - t) * 0.35;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    IgnorePointer(child: ColoredBox(color: BookColors.leatherDark.withValues(alpha: shade))),
                    Transform(
                      alignment: Alignment.centerLeft,
                      transform: Matrix4.identity()
                        // Perspective douce, proportionnelle à la largeur : la couverture pivote sur
                        // sa reliure et s'éloigne vers la gauche sans se déformer.
                        ..setEntry(3, 2, 0.5 / width)
                        ..rotateY(angle),
                      child: Opacity(
                        opacity: t < 0.82 ? 1 : (1 - (t - 0.82) / 0.18).clamp(0.0, 1.0),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            child!,
                            // La lumière glisse sur la toile quand la couverture pivote.
                            IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      Colors.white.withValues(alpha: 0.10 * math.sin(angle)),
                                      Colors.black.withValues(alpha: 0.28 * math.sin(angle)),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
              // Hors de l'appli (posée par-dessus), il faut un Material pour un texte sans soulignement.
              child: Material(type: MaterialType.transparency, child: _Cover(name: name)),
            ),
          );
        },
      ),
    );
  }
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
                            'Raconte-moi\nton histoire',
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
