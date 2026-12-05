import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/book_feedback.dart';
import '../../core/theme/book_theme.dart';
import '../../state/providers.dart';

/// Couverture en cuir au lancement (une fois par jour) : elle s'ouvre au premier toucher.
class LaunchCover extends ConsumerStatefulWidget {
  const LaunchCover({super.key, required this.onOpened});

  final VoidCallback onOpened;

  @override
  ConsumerState<LaunchCover> createState() => _LaunchCoverState();
}

class _LaunchCoverState extends ConsumerState<LaunchCover> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: BookMotion.scaled(const Duration(milliseconds: 900)),
  )..addStatusListener((status) {
      if (status == AnimationStatus.completed) widget.onOpened();
    });

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _open() {
    if (_controller.isAnimating) return;
    BookFeedback.play(BookSound.page);
    BookFeedback.light();
    if (BookMotion.none) {
      widget.onOpened();
    } else {
      _controller.forward();
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(sessionProvider).valueOrNull;
    final name = me == null ? '' : (me.firstname.isNotEmpty ? me.displayName : '');
    return Positioned.fill(
      child: GestureDetector(
        onTap: _open,
        onHorizontalDragEnd: (_) => _open(),
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            final t = Curves.easeInOutCubic.transform(_controller.value);
            return Stack(
              fit: StackFit.expand,
              children: [
                // Page de garde, découverte derrière la couverture.
                Opacity(opacity: (1 - t).clamp(0, 1) * 0.0 + (t < 1 ? 1 : 0), child: const ColoredBox(color: Colors.transparent)),
                Transform(
                  alignment: Alignment.centerLeft,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 0.0012)
                    ..rotateY(-t * math.pi * 0.55),
                  child: Opacity(opacity: (1 - t * 1.1).clamp(0.0, 1.0), child: child),
                ),
              ],
            );
          },
          child: _Cover(name: name),
        ),
      ),
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    const gilt = Color(0xFFE8C98E);
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(-0.2, -0.3),
          radius: 1.3,
          colors: [Color(0xFFB4806A), Color(0xFF8E5D4B), Color(0xFF6B4336)],
          stops: [0, 0.6, 1],
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: gilt.withValues(alpha: 0.7), width: 1.5),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: gilt.withValues(alpha: 0.4), width: 0.8),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.auto_stories_rounded, color: gilt, size: 46),
                    const SizedBox(height: 24),
                    Text(
                      'Raconte-moi\nton histoire',
                      textAlign: TextAlign.center,
                      style: BookText.display(size: 40, color: gilt).copyWith(letterSpacing: 1),
                    ),
                    const SizedBox(height: 18),
                    Container(width: 120, height: 1, color: gilt.withValues(alpha: 0.6)),
                    const SizedBox(height: 18),
                    if (name.isNotEmpty)
                      Text('Le livre de $name', textAlign: TextAlign.center, style: BookText.caption(size: 20, color: gilt)),
                    const SizedBox(height: 60),
                    Text('Touche pour ouvrir', style: BookText.label(size: 12, color: gilt.withValues(alpha: 0.8))),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
