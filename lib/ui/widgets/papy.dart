import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../core/services/book_feedback.dart';
import '../../core/theme/book_theme.dart';

/// Humeur du papy : [happy] son sourire habituel, [proud] fier (yeux plissés, grand sourire),
/// [moved] ému (sourcils relevés, une petite larme), [curious] curieux (un sourcil levé, bouche en « o »).
enum PapyMood { happy, proud, moved, curious }

/// Papy, le guide de l'app : un grand-père dessiné, qui respire, cligne des yeux
/// et remue la moustache quand il parle.
class Papy extends StatefulWidget {
  const Papy({super.key, this.size = 160, this.talking = false, this.mood = PapyMood.happy});

  final double size;
  final PapyMood mood;

  /// Bouche qui s'ouvre et se ferme, pendant qu'il raconte.
  final bool talking;

  @override
  State<Papy> createState() => _PapyState();
}

class _PapyState extends State<Papy> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _elapsed = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((d) => setState(() => _elapsed = d));
    if (!BookMotion.none) _ticker.start();
    if (widget.talking) BookFeedback.papyStarts();
  }

  @override
  void didUpdateWidget(Papy old) {
    super.didUpdateWidget(old);
    if (widget.talking && !old.talking) BookFeedback.papyStarts();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  int _lastSyllable = -1;

  /// Une petite syllabe chaque fois que la bouche s'ouvre (un cycle de cos(17 t)), sauf quand
  /// elle s'ouvre à peine : ça laisse de petits silences, comme une vraie phrase.
  void _speak(double t) {
    if (!widget.talking || BookMotion.none) {
      _lastSyllable = -1;
      return;
    }
    final cycle = (t * 17 / (2 * math.pi)).floor();
    if (cycle == _lastSyllable) return;
    _lastSyllable = cycle;
    if (math.sin(t * 5.3).abs() > 0.35) BookFeedback.papySyllable();
  }

  @override
  Widget build(BuildContext context) {
    final t = _elapsed.inMicroseconds / 1e6;
    // Clignement : un battement de cils toutes les ~3,7 s (double de temps en temps).
    final cycle = t % 3.7;
    final blink = cycle < 0.13 || ((t ~/ 3.7) % 3 == 1 && cycle > 0.26 && cycle < 0.39);
    final mouth = widget.talking && !BookMotion.none ? (0.5 - 0.5 * math.cos(t * 17)) * (0.6 + 0.4 * math.sin(t * 5.3).abs()) : 0.0;
    _speak(t);
    final breath = BookMotion.full ? math.sin(t * 1.7) : 0.0;
    final tilt = BookMotion.full ? math.sin(t * 0.9) * (widget.talking ? 0.045 : 0.02) : 0.0;
    return SizedBox(
      width: widget.size,
      height: widget.size * 1.1,
      child: CustomPaint(
        painter: _PapyPainter(
          blink: blink,
          mouth: mouth,
          breath: breath,
          // Fier : le menton un peu relevé.
          tilt: tilt + (widget.mood == PapyMood.proud ? -0.05 : 0),
          mood: widget.mood,
        ),
      ),
    );
  }
}

class _PapyPainter extends CustomPainter {
  _PapyPainter({required this.blink, required this.mouth, required this.breath, required this.tilt, this.mood = PapyMood.happy});

  final PapyMood mood;

  final bool blink;
  final double mouth;
  final double breath;
  final double tilt;

  static const _skin = Color(0xFFF1C7A5);
  static const _skinShade = Color(0xFFE2A985);
  static const _hair = Color(0xFFF7F4EF);
  static const _hairShade = Color(0xFFD9D3CB);
  static const _cardigan = Color(0xFF8DAE85);
  static const _cardiganDark = Color(0xFF6F9068);
  static const _shirt = Color(0xFFFBF7EE);
  static const _line = Color(0xFF5B4436);

