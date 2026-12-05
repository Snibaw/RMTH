import 'package:flutter/material.dart';

import '../../core/theme/book_theme.dart';

/// Glisser le doigt vers la gauche tourne la page suivante, vers la droite la page précédente.
class HorizontalPageSwipe extends StatefulWidget {
  const HorizontalPageSwipe({super.key, required this.child, this.onNext, this.onPrevious});

  final Widget child;
  final VoidCallback? onNext;
  final VoidCallback? onPrevious;

  @override
  State<HorizontalPageSwipe> createState() => _HorizontalPageSwipeState();
}

class _HorizontalPageSwipeState extends State<HorizontalPageSwipe> {
  double _dx = 0;

  void _end(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final distance = _dx;
    _dx = 0;
    final goNext = velocity < -300 || distance < -90;
    final goPrevious = velocity > 300 || distance > 90;
    if (goNext && widget.onNext != null) {
      widget.onNext!();
    } else if (goPrevious && widget.onPrevious != null) {
      widget.onPrevious!();
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (_) => _dx = 0,
      onHorizontalDragUpdate: (d) => _dx += d.delta.dx,
      onHorizontalDragEnd: _end,
      child: widget.child,
    );
  }
}

/// Les deux flèches « précédente / suivante », posées en bas de la page.
class PageTurnerBar extends StatelessWidget {
  const PageTurnerBar({
    super.key,
    required this.color,
    this.onPrevious,
    this.onNext,
    this.previousLabel = 'Page précédente',
    this.nextLabel = 'Page suivante',
  });

  final Color color;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final String previousLabel;
  final String nextLabel;

  @override
  Widget build(BuildContext context) {
    final ink = BookColors.deepen(color, 0.35);
    Widget side(String label, bool forward, VoidCallback? onTap) {
      if (onTap == null) return const Expanded(child: SizedBox.shrink());
      return Expanded(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
            child: Row(
              mainAxisAlignment: forward ? MainAxisAlignment.end : MainAxisAlignment.start,
              children: [
                if (!forward) Icon(Icons.chevron_left_rounded, size: 24, color: ink),
                Flexible(
                  child: Text(
                    label.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BookText.label(size: 12, color: ink),
                  ),
                ),
                if (forward) Icon(Icons.chevron_right_rounded, size: 24, color: ink),
              ],
            ),
          ),
        ),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: BookColors.paperLight.withValues(alpha: 0.92),
        border: const Border(top: BorderSide(color: BookColors.line, width: 0.8)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 2, 12, 2),
        child: Row(children: [side(previousLabel, false, onPrevious), side(nextLabel, true, onNext)]),
      ),
    );
  }
}
