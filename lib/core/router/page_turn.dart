import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../services/book_feedback.dart';
import '../theme/book_theme.dart';

/// Transition « page tournée ».
///
/// En avançant (parent → enfant), la page actuelle se soulève par le coin inférieur droit et se
/// replie vers la gauche en se gondolant, ce qui découvre la nouvelle page dessous.
/// En reculant, l'animation se joue à l'envers : la page revient de la gauche vers la droite.
/// [backward] (ou `extra: {'back': true}`) fait arriver la nouvelle page par la gauche, pour « page précédente ».
/// Le niveau d'animation des réglages remplace la page tournée par un fondu, ou par rien.
CustomTransitionPage<void> pageTurnPage(GoRouterState state, Widget child,
    {bool? backward, int reverseMs = 620, Widget Function(Animation<double>, Widget)? reverseOverride}) {
  final extra = state.extra;
  final back = backward ?? (extra is Map && extra['back'] == true);
  final full = BookMotion.full;
  final none = BookMotion.none;
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: none ? Duration.zero : Duration(milliseconds: full ? 720 : 220),
    reverseTransitionDuration: none ? Duration.zero : Duration(milliseconds: full ? reverseMs : 200),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      Widget normal(Widget child) => PageTurnSound(
            animation: animation,
            child: full
                ? PageTurnTransition(animation: animation, backward: back, child: child)
                : FadeTransition(opacity: animation, child: child),
          );
      if (reverseOverride == null || !full) return normal(child);
      // Le retour peut prendre une autre forme : on regarde le sens à chaque image.
      return AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (context, child) =>
            animation.status == AnimationStatus.reverse ? reverseOverride(animation, child!) : normal(child!),
      );
    },
  );
}

/// Joue le bruit d'une page chaque fois que la transition démarre (ouverture comme retour).
class PageTurnSound extends StatefulWidget {
  const PageTurnSound({super.key, required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  State<PageTurnSound> createState() => _PageTurnSoundState();
}

class _PageTurnSoundState extends State<PageTurnSound> {
  AnimationStatus? _last;

  @override
  void initState() {
    super.initState();
    _last = widget.animation.status;
    widget.animation.addStatusListener(_onStatus);
    // Une page poussée commence déjà à tourner quand ce widget est créé.
    if (_last == AnimationStatus.forward) BookFeedback.pageTurn();
  }

  @override
  void didUpdateWidget(PageTurnSound oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation) {
      oldWidget.animation.removeStatusListener(_onStatus);
      widget.animation.addStatusListener(_onStatus);
    }
  }

  @override
  void dispose() {
    widget.animation.removeStatusListener(_onStatus);
    super.dispose();
  }

  void _onStatus(AnimationStatus status) {
    final previous = _last;
    _last = status;
    // Une page poussée annonce d'abord « completed » puis « forward » (et non dismissed → forward) :
    // on joue donc le bruit dès que l'animation repart vers l'avant, d'où qu'elle vienne. Même chose
    // au retour : le bouton retour passe de completed à reverse, le geste de retour d'Android peut
    // passer par forward avant de finir à l'envers.
    final starts = (status == AnimationStatus.forward && previous != AnimationStatus.forward) ||
        (status == AnimationStatus.reverse &&
            previous != AnimationStatus.reverse &&
            previous != AnimationStatus.dismissed);
    if (starts) BookFeedback.pageTurn();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class PageTurnTransition extends StatelessWidget {
  const PageTurnTransition({super.key, required this.animation, required this.child, this.backward = false});

  final Animation<double> animation;
  final Widget child;
  final bool backward;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final raw = animation.value.clamp(0.0, 1.0);
        final p = Curves.easeInOutCubic.transform(raw);
        if (p >= 0.999) return child!;
        return LayoutBuilder(
          builder: (context, constraints) {
            final curl = PageCurl(constraints.biggest, backward ? 1 - p : p);
            return Stack(
              fit: StackFit.passthrough,
              children: [
                ClipPath(clipper: _RevealClipper(curl, invert: backward), child: child),
                Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: CurlPainter(curl)))),
              ],
            );
          },
        );
      },
    );
  }
}

