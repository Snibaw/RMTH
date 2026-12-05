import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/book_theme.dart';
import '../../state/settings.dart';

enum _Light { day, morning, evening, sepia, candle }

_Light _lightFor(PaperTheme theme, DateTime now) {
  switch (theme) {
    case PaperTheme.light:
      return _Light.day;
    case PaperTheme.sepia:
      return _Light.sepia;
    case PaperTheme.candle:
      return _Light.candle;
    case PaperTheme.auto:
      final h = now.hour;
      if (h >= 22 || h < 6) return _Light.candle;
      if (h < 10) return _Light.morning;
      if (h >= 18) return _Light.evening;
      return _Light.day;
  }
}

/// Lumière posée sur toute l'app : sépia, soirée plus chaude, ou nuit « à la bougie »
/// (papier assombri et doré, avec un halo doux en haut de l'écran).
class PaperAmbiance extends StatefulWidget {
  const PaperAmbiance({super.key, required this.theme, required this.child});

  final PaperTheme theme;
  final Widget child;

  @override
  State<PaperAmbiance> createState() => _PaperAmbianceState();
}

class _PaperAmbianceState extends State<PaperAmbiance> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // L'heure a pu changer pendant que l'app dormait.
    if (state == AppLifecycleState.resumed && widget.theme == PaperTheme.auto) setState(() {});
  }

  static List<double> _scale(double r, double g, double b, [double lift = 0]) => [
        r, 0, 0, 0, lift, //
        0, g, 0, 0, lift,
        0, 0, b, 0, lift,
        0, 0, 0, 1, 0,
      ];

  static List<double> _sepia(double amount) {
    const s = [
      [0.393, 0.769, 0.189],
      [0.349, 0.686, 0.168],
      [0.272, 0.534, 0.131],
    ];
    double v(int row, int col) => (row == col ? 1.0 : 0.0) * (1 - amount) + s[row][col] * amount;
    return [
      v(0, 0), v(0, 1), v(0, 2), 0, 0, //
      v(1, 0), v(1, 1), v(1, 2), 0, 0,
      v(2, 0), v(2, 1), v(2, 2), 0, 0,
      0, 0, 0, 1, 0,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final light = _lightFor(widget.theme, DateTime.now());
    final List<double>? matrix = switch (light) {
      _Light.day => null,
      _Light.morning => _scale(0.99, 1.0, 1.03, 2),
      _Light.evening => _scale(1.0, 0.95, 0.86),
      _Light.sepia => _sepia(0.45),
      _Light.candle => _scale(0.74, 0.58, 0.40),
    };
    if (matrix == null) return widget.child;
    return Stack(
      fit: StackFit.expand,
      children: [
        ColorFiltered(colorFilter: ColorFilter.matrix(matrix), child: widget.child),
        if (light == _Light.candle)
          const IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0, -1.05),
                  radius: 1.1,
                  colors: [Color(0x40FFD98A), Color(0x00FFD98A), Color(0x38000000)],
                  stops: [0, 0.55, 1],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Petit mot en haut de l'écran quand on lit la copie gardée sur le téléphone.
class OfflineRibbon extends StatelessWidget {
  const OfflineRibbon({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Center(
        child: IgnorePointer(
          child: Container(
            margin: const EdgeInsets.only(top: 4),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFFCEFC7),
              borderRadius: BorderRadius.circular(3),
              boxShadow: [BoxShadow(color: BookColors.leatherDark.withValues(alpha: 0.15), blurRadius: 4, offset: const Offset(0, 2))],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.mark_email_unread_outlined, size: 15, color: BookColors.inkSoft),
                const SizedBox(width: 6),
                Text('Hors ligne : tu relis ta dernière copie', style: BookText.hand(size: 17, color: BookColors.inkSoft)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Quelques grains de poussière qui flottent dans la lumière, très discrets.
class DustLayer extends StatefulWidget {
  const DustLayer({super.key});

  @override
  State<DustLayer> createState() => _DustLayerState();
}

class _DustLayerState extends State<DustLayer> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: const Duration(seconds: 40))
    ..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!BookMotion.full) return const SizedBox.shrink();
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(painter: _DustPainter(_controller), size: Size.infinite),
      ),
    );
  }
}

class _DustPainter extends CustomPainter {
  _DustPainter(this.animation) : super(repaint: animation);

  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(7);
    final t = animation.value * 2 * math.pi;
    final paint = Paint();
    for (var i = 0; i < 18; i++) {
      final baseX = random.nextDouble() * size.width;
      final baseY = random.nextDouble() * size.height * 0.7;
      final speed = 1 + random.nextInt(3);
      final phase = random.nextDouble() * 2 * math.pi;
      final x = baseX + math.sin(t * speed + phase) * 26;
      final y = (baseY - animation.value * size.height * 0.25 * speed) % (size.height * 0.7);
      final twinkle = 0.5 + 0.5 * math.sin(t * speed * 3 + phase);
      paint.color = const Color(0xFFFFF4D6).withValues(alpha: 0.25 + 0.45 * twinkle);
      canvas.drawCircle(Offset(x, y), 1 + random.nextDouble() * 1.6, paint);
    }
  }

  @override
  bool shouldRepaint(_DustPainter oldDelegate) => false;
}

/// Saisons et fêtes : un petit dessin posé sur le coin de la page.
class SeasonalSprig extends StatelessWidget {
  const SeasonalSprig({super.key, required this.now});

  final DateTime now;

  static (String, String)? motifFor(DateTime d) {
    if (d.month == 12 && d.day >= 24 && d.day <= 26) return ('🎄', 'Joyeux Noël');
    if (d.month == 1 && d.day == 1) return ('✨', 'Bonne année');
    if (d.month == 5 && d.day == 1) return ('🌼', 'Un brin de muguet');
    if (d.month == 2 && d.day == 14) return ('💌', 'Pour les amoureux');
    if (d.month == 12) return ('🌿', 'Un brin de houx');
    if (d.month == 10 && d.day == 31) return ('🎃', 'Halloween');
    if (d.month >= 9 && d.month <= 11) return ('🍂', 'L\'automne');
    if (d.month >= 3 && d.month <= 5) return ('🌸', 'Le printemps');
    if (d.month >= 6 && d.month <= 8) return ('🌻', 'L\'été');
    return ('❄️', 'L\'hiver');
  }

  @override
  Widget build(BuildContext context) {
    final motif = motifFor(now);
    if (motif == null) return const SizedBox.shrink();
    return Tooltip(
      message: motif.$2,
      child: Transform.rotate(
        angle: 0.25,
        child: Text(motif.$1, style: const TextStyle(fontSize: 30), textScaler: TextScaler.noScaling),
      ),
    );
  }
}

/// Petit mot manuscrit en marge, selon le moment.
String marginWordFor(DateTime now, {required bool returning, required bool writtenToday}) {
  if (now.month == 12 && now.day >= 24 && now.day <= 25) return 'Joyeux Noël !';
  if (now.month == 1 && now.day <= 2) return 'Bonne année !';
  final h = now.hour;
  if (writtenToday) return 'Une page de plus, bravo.';
  if (returning) return 'Bon retour !';
  if (h < 10) return 'Un café, et une page ?';
  if (h < 14) return 'Une petite page avant de déjeuner ?';
  if (h < 18) return 'Il pleut ? Parfait pour écrire.';
  if (h < 22) return 'Un souvenir avant le dîner ?';
  return 'Une page à la lueur de la lampe.';
}