  @override
  void paint(Canvas canvas, Size size) {
    // Dessin dans une boîte de 200 × 220.
    canvas.save();
    canvas.scale(size.width / 200, size.height / 220);

    final fill = Paint()..isAntiAlias = true;
    final stroke = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Ombre au sol.
    fill.color = BookColors.ink.withValues(alpha: 0.08);
    canvas.drawOval(const Rect.fromLTWH(30, 208, 140, 12), fill);

    // ---- Buste : gilet, chemise, boutons (respire doucement). ----
    canvas.save();
    canvas.translate(0, -breath * 1.2);
    final body = Path()
      ..moveTo(22, 220)
      ..cubicTo(22, 182, 46, 162, 100, 160)
      ..cubicTo(154, 162, 178, 182, 178, 220)
      ..close();
    fill.color = _cardigan;
    canvas.drawPath(body, fill);
    // Col de chemise en V.
    final shirt = Path()
      ..moveTo(78, 162)
      ..lineTo(100, 200)
      ..lineTo(122, 162)
      ..close();
    fill.color = _shirt;
    canvas.drawPath(shirt, fill);
    // Pointes du col.
    fill.color = Colors.white;
    canvas.drawPath(Path()..moveTo(80, 160)..lineTo(100, 178)..lineTo(88, 184)..close(), fill);
    canvas.drawPath(Path()..moveTo(120, 160)..lineTo(100, 178)..lineTo(112, 184)..close(), fill);
    // Bords du gilet.
    stroke
      ..color = _cardiganDark
      ..strokeWidth = 3;
    canvas.drawLine(const Offset(84, 170), const Offset(100, 220), stroke);
    canvas.drawLine(const Offset(116, 170), const Offset(100, 220), stroke);
    // Boutons.
    fill.color = BookColors.goldLight;
    canvas.drawCircle(const Offset(108, 202), 3.2, fill);
    canvas.drawCircle(const Offset(105, 214), 3.2, fill);
    // Poche avec un crayon.
    stroke
      ..color = _cardiganDark
      ..strokeWidth = 2;
    canvas.drawRRect(RRect.fromLTRBR(132, 192, 158, 210, const Radius.circular(3)), stroke);
    fill.color = BookColors.ochre;
    canvas.drawRRect(RRect.fromLTRBR(140, 180, 145, 194, const Radius.circular(1.5)), fill);
    fill.color = BookColors.seal;
    canvas.drawRRect(RRect.fromLTRBR(140, 178, 145, 182, const Radius.circular(1.5)), fill);
    canvas.restore();

    // ---- Tête (penche un peu). ----
    canvas.save();
    canvas.translate(100, 150);
    canvas.rotate(tilt);
    canvas.translate(-100, -150 - breath * 0.6);

    // Cou.
    fill.color = _skinShade;
    canvas.drawRRect(RRect.fromLTRBR(84, 132, 116, 166, const Radius.circular(10)), fill);

    // Oreilles.
    fill.color = _skin;
    canvas.drawOval(const Rect.fromLTWH(36, 82, 22, 32), fill);
    canvas.drawOval(const Rect.fromLTWH(142, 82, 22, 32), fill);
    stroke
      ..color = _skinShade
      ..strokeWidth = 2.2;
    canvas.drawArc(const Rect.fromLTWH(41, 88, 12, 20), 1.6, 3, false, stroke);
    canvas.drawArc(const Rect.fromLTWH(147, 88, 12, 20), -1.4, 3, false, stroke);

    // Visage.
    const face = Rect.fromLTWH(46, 34, 108, 116);
    fill.color = _skin;
    canvas.drawOval(face, fill);
    // Léger ombré sous le menton.
    fill.color = _skinShade.withValues(alpha: 0.35);
    canvas.drawArc(face.deflate(2), 0.35, math.pi - 0.7, false, fill);
    fill.color = _skin;
    canvas.drawOval(const Rect.fromLTWH(50, 34, 100, 108), fill);

    // Crâne dégarni qui brille.
    fill.color = Colors.white.withValues(alpha: 0.55);
    canvas.drawOval(const Rect.fromLTWH(78, 42, 22, 10), fill);

    // Rides du front.
    stroke
      ..color = _skinShade
      ..strokeWidth = 1.8;
    canvas.drawArc(const Rect.fromLTWH(78, 58, 44, 14), math.pi + 0.5, math.pi - 1.0, false, stroke);
    canvas.drawArc(const Rect.fromLTWH(84, 64, 32, 10), math.pi + 0.55, math.pi - 1.1, false, stroke);

    // Cheveux blancs en nuages sur les côtés.
    void tuft(List<(double, double, double)> puffs) {
      fill.color = _hairShade;
      for (final (x, y, r) in puffs) {
        canvas.drawCircle(Offset(x + 1, y + 1.5), r, fill);
      }
      fill.color = _hair;
      for (final (x, y, r) in puffs) {
        canvas.drawCircle(Offset(x, y), r, fill);
      }
    }

    tuft(const [(50, 62, 11), (42, 74, 12), (44, 88, 10), (56, 54, 9), (40, 98, 7)]);
    tuft(const [(150, 62, 11), (158, 74, 12), (156, 88, 10), (144, 54, 9), (160, 98, 7)]);

    // Sourcils broussailleux (curieux : le gauche se lève ; ému : relevés vers le milieu).
    final browLeftLift = mood == PapyMood.curious ? -10.0 : (mood == PapyMood.moved ? -3.0 : 0.0);
    final browRightLift = mood == PapyMood.moved ? -3.0 : 0.0;
    final browTiltL = mood == PapyMood.moved ? -0.4 : 0.0;
    final browTiltR = mood == PapyMood.moved ? 0.4 : 0.0;
    void brow(double x, double lift, double angle, double dy) {
      canvas.save();
      canvas.translate(x + 14, 77 + lift + dy);
      canvas.rotate(angle);
      canvas.drawArc(const Rect.fromLTWH(-14, -7, 28, 14), math.pi + 0.3, math.pi - 0.6, false, stroke);
      canvas.restore();
    }

    stroke
      ..color = _hairShade
      ..strokeWidth = 7;
    brow(64, browLeftLift, browTiltL, 0);
    brow(108, browRightLift, browTiltR, 0);
    stroke
      ..color = _hair
      ..strokeWidth = 5;
    brow(64, browLeftLift, browTiltL, -1);
    brow(108, browRightLift, browTiltR, -1);

    // Joues roses.
    fill.color = BookColors.rose.withValues(alpha: mood == PapyMood.proud ? 0.55 : 0.38);
    canvas.drawOval(const Rect.fromLTWH(58, 104, 22, 14), fill);
    canvas.drawOval(const Rect.fromLTWH(120, 104, 22, 14), fill);

    // Yeux rieurs (ou fermés quand il cligne).
    const eyeL = Offset(78, 94);
    const eyeR = Offset(122, 94);
    if (mood == PapyMood.proud) {
      // Fier : les yeux plissés de bonheur, en petits arcs vers le haut.
      stroke
        ..color = _line
        ..strokeWidth = 2.8;
      for (final c in [eyeL, eyeR]) {
        canvas.drawArc(Rect.fromCenter(center: c + const Offset(0, 3), width: 14, height: 10), math.pi + 0.25, math.pi - 0.5, false, stroke);
      }
    } else if (blink) {
      stroke
        ..color = _line
        ..strokeWidth = 2.6;
      for (final c in [eyeL, eyeR]) {
        canvas.drawArc(Rect.fromCenter(center: c, width: 14, height: 8), 0.2, math.pi - 0.4, false, stroke);
      }
    } else {
      final big = mood == PapyMood.curious || mood == PapyMood.moved;
      fill.color = _line;
      for (final c in [eyeL, eyeR]) {
        canvas.drawOval(Rect.fromCenter(center: c, width: big ? 11 : 9, height: big ? 13 : 11), fill);
      }
      fill.color = Colors.white;
      for (final c in [eyeL, eyeR]) {
        canvas.drawCircle(c + const Offset(2, -2.5), mood == PapyMood.moved ? 2.8 : 2, fill);
        if (mood == PapyMood.moved) canvas.drawCircle(c + const Offset(-2, 2.5), 1.2, fill);
      }
    }
    // Pattes d'oie.
    stroke
      ..color = _skinShade
      ..strokeWidth = 1.6;
    canvas.drawLine(const Offset(58, 92), const Offset(53, 89), stroke);
    canvas.drawLine(const Offset(58, 97), const Offset(53, 98), stroke);
    canvas.drawLine(const Offset(142, 92), const Offset(147, 89), stroke);
    canvas.drawLine(const Offset(142, 97), const Offset(147, 98), stroke);

    // Lunettes rondes dorées.
    fill.color = Colors.white.withValues(alpha: 0.18);
    canvas.drawCircle(eyeL, 15, fill);
    canvas.drawCircle(eyeR, 15, fill);
    stroke
      ..color = BookColors.leather
      ..strokeWidth = 3;
    canvas.drawCircle(eyeL, 15, stroke);
    canvas.drawCircle(eyeR, 15, stroke);
    canvas.drawArc(const Rect.fromLTWH(92, 88, 16, 10), math.pi + 0.3, math.pi - 0.6, false, stroke);
    canvas.drawLine(const Offset(63, 91), const Offset(52, 87), stroke);
    canvas.drawLine(const Offset(137, 91), const Offset(148, 87), stroke);
    // Reflet sur les verres.
    stroke
      ..color = Colors.white.withValues(alpha: 0.7)
      ..strokeWidth = 2;
    canvas.drawArc(Rect.fromCircle(center: eyeL, radius: 11), math.pi + 0.5, 0.8, false, stroke);
    canvas.drawArc(Rect.fromCircle(center: eyeR, radius: 11), math.pi + 0.5, 0.8, false, stroke);

    // Ému : une petite larme qui coule sur la joue, sous le verre droit.
    if (mood == PapyMood.moved) {
      const top = Offset(136, 106);
      final tear = Path()
        ..moveTo(top.dx, top.dy)
        ..quadraticBezierTo(top.dx - 6, top.dy + 10, top.dx, top.dy + 13)
        ..quadraticBezierTo(top.dx + 6, top.dy + 10, top.dx, top.dy)
        ..close();
      fill.color = const Color(0xFF7FB2D9);
      canvas.drawPath(tear, fill);
      fill.color = Colors.white.withValues(alpha: 0.85);
      canvas.drawCircle(top + const Offset(-1.5, 8), 1.4, fill);
    }

    // Bouche : un sourire au repos, qui s'ouvre quand il parle.
    const mouthCenter = Offset(100, 128);
    final open = mouth.clamp(0.0, 1.0);
    if (open > 0.05) {
      fill.color = const Color(0xFF8A4B45);
      canvas.drawOval(Rect.fromCenter(center: mouthCenter + Offset(0, 1 + open * 2), width: 20 - open * 3, height: 4 + open * 12), fill);
      fill.color = BookColors.rose;
      canvas.drawOval(Rect.fromCenter(center: mouthCenter + Offset(0, 3 + open * 6), width: 11, height: 2 + open * 4), fill);
    } else if (mood == PapyMood.curious) {
      // Curieux : une petite bouche ronde, « oh ? ».
      fill.color = const Color(0xFF8A4B45);
      canvas.drawOval(Rect.fromCenter(center: mouthCenter + const Offset(0, 2), width: 8, height: 9), fill);
    } else {
      stroke
        ..color = const Color(0xFF8A4B45)
        ..strokeWidth = 2.6;
      final wide = mood == PapyMood.proud ? 30.0 : (mood == PapyMood.moved ? 16.0 : 22.0);
      final deep = mood == PapyMood.proud ? 14.0 : 10.0;
      canvas.drawArc(Rect.fromCenter(center: mouthCenter, width: wide, height: deep), 0.3, math.pi - 0.6, false, stroke);
    }

    // Moustache blanche en deux grosses mèches, qui se soulève un peu quand il parle.
    final lift = -open * 2.5;
    final stache = Path()
      ..moveTo(100, 116 + lift)
      ..cubicTo(92, 110 + lift, 76, 110 + lift, 70, 120 + lift)
      ..cubicTo(66, 126 + lift, 70, 130 + lift, 74, 127 + lift)
      ..cubicTo(82, 124 + lift, 92, 126 + lift, 100, 122 + lift)
      ..cubicTo(108, 126 + lift, 118, 124 + lift, 126, 127 + lift)
      ..cubicTo(130, 130 + lift, 134, 126 + lift, 130, 120 + lift)
      ..cubicTo(124, 110 + lift, 108, 110 + lift, 100, 116 + lift)
      ..close();
    fill.color = _hairShade;
    canvas.drawPath(stache.shift(const Offset(0, 1.5)), fill);
    fill.color = _hair;
    canvas.drawPath(stache, fill);

    // Nez rond.
    fill.color = _skinShade;
    canvas.drawOval(const Rect.fromLTWH(89, 98, 22, 18), fill);
    fill.color = Colors.white.withValues(alpha: 0.4);
    canvas.drawOval(const Rect.fromLTWH(95, 101, 7, 5), fill);

    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PapyPainter old) =>
      old.blink != blink || old.mouth != mouth || old.breath != breath || old.tilt != tilt || old.mood != mood;
}

