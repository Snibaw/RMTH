import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Transition « page tournée » : la nouvelle page pivote autour de la reliure (bord gauche)
/// et se pose sur la précédente, qui s'assombrit légèrement.
CustomTransitionPage<void> pageTurnPage(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 560),
    reverseTransitionDuration: const Duration(milliseconds: 440),
    transitionsBuilder: (context, animation, secondaryAnimation, child) =>
        PageTurnTransition(animation: animation, secondaryAnimation: secondaryAnimation, child: child),
  );
}

class PageTurnTransition extends StatelessWidget {
  const PageTurnTransition({
    super.key,
    required this.animation,
    required this.secondaryAnimation,
    required this.child,
  });

  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([animation, secondaryAnimation]),
      child: child,
      builder: (context, child) {
        final t = Curves.easeOutCubic.transform(animation.value);
        final covered = Curves.easeOut.transform(secondaryAnimation.value);
        final angle = (1 - t) * (math.pi / 2.3);

        Widget page = Stack(
          fit: StackFit.passthrough,
          children: [
            child!,
            if (t < 0.999)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.black.withValues(alpha: 0.28 * (1 - t)),
                          Colors.black.withValues(alpha: 0.05 * (1 - t)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (covered > 0.001)
              Positioned.fill(
                child: IgnorePointer(
                  child: ColoredBox(color: Colors.black.withValues(alpha: 0.16 * covered)),
                ),
              ),
          ],
        );

        if (angle > 0.0005) {
          page = Transform(
            alignment: Alignment.centerLeft,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0012)
              ..rotateY(angle),
            child: page,
          );
        }
        return page;
      },
    );
  }
}
