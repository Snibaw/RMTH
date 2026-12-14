import 'package:flutter/material.dart';

import '../../core/theme/book_theme.dart';
import '../../core/i18n/i18n.dart';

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

/// Les deux flèches « précédente / suivante », discrètes, posées en bas de la page sur le papier.
class PageTurnerBar extends StatelessWidget {
  PageTurnerBar({
    super.key,
    required this.color,
    this.onPrevious,
    this.onNext,
    String? previousLabel,
    String? nextLabel,
  }) : previousLabel = previousLabel ?? tr('Page précédente'),
       nextLabel = nextLabel ?? tr('Page suivante');

  final Color color;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final String previousLabel;
  final String nextLabel;

  @override
  Widget build(BuildContext context) {
    final ink = BookColors.inkSoft.withValues(alpha: 0.75);
    Widget side(String label, bool forward, VoidCallback? onTap) {
      if (onTap == null) return const Expanded(child: SizedBox.shrink());
      return Expanded(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            child: Row(
              mainAxisAlignment: forward ? MainAxisAlignment.end : MainAxisAlignment.start,
              children: [
                if (!forward) Icon(Icons.chevron_left_rounded, size: 20, color: ink),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BookText.caption(size: 14.5, color: ink).copyWith(fontStyle: FontStyle.italic),
                  ),
                ),
                if (forward) Icon(Icons.chevron_right_rounded, size: 20, color: ink),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: Row(children: [side(previousLabel, false, onPrevious), side(nextLabel, true, onNext)]),
    );
  }
}
