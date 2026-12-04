import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';

/// Filet typographique avec losange central, et un intitulé facultatif.
class OrnamentDivider extends StatelessWidget {
  const OrnamentDivider({super.key, this.label, this.padding = const EdgeInsets.symmetric(vertical: 18)});

  final String? label;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final line = Expanded(child: Container(height: 0.8, color: BookColors.paperEdge));
    return Padding(
      padding: padding,
      child: Row(
        children: [
          line,
          const _Diamond(),
          if (label != null) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(label!, style: BookText.caption(size: 14.5)),
            ),
            const _Diamond(),
          ],
          line,
        ],
      ),
    );
  }
}

class _Diamond extends StatelessWidget {
  const _Diamond();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Transform.rotate(
        angle: math.pi / 4,
        child: Container(width: 5, height: 5, color: BookColors.gold),
      ),
    );
  }
}

/// « — 12 — » en bas de page.
class PageFooter extends StatelessWidget {
  const PageFooter(this.page, {super.key});

  final int page;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 28, bottom: 8),
      child: Center(child: Text('—  $page  —', style: BookText.caption(size: 14, color: BookColors.inkFaint))),
    );
  }
}

/// « CHAPITRE IV »
class ChapterLabel extends StatelessWidget {
  const ChapterLabel(this.number, {super.key, this.suffix, this.color = BookColors.gold});

  final int number;
  final String? suffix;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final text = 'CHAPITRE ${toRoman(number)}${suffix == null ? '' : '  ·  $suffix'}';
    return Text(text, style: BookText.label(color: color));
  }
}

/// Fil de progression fin avec une perle au bout.
class ProgressThread extends StatelessWidget {
  const ProgressThread({super.key, required this.value, required this.color, this.height = 3});

  final double value;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final v = value.clamp(0.0, 1.0);
    return SizedBox(
      height: height + 6,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth * v;
          final bead = height + 6;
          final maxLeft = math.max(0.0, constraints.maxWidth - bead);
          return Stack(
            alignment: Alignment.centerLeft,
            children: [
              Container(
                height: height,
                decoration: BoxDecoration(
                  color: BookColors.paperShade,
                  borderRadius: BorderRadius.circular(height),
                ),
              ),
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: width),
                duration: const Duration(milliseconds: 700),
                curve: Curves.easeOutCubic,
                builder: (context, w, _) => Container(
                  width: w,
                  height: height,
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(height)),
                ),
              ),
              if (v > 0)
                Positioned(
                  left: (width - bead / 2).clamp(0.0, maxLeft),
                  child: Container(
                    width: bead,
                    height: bead,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(color: BookColors.paperLight, width: 1.5),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Sceau de cire : marque les pages déjà écrites par le lecteur.
class WaxSeal extends StatelessWidget {
  const WaxSeal({super.key, this.size = 30, this.color = BookColors.seal, this.child});

  final double size;
  final Color color;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _WaxSealPainter(color),
        child: Center(
          child: child ?? Icon(Icons.check_rounded, size: size * 0.5, color: BookColors.paperLight.withValues(alpha: 0.9)),
        ),
      ),
    );
  }
}

class _WaxSealPainter extends CustomPainter {
  _WaxSealPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2;
    final path = Path();
    const bumps = 14;
    for (var i = 0; i <= 72; i++) {
      final angle = i / 72 * 2 * math.pi;
      final wobble = 1 + 0.06 * math.sin(angle * bumps) + 0.025 * math.sin(angle * 5 + 1);
      final point = center + Offset(math.cos(angle), math.sin(angle)) * radius * 0.94 * wobble;
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    path.close();

    canvas.drawShadow(path, Colors.black, 2, false);
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawPath(
      path,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.4),
          colors: [Color.lerp(color, Colors.white, 0.25)!, color, Color.lerp(color, Colors.black, 0.3)!],
          stops: const [0, 0.55, 1],
        ).createShader(rect),
    );
    canvas.drawCircle(
      center,
      radius * 0.62,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.black.withValues(alpha: 0.18),
    );
  }

  @override
  bool shouldRepaint(_WaxSealPainter oldDelegate) => oldDelegate.color != color;
}

/// Morceau de ruban adhésif, pour les notes « collées » dans le livre.
class TapeStrip extends StatelessWidget {
  const TapeStrip({super.key, this.angle = -0.06, this.width = 86});

