import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../core/theme/book_theme.dart';
import '../../core/i18n/i18n.dart';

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
                Text(tr('Hors ligne : tu relis ta dernière copie'), style: BookText.hand(size: 17, color: BookColors.inkSoft)),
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
  // Une poussière lente n'a pas besoin de 60 images par seconde : on ne redessine
  // qu'environ 15 fois par seconde, et jamais quand l'écran est caché (TickerMode).
  static const _cycle = Duration(seconds: 40);
  static const _step = Duration(milliseconds: 66);

  final _progress = ValueNotifier<double>(0);
  late final Ticker _ticker = createTicker(_onTick);
  Duration _lastPaint = Duration.zero;

  void _onTick(Duration elapsed) {
    if (elapsed - _lastPaint < _step) return;
    _lastPaint = elapsed;
    _progress.value = (elapsed.inMilliseconds % _cycle.inMilliseconds) / _cycle.inMilliseconds;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final run = BookMotion.full && !MediaQuery.disableAnimationsOf(context);
    if (run && !_ticker.isActive) _ticker.start();
    if (!run && _ticker.isActive) _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!BookMotion.full || MediaQuery.disableAnimationsOf(context)) return const SizedBox.shrink();
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(painter: _DustPainter(_progress), size: Size.infinite),
      ),
    );
  }
}

class _DustPainter extends CustomPainter {
  _DustPainter(this.animation) : super(repaint: animation);

  final ValueNotifier<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(7);
    final t = animation.value * 2 * math.pi;
    final paint = Paint();
    for (var i = 0; i < 14; i++) {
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

/// Petit mot manuscrit en marge, selon le moment.
String marginWordFor(DateTime now, {required bool returning, required bool writtenToday}) {
  final h = now.hour;
  if (writtenToday) return tr('Une page de plus, bravo.');
  if (returning) return tr('Bon retour !');
  if (h < 10) return tr('Un café, et une page ?');
  if (h < 14) return tr('Une petite page avant de déjeuner ?');
  if (h < 18) return tr('Il pleut ? Parfait pour écrire.');
  if (h < 22) return tr('Un souvenir avant le dîner ?');
  return tr('Une page à la lueur de la lampe.');
}