/// Géométrie de la page qui se replie, pour une progression [p] entre 0 (rien de découvert)
/// et 1 (nouvelle page entièrement découverte).
class PageCurl {
  PageCurl(this.size, this.p) {
    final w = size.width;
    final h = size.height;
    const margin = 0.32;
    final center = w * (1 + margin) - p * w * (1 + 2 * margin);
    final lift = math.sin(math.pi * p);

    // Le bas de la page part en premier : le pli est penché.
    final slant = w * 0.30 * lift;
    foldTop = Offset(center + slant / 2, 0);
    foldBottom = Offset(center - slant / 2, h);
    final bow = w * 0.05 * lift;
    foldControl = Offset((foldTop.dx + foldBottom.dx) / 2 + bow, h / 2);

    // Le rabat (dos de la page) est plus large en bas, et plus bombé que le pli : la page se gondole.
    final flap = w * 0.24 * math.pow(lift, 0.8).toDouble();
    edgeTop = Offset(foldTop.dx - flap * 0.55, 0);
    edgeBottom = Offset(foldBottom.dx - flap * 1.15, h);
    edgeControl = Offset((edgeTop.dx + edgeBottom.dx) / 2 - bow * 1.8, h / 2);

    final along = foldTop - foldBottom;
    final length = along.distance == 0 ? 1.0 : along.distance;
    normal = Offset(-along.dy, along.dx) / length; // vers la droite
    foldMid = _quadMid(foldBottom, foldControl, foldTop);
    edgeMid = _quadMid(edgeBottom, edgeControl, edgeTop);
    this.lift = lift;
  }

  final Size size;
  final double p;
  late final double lift;
  late final Offset foldTop, foldBottom, foldControl;
  late final Offset edgeTop, edgeBottom, edgeControl;
  late final Offset normal, foldMid, edgeMid;

  static Offset _quadMid(Offset a, Offset c, Offset b) => a * 0.25 + c * 0.5 + b * 0.25;

  /// Zone où la nouvelle page est visible : à droite du pli.
  Path get revealed {
    final far = size.width * 3;
    return Path()
      ..moveTo(foldTop.dx, 0)
      ..lineTo(far, 0)
      ..lineTo(far, size.height)
      ..lineTo(foldBottom.dx, size.height)
      ..quadraticBezierTo(foldControl.dx, foldControl.dy, foldTop.dx, 0)
      ..close();
  }

  /// Le rabat : le dos de l'ancienne page, entre le pli et le bord replié.
  Path get flap => Path()
    ..moveTo(foldTop.dx, 0)
    ..quadraticBezierTo(foldControl.dx, foldControl.dy, foldBottom.dx, size.height)
    ..lineTo(edgeBottom.dx, size.height)
    ..quadraticBezierTo(edgeControl.dx, edgeControl.dy, edgeTop.dx, 0)
    ..close();

  Path get edge => Path()
    ..moveTo(edgeBottom.dx, size.height)
    ..quadraticBezierTo(edgeControl.dx, edgeControl.dy, edgeTop.dx, 0);
}

class _RevealClipper extends CustomClipper<Path> {
  _RevealClipper(this.curl, {this.invert = false});

  final PageCurl curl;
  final bool invert;

  @override
  Path getClip(Size size) => invert
      ? Path.combine(PathOperation.difference, Path()..addRect(Offset.zero & size), curl.revealed)
      : curl.revealed;

  @override
  bool shouldReclip(_RevealClipper oldClipper) => oldClipper.curl.p != curl.p || oldClipper.curl.size != curl.size;
}

/// Ombres et rabat (dos de la page) dessinés au-dessus de la page qui se tourne.
class CurlPainter extends CustomPainter {
  CurlPainter(this.curl);

  final PageCurl curl;

  @override
  void paint(Canvas canvas, Size size) {
    if (curl.lift < 0.002) return;
    final lift = curl.lift;

    // Ombre portée par la page soulevée sur la nouvelle page.
    canvas.save();
    canvas.clipPath(curl.revealed);
    final shadowEnd = curl.foldMid + curl.normal * (size.width * 0.16 * lift + 8);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(curl.foldMid, shadowEnd, [
          Colors.black.withValues(alpha: 0.30 * lift),
          Colors.black.withValues(alpha: 0.08 * lift),
          Colors.transparent,
        ], const [
          0,
          0.35,
          1
        ]),
    );
    canvas.restore();

    final flap = curl.flap;

    // Ombre douce du rabat sur l'ancienne page.
    canvas.drawPath(
      flap.shift(Offset(-6 * lift, 3 * lift)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.22 * lift)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
    );

    // Dos de la page, ombré comme un cylindre : creux au pli, reflet au milieu, bord légèrement sombre.
    canvas.drawPath(
      flap,
      Paint()
        ..shader = ui.Gradient.linear(curl.foldMid, curl.edgeMid, [
          Color.lerp(BookColors.paperShade, Colors.black, 0.10)!,
          BookColors.paperShade,
          const Color(0xFFFFFCF5),
          BookColors.paper,
          Color.lerp(BookColors.paperShade, Colors.black, 0.06)!,
        ], const [
          0,
          0.12,
          0.45,
          0.8,
          1
        ]),
    );

    canvas.drawPath(
      curl.edge,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = BookColors.paperEdge.withValues(alpha: 0.8),
    );
  }

  @override
  bool shouldRepaint(CurlPainter oldDelegate) => oldDelegate.curl.p != curl.p || oldDelegate.curl.size != curl.size;
}