  final double angle;
  final double width;

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: angle,
      child: Container(
        width: width,
        height: 22,
        decoration: BoxDecoration(
          color: const Color(0xFFE9DDB8).withValues(alpha: 0.75),
          border: Border.symmetric(
            vertical: BorderSide(color: BookColors.paperEdge.withValues(alpha: 0.5)),
          ),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 2)],
        ),
      ),
    );
  }
}

/// Lettrine : la première lettre occupe la hauteur de deux lignes.
class DropCapText extends StatelessWidget {
  const DropCapText(
    this.text, {
    super.key,
    required this.style,
    this.capColor = BookColors.seal,
    this.lines = 2,
  });

  final String text;
  final TextStyle style;
  final Color capColor;
  final int lines;

  @override
  Widget build(BuildContext context) {
    final content = text.trim();
    if (content.length < 60) return Text(content, style: style);

    return LayoutBuilder(
      builder: (context, constraints) {
        final scaler = MediaQuery.textScalerOf(context);
        final lineHeight = scaler.scale(style.fontSize ?? 16) * (style.height ?? 1.4);
        final cap = String.fromCharCode(content.runes.first);
        final rest = content.substring(cap.length);
        final capStyle = BookText.dropCap(color: capColor).copyWith(fontSize: lineHeight * lines * 0.98);

        final capPainter = TextPainter(
          text: TextSpan(text: cap, style: capStyle),
          textDirection: TextDirection.ltr,
          textScaler: TextScaler.noScaling,
        )..layout();
        final capWidth = capPainter.width + 8;
        capPainter.dispose();

        final sideWidth = constraints.maxWidth - capWidth;
        final restPainter = TextPainter(
          text: TextSpan(text: rest, style: style),
          textDirection: TextDirection.ltr,
          textScaler: scaler,
        )..layout(maxWidth: sideWidth);
        final metrics = restPainter.computeLineMetrics();

        String head = rest;
        String tail = '';
        if (metrics.length > lines) {
          final y = metrics.take(lines).fold<double>(0, (sum, m) => sum + m.height) - metrics[lines - 1].height / 2;
          final position = restPainter.getPositionForOffset(Offset(1, y));
          final split = restPainter.getLineBoundary(position).end;
          head = rest.substring(0, split);
          tail = rest.substring(split).trimLeft();
        }
        restPainter.dispose();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: capWidth,
                  height: lineHeight * lines,
                  child: Text(cap, style: capStyle, textScaler: TextScaler.noScaling),
                ),
                Expanded(child: Text(head, style: style)),
              ],
            ),
            if (tail.isNotEmpty) Text(tail, style: style),
          ],
        );
      },
    );
  }
}

/// Ligne de sommaire : « Enfance ............ 6/30 ».
class LeaderLine extends StatelessWidget {
  const LeaderLine({
    super.key,
    required this.title,
    required this.titleStyle,
    required this.trailing,
    required this.trailingStyle,
  });

  final String title;
  final TextStyle titleStyle;
  final String trailing;
  final TextStyle trailingStyle;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final scaler = MediaQuery.textScalerOf(context);
        double measure(String text, TextStyle style) {
          final painter = TextPainter(
            text: TextSpan(text: text, style: style),
            textDirection: TextDirection.ltr,
            textScaler: scaler,
            maxLines: 1,
          )..layout();
          final width = painter.width;
          painter.dispose();
          return width;
        }

        final available = constraints.maxWidth - measure(trailing, trailingStyle) - 24;
        final titleWidth = math.max(0.0, math.min(measure(title, titleStyle) + 1, available));
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            SizedBox(
              width: titleWidth,
              child: Text(title, style: titleStyle, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 0, 6, 7),
                child: CustomPaint(size: const Size.fromHeight(2), painter: _DotsPainter()),
              ),
            ),
            Text(trailing, style: trailingStyle, maxLines: 1),
          ],
        );
      },
    );
  }
}

class _DotsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = BookColors.inkFaint.withValues(alpha: 0.8);
    for (var x = 1.0; x < size.width; x += 6) {
      canvas.drawCircle(Offset(x, size.height / 2), 0.9, paint);
    }
  }

  @override
  bool shouldRepaint(_DotsPainter oldDelegate) => false;
}
