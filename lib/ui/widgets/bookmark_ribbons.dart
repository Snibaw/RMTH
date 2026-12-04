import 'package:flutter/material.dart';

import '../../core/theme/book_theme.dart';

class _RibbonItem {
  const _RibbonItem(this.label, this.icon, this.color);

  final String label;
  final IconData icon;
  final Color color;
}

/// Barre de navigation : la couverture en cuir du livre, d'où pendent des marque-pages en soie.
/// Le marque-page actif descend plus bas que les autres.
class BookmarkRibbons extends StatelessWidget {
  const BookmarkRibbons({super.key, required this.currentIndex, required this.onSelected});

  final int currentIndex;
  final ValueChanged<int> onSelected;

  static const _items = [
    _RibbonItem('Accueil', Icons.auto_stories_outlined, BookColors.terracotta),
    _RibbonItem('Archives', Icons.manage_search_rounded, BookColors.sage),
    _RibbonItem('Familles', Icons.people_alt_outlined, BookColors.rose),
    _RibbonItem('Profil', Icons.person_outline_rounded, BookColors.slate),
  ];

  static const _barHeight = 74.0;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Container(
      height: _barHeight + bottomInset,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [BookColors.leather, BookColors.leatherDark],
        ),
      ),
      child: Stack(
        children: [
          // Ombre portée de la page sur la couverture, puis couture dorée.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 10,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.black.withValues(alpha: 0.35), Colors.transparent],
                ),
              ),
            ),
          ),
          const Positioned(left: 10, right: 10, top: 12, child: _Stitching()),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < _items.length; i++)
                Expanded(
                  child: _Ribbon(
                    item: _items[i],
                    selected: i == currentIndex,
                    onTap: () => onSelected(i),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Ribbon extends StatelessWidget {
  const _Ribbon({required this.item, required this.selected, required this.onTap});

  final _RibbonItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? item.color : Color.lerp(item.color, BookColors.leather, 0.35)!;
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Align(
          alignment: Alignment.topCenter,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            width: 62,
            height: selected ? 70 : 54,
            child: CustomPaint(
              painter: _RibbonPainter(color),
              child: Padding(
                padding: const EdgeInsets.only(top: 9, left: 4, right: 4),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(item.icon, size: 19, color: BookColors.paperLight.withValues(alpha: selected ? 1 : 0.8)),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        item.label.toUpperCase(),
                        textScaler: TextScaler.noScaling,
                        style: BookText.label(size: 8.5, color: BookColors.paperLight).copyWith(letterSpacing: 1),
                      ),
                    ),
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

class _RibbonPainter extends CustomPainter {
  _RibbonPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const notch = 11.0;
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(size.width / 2, size.height - notch)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawShadow(path, Colors.black, 3, false);
    final rect = Offset.zero & size;
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Color.lerp(color, Colors.black, 0.18)!,
            Color.lerp(color, Colors.white, 0.12)!,
            color,
            Color.lerp(color, Colors.black, 0.22)!,
          ],
          stops: const [0, 0.35, 0.65, 1],
        ).createShader(rect),
    );

    // Coutures latérales du ruban.
    final stitch = Paint()
      ..color = Colors.white.withValues(alpha: 0.28)
      ..strokeWidth = 0.8;
    final endY = size.height - 6;
    for (final x in [4.0, size.width - 4]) {
      for (var y = 2.0; y < endY; y += 6) {
        canvas.drawLine(Offset(x, y), Offset(x, y + 3 > endY ? endY : y + 3), stitch);
      }
    }
  }

  @override
  bool shouldRepaint(_RibbonPainter oldDelegate) => oldDelegate.color != color;
}

class _Stitching extends StatelessWidget {
  const _Stitching();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: const Size.fromHeight(1), painter: _StitchPainter());
  }
}

class _StitchPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = BookColors.goldLight.withValues(alpha: 0.35)
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, 0), Offset(x + 4, 0), paint);
    }
  }

  @override
  bool shouldRepaint(_StitchPainter oldDelegate) => false;
}
