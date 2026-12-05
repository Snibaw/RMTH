import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/book_theme.dart';

/// Pluie de petits confettis de papier, jouée une fois.
class PaperConfetti extends StatefulWidget {
  const PaperConfetti({super.key, this.onDone});

  final VoidCallback? onDone;

  @override
  State<PaperConfetti> createState() => _PaperConfettiState();
}

class _PaperConfettiState extends State<PaperConfetti> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onDone?.call();
    })
    ..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!BookMotion.full) return const SizedBox.shrink();
    return IgnorePointer(
      child: CustomPaint(painter: _ConfettiPainter(_controller), size: Size.infinite),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.animation) : super(repaint: animation);

  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(11);
    final t = animation.value;
    final paint = Paint();
    for (var i = 0; i < 70; i++) {
      final x0 = random.nextDouble() * size.width;
      final delay = random.nextDouble() * 0.35;
      final speed = 0.6 + random.nextDouble() * 0.6;
      final local = ((t - delay) / (1 - delay)).clamp(0.0, 1.0);
      if (local <= 0) continue;
      final y = -20 + local * speed * (size.height + 40);
      final sway = math.sin(local * 10 + i) * 18;
      final spin = local * 12 + i;
      paint.color = BookColors.chapterPalette[i % BookColors.chapterPalette.length].withValues(alpha: 1 - local * 0.6);
      canvas.save();
      canvas.translate(x0 + sway, y);
      canvas.rotate(spin);
      canvas.scale(1, math.cos(spin).abs() * 0.8 + 0.2);
      canvas.drawRect(const Rect.fromLTWH(-4, -2.5, 8, 5), paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter oldDelegate) => false;
}

/// Ruban doré qui se déroule en travers d'un titre (chapitre terminé).
class GoldenBanner extends StatelessWidget {
  const GoldenBanner({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: BookMotion.scaled(const Duration(milliseconds: 900)),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) => ClipRect(
        child: Align(alignment: Alignment.center, widthFactor: v, child: child),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 6),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFFD9B26F), Color(0xFFF1D79C), Color(0xFFD9B26F)]),
          borderRadius: BorderRadius.circular(3),
          boxShadow: [BoxShadow(color: BookColors.leatherDark.withValues(alpha: 0.2), blurRadius: 5, offset: const Offset(0, 2))],
        ),
        child: Text(text, style: BookText.label(size: 12.5, color: BookColors.leatherDark).copyWith(letterSpacing: 3)),
      ),
    );
  }
}
