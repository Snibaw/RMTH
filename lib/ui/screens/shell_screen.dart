import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/page_turn.dart';
import '../../core/services/book_feedback.dart';
import '../../core/theme/book_theme.dart';
import '../../state/providers.dart';
import '../widgets/book_page.dart' show scrollToTopRequest;
import '../widgets/book_tabs.dart';
import '../widgets/wide_layout.dart';
import 'families_screen.dart' show familiesTabOpened;

class ShellScreen extends ConsumerStatefulWidget {
  const ShellScreen({super.key, required this.navigationShell, required this.location});

  final StatefulNavigationShell navigationShell;

  /// Adresse actuelle, pour savoir si l'on est entré dans une sous-page.
  final String location;

  @override
  ConsumerState<ShellScreen> createState() => _ShellScreenState();
}

/// Changer d'onglet, c'est changer de chapitre : plusieurs pages se tournent d'affilée
/// (vers la gauche pour un onglet plus à droite, vers la droite sinon).
class _ShellScreenState extends ConsumerState<ShellScreen> with SingleTickerProviderStateMixin {
  int _shakeTick = 0;
  static const _flipDuration = Duration(milliseconds: 300);

  final _contentKey = GlobalKey();
  late final AnimationController _controller = AnimationController(vsync: this)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) _endFlip();
    })
    ..addListener(_soundForStep);

  /// Dernière page de la séquence dont on a joué le bruit : un bruit par page tournée.
  int _soundedStep = -1;

  void _soundForStep() {
    if (_snapshot == null || _flips == 0) return;
    final s = Curves.easeInOutSine.transform(_controller.value) * _flips;
    final step = math.min(s.floor(), _flips - 1);
    if (step > _soundedStep) {
      _soundedStep = step;
      BookFeedback.pageTurn();
    }
  }

  ui.Image? _snapshot;
  int _flips = 0;
  int _fromPage = 2;
  bool _forward = true;

  @override
  void dispose() {
    _controller.dispose();
    _snapshot?.dispose();
    super.dispose();
  }

  bool _switching = false;

  /// Nombre de sous-pages ouvertes depuis le lancement, et sa valeur quand on a quitté chaque onglet.
  /// Revenir sur un onglet le rouvre là où on l'avait laissé, sauf si entre-temps on est entré dans
  /// une sous-page d'un autre onglet : il revient alors à sa page principale, pour ne pas se perdre.
  int _deepVisits = 0;
  final _leftAt = <int, int>{};

  @override
  void didUpdateWidget(ShellScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final sameTab = oldWidget.navigationShell.currentIndex == widget.navigationShell.currentIndex;
    if (!sameTab && widget.navigationShell.currentIndex == 2) familiesTabOpened.value++;
    final path = Uri.parse(widget.location).pathSegments;
    if (sameTab && oldWidget.location != widget.location && path.length > 1) _deepVisits++;
  }

  Future<void> _select(int index) async {
    final shell = widget.navigationShell;
    final current = shell.currentIndex;
    // Onglet Famille : les invitations (et les familles) sont rechargées à chaque visite.
    if (index == 2) {
      ref.invalidate(invitationsProvider);
      ref.invalidate(familiesProvider);
    }
    final left = _leftAt[index];
    final reset = left != null && _deepVisits > left;
    if (index != current) _leftAt[current] = _deepVisits;
    if (index == current) {
      // Toucher l'onglet actif revient à la première page de la section, tout en haut,
      // avec une petite secousse.
      BookFeedback.tap();
      setState(() => _shakeTick++);
      shell.goBranch(index, initialLocation: true);
      const roots = ['/accueil', '/archives', '/familles', '/profil'];
      void scrollUp() => scrollToTopRequest.value = (roots[index], scrollToTopRequest.value.$2 + 1);
      scrollUp();
      // Si l'on était dans une sous-page, la page principale n'est revenue qu'après cette frame.
      WidgetsBinding.instance.addPostFrameCallback((_) => scrollUp());
      return;
    }
    if (_switching) return;
    _switching = true;

    _endFlip();
    if (!BookMotion.full) {
      _switching = false;
      BookFeedback.pageTurn();
      shell.goBranch(index, initialLocation: reset);
      return;
    }
    var image = _takeSnapshot();
    if (image == null) {
      // Une image en cours de peinture ne peut pas être capturée : on attend la fin de la frame.
      await SchedulerBinding.instance.endOfFrame;
      if (mounted) image = _takeSnapshot();
    }
    _switching = false;
    if (!mounted) {
      image?.dispose();
      return;
    }
    shell.goBranch(index, initialLocation: reset);
    if (image == null) {
      BookFeedback.pageTurn();
      return;
    }

    setState(() {
      _snapshot = image;
      _forward = index > current;
      // Entre deux marque-pages, toujours deux pages qui tournent (demande de Snibaw).
      _flips = 2;
      _fromPage = 2 + current * 24;
      _soundedStep = -1;
    });
    _controller
      ..duration = _flipDuration * _flips
      ..forward(from: 0);
  }

  ui.Image? _takeSnapshot() {
    try {
      final boundary = _contentKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      return boundary?.toImageSync(pixelRatio: MediaQuery.devicePixelRatioOf(context));
    } catch (_) {
      // Page pas encore peinte : on change d'onglet sans animation.
      return null;
    }
  }

  void _endFlip() {
    if (_snapshot == null) return;
    _controller.stop();
    final image = _snapshot;
    if (mounted) setState(() => _snapshot = null);
    image?.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = _snapshot;
    final wide = isWideLayout(context);
    // Une invitation attend une réponse : pastille rouge sur l'onglet Familles.
    final hasInvitation =
        !ref.watch(isDemoProvider) && (ref.watch(invitationsProvider).valueOrNull?.isNotEmpty ?? false);
    final badges = {if (hasInvitation) 2};
    final pages = Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(key: _contentKey, child: widget.navigationShell),
        if (snapshot != null)
          Positioned.fill(
            child: AbsorbPointer(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) => CustomPaint(
                  painter: _ChapterFlipPainter(
                    snapshot: snapshot,
                    fromPage: _fromPage,
                    flips: _flips,
                    forward: _forward,
                    value: _controller.value,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
    // Grand écran (site web) : les marque-pages passent sur le côté gauche.
    if (wide) {
      return Scaffold(
        backgroundColor: BookTabs.background,
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BookSideTabs(
              currentIndex: widget.navigationShell.currentIndex,
              onSelected: _select,
              badges: badges,
              shakeTick: _shakeTick,
            ),
            Expanded(child: pages),
          ],
        ),
      );
    }
    return Scaffold(
      backgroundColor: BookTabs.background,
      body: pages,
      bottomNavigationBar: BookTabs(
        currentIndex: widget.navigationShell.currentIndex,
        onSelected: _select,
        badges: badges,
        shakeTick: _shakeTick,
      ),
    );
  }
}

