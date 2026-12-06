import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/book_theme.dart';

/// Ce que Papy fait sur l'illustration.
enum PapyPose { wave, book, heart }

/// Papy, la mascotte de l'app : dessiné en code (pas d'image), il salue de la main
/// ou tient un livre. [color] est la couleur de son gilet.
class Papy extends StatefulWidget {
  const Papy({super.key, this.size = 170, this.color = BookColors.terracotta, this.pose = PapyPose.wave});

  final double size;
  final Color color;
  final PapyPose pose;

  @override
  State<Papy> createState() => _PapyState();
}

class _PapyState extends State<Papy> with SingleTickerProviderStateMixin {
  late final AnimationController _wave = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(Papy oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pose != widget.pose) _sync();
  }

  void _sync() {
    if (widget.pose == PapyPose.wave) {
      _wave.repeat();
    } else {
      _wave.stop();
    }
  }

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: 'Papy',
      image: true,
      child: AnimatedBuilder(
        animation: _wave,
        builder: (context, _) => CustomPaint(
          size: Size(widget.size, widget.size * 1.05),
          painter: _PapyPainter(color: widget.color, pose: widget.pose, wave: still ? 0 : math.sin(_wave.value * 2 * math.pi)),
        ),
      ),
    );
  }
}

class _PapyPainter extends CustomPainter {
  _PapyPainter({required this.color, required this.pose, required this.wave});

  final Color color;
  final PapyPose pose;
  final double wave;

  static const _skin = Color(0xFFF2C9A5);
  static const _skinShade = Color(0xFFE3AD87);
  static const _hair = Color(0xFFF7F4EE);
  static const _hairLine = Color(0xFFD8D0C4);
  static const _glasses = Color(0xFF5B463A);