/// Papy qui raconte : une bulle dont le texte s'écrit comme s'il parlait.
/// Un toucher sur la bulle affiche tout le texte d'un coup.
class PapySays extends StatefulWidget {
  const PapySays({
    super.key,
    required this.text,
    this.active = true,
    this.papySize = 150,
    this.textStyle,
    this.accent,
  });

  final String text;

  /// Le texte ne commence à s'écrire que quand la page est à l'écran.
  final bool active;
  final double papySize;
  final TextStyle? textStyle;

  /// Petite pastille de couleur au bord de la bulle.
  final Widget? accent;

  @override
  State<PapySays> createState() => _PapySaysState();
}

class _PapySaysState extends State<PapySays> with SingleTickerProviderStateMixin {
  static const _charsPerSecond = 48.0;
  late final Ticker _ticker;
  int _shown = 0;

  bool get _done => _shown >= widget.text.length;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    if (BookMotion.none) {
      _shown = widget.text.length;
    } else if (widget.active) {
      _ticker.start();
    }
  }

  @override
  void didUpdateWidget(PapySays old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) {
      _ticker.stop();
      _shown = BookMotion.none ? widget.text.length : 0;
    }
    if (widget.active && !_done && !_ticker.isActive) _ticker.start();
  }

  void _tick(Duration d) {
    final n = math.min(widget.text.length, (d.inMicroseconds / 1e6 * _charsPerSecond).floor());
    if (n != _shown) setState(() => _shown = n);
    if (_done) _ticker.stop();
  }

  void _showAll() {
    if (_done) return;
    _ticker.stop();
    setState(() => _shown = widget.text.length);
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.textStyle ?? BookText.body(size: 17.5, color: BookColors.ink);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: _showAll,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              CustomPaint(
                painter: _BubblePainter(),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 30),
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(text: widget.text.substring(0, _shown)),
                      // Le reste est déjà là, invisible : la bulle ne change pas de taille.
                      TextSpan(text: widget.text.substring(_shown), style: const TextStyle(color: Colors.transparent)),
                    ]),
                    style: style,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              if (widget.accent != null) Positioned(top: -14, right: -6, child: widget.accent!),
            ],
          ),
        ),
        Papy(size: widget.papySize, talking: widget.active && !_done),
      ],
    );
  }
}

/// Bulle de papier, pointe vers le bas (vers Papy).
class _BubblePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const tail = 16.0;
    final body = RRect.fromLTRBR(0, 0, size.width, size.height - tail, const Radius.circular(22));
    final cx = size.width / 2;
    final tailPath = Path()
      ..moveTo(cx - 14, size.height - tail - 1)
      ..quadraticBezierTo(cx - 2, size.height - tail + 6, cx - 6, size.height)
      ..quadraticBezierTo(cx + 10, size.height - tail + 4, cx + 16, size.height - tail - 1)
      ..close();
    final path = Path.combine(PathOperation.union, Path()..addRRect(body), tailPath);
    canvas.drawShadow(path, BookColors.ink.withValues(alpha: 0.5), 3, false);
    canvas.drawPath(path, Paint()..color = BookColors.paperLight);
    canvas.drawRRect(
      body.deflate(5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = BookColors.paperEdge,
    );
  }

  @override
  bool shouldRepaint(_BubblePainter old) => false;
}
