import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/theme/book_theme.dart';

/// Fond de page : papier crème, grain léger, ombre de reliure à gauche et tranche des pages à droite.
class PaperBackground extends StatelessWidget {
  const PaperBackground({super.key, required this.child, this.tint});

  final Widget child;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    // Le papier ne bouge pas : il est peint une fois, à part de la page qui défile au-dessus
    // (sinon chaque image du défilement repeignait tout le grain).
    return CustomPaint(
      painter: _PaperPainter(tint),
      isComplex: true,
      child: RepaintBoundary(child: child),
    );
  }
}

class _PaperPainter extends CustomPainter {
  _PaperPainter(this.tint);

  /// Tuile de grain (déterministe pour ne pas scintiller), créée au premier dessin.
  static final ui.Image _grainTile = () {
    const side = 180.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final random = math.Random(42);
    final grain = Paint();
    for (var i = 0; i < 40; i++) {
      grain.color = (random.nextBool() ? BookColors.inkSoft : Colors.white)
          .withValues(alpha: 0.025 + random.nextDouble() * 0.035);
      canvas.drawCircle(Offset(random.nextDouble() * side, random.nextDouble() * side), 0.4 + random.nextDouble() * 0.8, grain);
    }
    return recorder.endRecording().toImageSync(side.toInt(), side.toInt());
  }();

  final Color? tint;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final base = tint == null ? BookColors.paper : Color.lerp(BookColors.paper, tint, 0.07)!;
    canvas.drawRect(rect, Paint()..color = base);

    // Vignettage doux vers les bords.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0.1, -0.2),
          radius: 1.25,
          colors: [Colors.transparent, BookColors.paperShade.withValues(alpha: 0.55)],
          stops: const [0.55, 1],
        ).createShader(rect),
    );

    // Grain du papier : une petite tuile dessinée une seule fois, répétée sur toute la page
    // (un seul dessin au lieu de centaines de points à chaque image).
    canvas.drawRect(
      rect,
      Paint()..shader = ImageShader(_grainTile, TileMode.repeated, TileMode.repeated, Matrix4.identity().storage),
    );

    // Ombre de la reliure.
    const spine = 22.0;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, spine, size.height),
      Paint()
        ..shader = LinearGradient(
          colors: [BookColors.leatherDark.withValues(alpha: 0.16), Colors.transparent],
        ).createShader(Rect.fromLTWH(0, 0, spine, size.height)),
    );

    // Tranche des pages à droite.
    final edge = Paint()
      ..color = BookColors.paperEdge.withValues(alpha: 0.7)
      ..strokeWidth = 0.7;
    for (var i = 1; i <= 3; i++) {
      final x = size.width - i * 2.5;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), edge);
    }
  }

  @override
  bool shouldRepaint(_PaperPainter oldDelegate) => oldDelegate.tint != tint;
}

/// Feuille plus claire posée sur la page (cartes, encadrés).
class PaperSheet extends StatelessWidget {
  const PaperSheet({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.onTap,
    this.accent,
    this.color = BookColors.paperLight,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? accent;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(4);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: radius,
        border: Border.all(color: BookColors.line),
        boxShadow: [
          BoxShadow(color: BookColors.leatherDark.withValues(alpha: 0.08), blurRadius: 10, offset: const Offset(0, 3)),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          splashColor: BookColors.paperShade.withValues(alpha: 0.6),
          highlightColor: BookColors.paperShade.withValues(alpha: 0.3),
          child: CustomPaint(
            painter: accent == null ? null : _MarginLinePainter(accent!),
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

/// Trait de marge vertical, comme sur un cahier, dans la couleur du chapitre.
class _MarginLinePainter extends CustomPainter {
  _MarginLinePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.75)
      ..strokeWidth = 1.2;
    canvas.drawLine(const Offset(8, 10), Offset(8, size.height - 10), paint);
    canvas.drawLine(const Offset(11, 10), Offset(11, size.height - 10), paint..strokeWidth = 0.6);
  }

  @override
  bool shouldRepaint(_MarginLinePainter oldDelegate) => oldDelegate.color != color;
}

/// Papier réglé (lignes horizontales + marge), aligné sur la hauteur de ligne du texte.
class RuledLinesPainter extends CustomPainter {
  RuledLinesPainter({required this.lineHeight, this.topOffset = 0, this.marginColor = BookColors.rose, this.marginX = 6});

  final double lineHeight;
  final double topOffset;
  final Color marginColor;
  final double marginX;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = BookColors.slate.withValues(alpha: 0.18)
      ..strokeWidth = 0.8;
    for (var y = topOffset + lineHeight * 0.86; y < size.height; y += lineHeight) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }
    canvas.drawLine(
      Offset(marginX, 0),
      Offset(marginX, size.height),
      Paint()
        ..color = marginColor.withValues(alpha: 0.45)
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(RuledLinesPainter oldDelegate) =>
      oldDelegate.lineHeight != lineHeight || oldDelegate.topOffset != topOffset || oldDelegate.marginColor != marginColor;
}