  @override
  void paint(Canvas canvas, Size size) {
    // Dessin sur une grille de 200 x 210.
    final s = size.width / 200;
    canvas.save();
    canvas.scale(s);

    final fill = Paint()..isAntiAlias = true;
    final stroke = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // Ombre au sol.
    canvas.drawOval(const Rect.fromLTWH(45, 196, 110, 12), fill..color = BookColors.ink.withValues(alpha: 0.08));

    // Gilet.
    final body = Path()
      ..moveTo(38, 205)
      ..cubicTo(38, 168, 58, 148, 100, 148)
      ..cubicTo(142, 148, 162, 168, 162, 205)
      ..close();
    canvas.drawPath(body, fill..color = color);
    // Chemise en V et boutons.
    final shirt = Path()
      ..moveTo(84, 150)
      ..lineTo(100, 182)
      ..lineTo(116, 150)
      ..close();
    canvas.drawPath(shirt, fill..color = BookColors.paperLight);
    for (final y in [188.0, 198.0]) {
      canvas.drawCircle(Offset(100, y), 2.6, fill..color = BookColors.ink.withValues(alpha: 0.35));
    }

    // Bras qui salue (autour de l'épaule droite).
    if (pose == PapyPose.wave) {
      canvas.save();
      canvas.translate(150, 172);
      canvas.rotate(wave * 0.22);
      canvas.drawLine(Offset.zero, const Offset(22, -46), stroke
        ..color = color
        ..strokeWidth = 17);
      canvas.drawCircle(const Offset(25, -56), 11, fill..color = _skin);
      canvas.restore();
    }

    // Oreilles.
    for (final x in [53.0, 147.0]) {
      canvas.drawCircle(Offset(x, 100), 10, fill..color = _skin);
      canvas.drawCircle(Offset(x, 100), 5, fill..color = _skinShade);
    }

    // Tête.
    canvas.drawCircle(const Offset(100, 94), 48, fill..color = _skin);

    // Cheveux blancs sur les côtés (le dessus est chauve).
    for (final dx in [-1.0, 1.0]) {
      final tuft = Path()
        ..moveTo(100 + dx * 34, 62)
        ..cubicTo(100 + dx * 58, 64, 100 + dx * 60, 86, 100 + dx * 52, 104)
        ..cubicTo(100 + dx * 46, 96, 100 + dx * 44, 82, 100 + dx * 38, 78)
        ..close();
      canvas.drawPath(tuft, fill..color = _hair);
      canvas.drawPath(tuft, stroke
        ..color = _hairLine
        ..strokeWidth = 1.2);
    }
    // Reflet sur le crâne.
    canvas.drawOval(const Rect.fromLTWH(80, 52, 22, 9), fill..color = Colors.white.withValues(alpha: 0.35));

    // Sourcils broussailleux.
    for (final dx in [-1.0, 1.0]) {
      canvas.drawLine(Offset(100 + dx * 9, 78), Offset(100 + dx * 26, 75), stroke
        ..color = _hair
        ..strokeWidth = 5);
    }

    // Lunettes.
    stroke
      ..color = _glasses
      ..strokeWidth = 2.6;
    canvas.drawCircle(const Offset(82, 93), 12.5, fill..color = Colors.white.withValues(alpha: 0.35));
    canvas.drawCircle(const Offset(118, 93), 12.5, fill..color = Colors.white.withValues(alpha: 0.35));
    canvas.drawCircle(const Offset(82, 93), 12.5, stroke);
    canvas.drawCircle(const Offset(118, 93), 12.5, stroke);
    canvas.drawLine(const Offset(94.5, 92), const Offset(105.5, 92), stroke);

    // Yeux rieurs.
    stroke.strokeWidth = 2.4;
    for (final x in [82.0, 118.0]) {
      canvas.drawArc(Rect.fromCenter(center: Offset(x, 95), width: 10, height: 8), math.pi, math.pi, false, stroke);
    }

    // Joues.
    for (final x in [70.0, 130.0]) {
      canvas.drawCircle(Offset(x, 112), 7, fill..color = BookColors.rose.withValues(alpha: 0.35));
    }

    // Nez.
    canvas.drawOval(const Rect.fromLTWH(93, 100, 14, 12), fill..color = _skinShade);

    // Sourire puis moustache par-dessus.
    canvas.drawArc(const Rect.fromLTWH(88, 112, 24, 16), 0.15 * math.pi, 0.7 * math.pi, false, stroke
      ..color = BookColors.leatherDark
      ..strokeWidth = 2.4);
    final moustache = Path()
      ..moveTo(100, 112)
      ..cubicTo(90, 108, 76, 112, 74, 122)
      ..cubicTo(84, 118, 92, 122, 100, 118)
      ..cubicTo(108, 122, 116, 118, 126, 122)
      ..cubicTo(124, 112, 110, 108, 100, 112)
      ..close();
    canvas.drawPath(moustache, fill..color = _hair);
    canvas.drawPath(moustache, stroke
      ..color = _hairLine
      ..strokeWidth = 1.2);

    // Accessoire tenu devant lui.
    if (pose == PapyPose.book) {
      final book = RRect.fromRectAndRadius(const Rect.fromLTWH(66, 160, 68, 44), const Radius.circular(4));
      canvas.drawRRect(book, fill..color = BookColors.leather);
      canvas.drawRect(const Rect.fromLTWH(70, 163, 60, 38), fill..color = BookColors.paperLight);
      canvas.drawLine(const Offset(100, 163), const Offset(100, 201), stroke
        ..color = BookColors.leatherDark
        ..strokeWidth = 2);
      stroke
        ..color = BookColors.inkFaint
        ..strokeWidth = 1.4;
      for (var i = 0; i < 4; i++) {
        final y = 171.0 + i * 7;
        canvas.drawLine(Offset(75, y), Offset(95, y), stroke);
        canvas.drawLine(Offset(105, y), Offset(125, y), stroke);
      }
      for (final x in [60.0, 140.0]) {
        canvas.drawCircle(Offset(x, 182), 10, fill..color = _skin);
      }
    } else if (pose == PapyPose.heart) {
      final heart = Path()
        ..moveTo(100, 200)
        ..cubicTo(70, 182, 72, 160, 88, 160)
        ..cubicTo(95, 160, 99, 165, 100, 170)
        ..cubicTo(101, 165, 105, 160, 112, 160)
        ..cubicTo(128, 160, 130, 182, 100, 200)
        ..close();
      canvas.drawPath(heart, fill..color = BookColors.seal);
      for (final x in [76.0, 124.0]) {
        canvas.drawCircle(Offset(x, 182), 10, fill..color = _skin);
      }
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(_PapyPainter old) => old.wave != wave || old.color != color || old.pose != pose;
}

/// Bulle de dialogue avec une petite pointe vers le haut (vers Papy).
class PapyBubble extends StatelessWidget {
  const PapyBubble({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        CustomPaint(size: const Size(26, 13), painter: _TailPainter()),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
          decoration: BoxDecoration(
            color: BookColors.paperLight,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: BookColors.paperEdge, width: 1.4),
            boxShadow: [BoxShadow(color: BookColors.ink.withValues(alpha: 0.06), blurRadius: 10, offset: const Offset(0, 3))],
          ),
          child: child,
        ),
      ],
    );
  }
}

class _TailPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, size.height + 1.5)
      ..lineTo(size.width / 2, 0)
      ..lineTo(size.width, size.height + 1.5);
    canvas.drawPath(path, Paint()..color = BookColors.paperLight);
    canvas.drawPath(
      path,
      Paint()
        ..color = BookColors.paperEdge
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
  }

  @override
  bool shouldRepaint(_TailPainter oldDelegate) => false;
}
