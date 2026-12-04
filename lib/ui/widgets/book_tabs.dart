import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/book_theme.dart';

class _TabItem {
  const _TabItem(this.label, this.icon, this.color);

  final String label;
  final IconData icon;
  final Color color;
}

/// Barre de navigation : des intercalaires pastel qui dépassent sous la tranche des pages du livre.
/// L'onglet actif sort un peu plus que les autres.
class BookTabs extends StatelessWidget {
  const BookTabs({super.key, required this.currentIndex, required this.onSelected});

  final int currentIndex;
  final ValueChanged<int> onSelected;

  static const _items = [
    _TabItem('Accueil', Icons.home_outlined, Color(0xFFC9946C)),
    _TabItem('Archives', Icons.search_rounded, Color(0xFF8AAA80)),
    _TabItem('Familles', Icons.people_outline_rounded, Color(0xFFCB8595)),
    _TabItem('Profil', Icons.person_outline_rounded, Color(0xFF7F9DBA)),
  ];

  static const _barHeight = 80.0;
  static const _pageStack = 9.0;

  static const background = Color(0xFFE4D6BC);

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Container(
      height: _barHeight + bottomInset,
      color: background,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 10,
            right: 10,
            top: 0,
            height: _barHeight,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < _items.length; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: _Tab(item: _items[i], selected: i == currentIndex, onTap: () => onSelected(i)),
                    ),
                  ),
              ],
            ),
          ),
          // Tranche des pages : les onglets semblent glissés dessous.
          const Positioned(left: 0, right: 0, top: 0, height: _pageStack, child: _PageStackEdge()),
        ],
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.item, required this.selected, required this.onTap});

  final _TabItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? item.color : Color.lerp(item.color, BookTabs.background, 0.28)!;
    const radius = BorderRadius.vertical(bottom: Radius.circular(16));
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
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutBack,
            height: selected ? 70 : 62,
            decoration: BoxDecoration(
              borderRadius: radius,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color.lerp(color, Colors.black, 0.08)!, color, Color.lerp(color, Colors.white, 0.06)!],
                stops: const [0, 0.35, 1],
              ),
              boxShadow: [
                BoxShadow(
                  color: BookColors.leatherDark.withValues(alpha: selected ? 0.28 : 0.14),
                  blurRadius: selected ? 8 : 4,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            padding: const EdgeInsets.only(top: 12, left: 2, right: 2, bottom: 4),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(item.icon, size: 22, color: Colors.white.withValues(alpha: selected ? 1 : 0.88)),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    item.label.toUpperCase(),
                    maxLines: 1,
                    textScaler: TextScaler.noScaling,
                    style: GoogleFonts.nunito(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                      color: Colors.white.withValues(alpha: selected ? 1 : 0.9),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Quelques feuillets superposés en bas de la page, arrondis comme un livre.
class _PageStackEdge extends StatelessWidget {
  const _PageStackEdge();

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _PageStackPainter());
}

class _PageStackPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const layers = [Color(0xFFEFE7D5), Color(0xFFEDE4D1), Color(0xFFE6DBC5)];
    for (var i = layers.length - 1; i >= 0; i--) {
      final inset = i * 3.0;
      final bottom = size.height - (layers.length - 1 - i) * 2.6;
      final rect = RRect.fromRectAndCorners(
        Rect.fromLTRB(inset, 0, size.width - inset, bottom),
        bottomLeft: const Radius.circular(14),
        bottomRight: const Radius.circular(14),
      );
      canvas.drawRRect(
        rect.shift(const Offset(0, 1.2)),
        Paint()
          ..color = BookColors.leatherDark.withValues(alpha: 0.12)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
      );
      canvas.drawRRect(rect, Paint()..color = layers[i]);
    }
  }

  @override
  bool shouldRepaint(_PageStackPainter oldDelegate) => false;
}