/// Pages de la séquence : 0 = capture de l'ancien onglet, puis des pages blanches,
/// et la dernière est le nouvel onglet, réellement affiché sous l'animation.
class _ChapterFlipPainter extends CustomPainter {
  _ChapterFlipPainter({
    required this.snapshot,
    required this.flips,
    required this.forward,
    required this.value,
    required this.fromPage,
  });

  final ui.Image snapshot;

  /// Numéro de la page de départ : les pages feuilletées portent les numéros intermédiaires.
  final int fromPage;
  final int flips;
  final bool forward;
  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    final s = Curves.easeInOutSine.transform(value) * flips;
    final step = math.min(s.floor(), flips - 1);
    final local = Curves.easeInOutSine.transform((s - step).clamp(0.0, 1.0));

    // En avançant, la page du dessus (à gauche du pli) part vers la gauche et découvre la suivante.
    // En reculant, la page suivante revient de la gauche et recouvre l'actuelle.
    final leftPage = forward ? step : step + 1;
    final rightPage = forward ? step + 1 : step;
    final curl = PageCurl(size, forward ? local : 1 - local);

    final full = Path()..addRect(Offset.zero & size);
    final revealed = curl.revealed;

    canvas.save();
    canvas.clipPath(Path.combine(PathOperation.difference, full, revealed));
    _paintPage(canvas, size, leftPage);
    canvas.restore();

    canvas.save();
    canvas.clipPath(revealed);
    _paintPage(canvas, size, rightPage);
    canvas.restore();

    CurlPainter(curl).paint(canvas, size);
  }

  void _paintPage(Canvas canvas, Size size, int page) {
    final rect = Offset.zero & size;
    if (page >= flips) return; // le vrai onglet est dessous
    if (page == 0) {
      paintImage(canvas: canvas, rect: rect, image: snapshot, fit: BoxFit.fill, filterQuality: FilterQuality.medium);
      return;
    }
    canvas.drawRect(rect, Paint()..color = BookColors.paper);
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
    _paintPseudoText(canvas, size, page);
  }

  /// Faux texte imprimé (lignes grisées), pour que les pages qu'on feuillette ne soient pas vides.
  void _paintPseudoText(Canvas canvas, Size size, int page) {
    final random = math.Random(page * 31 + (forward ? 7 : 3));
    const left = 26.0;
    final width = size.width - left - 22;
    final ink = Paint()..color = BookColors.inkSoft.withValues(alpha: 0.16);

    void bar(double x, double y, double w, double h, Paint paint) =>
        canvas.drawRRect(RRect.fromLTRBR(x, y, x + w, y + h, Radius.circular(h / 2)), paint);

    var y = MediaQueryData.fromView(ui.PlatformDispatcher.instance.views.first).padding.top + 34;
    bar(left, y, 70, 6, Paint()..color = BookColors.gold.withValues(alpha: 0.45));
    y += 20;
    bar(left, y, width * (0.45 + random.nextDouble() * 0.3), 15,
        Paint()..color = BookColors.ink.withValues(alpha: 0.22));
    y += 44;

    final bottom = size.height - 70;
    while (y < bottom) {
      final lines = 4 + random.nextInt(4);
      for (var i = 0; i < lines && y < bottom; i++) {
        final last = i == lines - 1;
        final indent = i == 0 ? 18.0 : 0.0;
        final w = last ? width * (0.25 + random.nextDouble() * 0.4) : width - indent - random.nextDouble() * 18;
        bar(left + indent, y, w, 7, ink);
        y += 21;
      }
      y += 14;
    }

    final number = TextPainter(
      text: TextSpan(
          text: '—  ${forward ? fromPage + page * 2 : fromPage - page * 2}  —',
          style: BookText.caption(size: 14, color: BookColors.inkFaint)),
      textDirection: TextDirection.ltr,
    )..layout();
    number.paint(canvas, Offset((size.width - number.width) / 2, size.height - 44));
    number.dispose();
  }

  @override
  bool shouldRepaint(_ChapterFlipPainter oldDelegate) =>
      oldDelegate.value != value || oldDelegate.snapshot != snapshot || oldDelegate.flips != flips;
}
