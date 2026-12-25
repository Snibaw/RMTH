import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/book_theme.dart';
import '../../core/i18n/i18n.dart';

class _TabItem {
  const _TabItem(this.label, this.icon, this.color);

  final String label;
  final IconData icon;
  final Color color;
}

/// Barre de navigation : sous la page affichée, on voit la tranche de plusieurs pages empilées.
/// Chaque marque-page est accroché à une de ces pages, de plus en plus profonde de gauche à droite,
/// ce qui donne du relief. Tous les marque-pages ont la même largeur et finissent à la même hauteur.
/// Une pastille de cire signale du nouveau sur un onglet ([badges]) ; retoucher l'onglet actif
/// le fait trembler un peu ([shakeTick] change à chaque fois).
class BookTabs extends StatelessWidget {
  const BookTabs({
    super.key,
    required this.currentIndex,
    required this.onSelected,
    this.badges = const {},
    this.shakeTick = 0,
  });

  final int currentIndex;
  final ValueChanged<int> onSelected;
  final Set<int> badges;
  final int shakeTick;

  static List<_TabItem> get items => [
    _TabItem(tr('Accueil'), Icons.home_outlined, Color(0xFFC9946C)),
    _TabItem(tr('Archives'), Icons.search_rounded, Color(0xFF86A67C)),
    _TabItem(tr('Familles'), Icons.people_outline_rounded, Color(0xFFC98293)),
    _TabItem(tr('Profil'), Icons.person_outline_rounded, Color(0xFF7B99B7)),
  ];

  /// Hauteur visible de la tranche de chaque page du dessous.
  static const _strip = 4.5;
  static const _pages = 4;
  static const _tabBottom = 62.0;

  /// Couleur de la table sous le livre.
  static const background = Color(0xFFCDB894);

  static const _pageColors = [Color(0xFFEFE7D6), Color(0xFFE9E0CC), Color(0xFFE3D8C2), Color(0xFFDCD0B8)];

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    // Les marque-pages descendent sous la barre gestuelle : moins de vide en bas.
    final tabsEnd = _tabBottom + bottomInset * 0.45;

    return SizedBox(
      height: _tabBottom + bottomInset,
      child: LayoutBuilder(
        builder: (context, constraints) {
          const margin = 12.0;
          const gap = 6.0;
          final tabWidth = (constraints.maxWidth - 2 * margin - gap * (items.length - 1)) / items.length;

          // Du plus profond au plus proche : marque-page puis la page qui le recouvre en haut.
          final layers = <Widget>[];
          for (var page = _pages; page >= 1; page--) {
            final tabIndex = page - 1;
            if (tabIndex < items.length) {
              final top = math.max(0.0, page * _strip - 10);
              layers.add(
                Positioned(
                  left: margin + tabIndex * (tabWidth + gap),
                  width: tabWidth,
                  top: top,
                  height: tabsEnd - top,
                  child: _Tab(
                    item: items[tabIndex],
                    selected: tabIndex == currentIndex,
                    badge: badges.contains(tabIndex),
                    shakeTick: tabIndex == currentIndex ? shakeTick : 0,
                    bottomPadding: bottomInset * 0.45,
                    // Partie cachée sous les pages : le contenu est centré dans la partie visible.
                    topPadding: page * _strip - top,
                    onTap: () => onSelected(tabIndex),
                  ),
                ),
              );
            }
            layers.add(
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: page * _strip,
                child: IgnorePointer(
                  child: CustomPaint(painter: _PageEdgePainter(_pageColors[page - 1], inset: page * 1.5)),
                ),
              ),
            );
          }

          return ColoredBox(
            color: background,
            child: Stack(clipBehavior: Clip.none, children: layers),
          );
        },
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.item,
    required this.selected,
    required this.badge,
    required this.shakeTick,
    required this.bottomPadding,
    required this.topPadding,
    required this.onTap,
  });

  final _TabItem item;
  final bool selected;
  final bool badge;
  final int shakeTick;
  final double bottomPadding;
  final double topPadding;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? item.color : Color.lerp(item.color, const Color(0xFFE8DCC4), 0.2)!;
    final foreground = Colors.white.withValues(alpha: selected ? 1 : 0.9);
    return Semantics(
      button: true,
      selected: selected,
      label: badge ? '${item.label}, ${tr('du nouveau t\'attend')}' : item.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: TweenAnimationBuilder<double>(
          key: ValueKey(shakeTick),
          tween: Tween(begin: shakeTick == 0 ? 1 : 0, end: 1),
          duration: const Duration(milliseconds: 420),
          builder: (context, t, child) => Transform.rotate(
            angle: BookMotion.full ? math.sin(t * math.pi * 4) * (1 - t) * 0.05 : 0,
            alignment: Alignment.topCenter,
            child: child,
          ),
          child: Stack(
          clipBehavior: Clip.none,
          fit: StackFit.expand,
          children: [
          AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          decoration: BoxDecoration(
            borderRadius: const BorderRadius.vertical(bottom: Radius.circular(20)),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color.lerp(color, Colors.black, 0.10)!, color, Color.lerp(color, Colors.white, 0.05)!],
              stops: const [0, 0.3, 1],
            ),
            boxShadow: [
              BoxShadow(
                color: BookColors.leatherDark.withValues(alpha: selected ? 0.30 : 0.16),
                blurRadius: selected ? 7 : 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          padding: EdgeInsets.only(top: topPadding + 1, bottom: bottomPadding + 5, left: 4, right: 4),
          foregroundDecoration: _StitchDecoration(Colors.white.withValues(alpha: 0.28)),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Icon(item.icon, size: 20, color: foreground),
              const SizedBox(height: 1),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  item.label.toUpperCase(),
                  maxLines: 1,
                  textScaler: TextScaler.noScaling,
                  style: GoogleFonts.nunito(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w900 : FontWeight.w800,
                    letterSpacing: 0.4,
                    color: foreground,
                  ),
                ),
              ),
            ],
          ),
        ),
          if (badge)
            Positioned(
              top: topPadding + 4,
              right: 10,
              child: const _TabBadge(),
            ),
          ],
        ),
        ),
      ),
    );
  }
}

/// Pastille rouge : quelque chose attend sur cet onglet.
class _TabBadge extends StatelessWidget {
  const _TabBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 14,
      height: 14,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0xFFD32F2F),
        border: Border.all(color: Colors.white, width: 1.6),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 2)],
      ),
    );
  }
}

/// Liseré cousu (pointillés) le long des bords du ruban.
class _StitchDecoration extends Decoration {
  const _StitchDecoration(this.color);

  final Color color;

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) => _StitchPainter(color);
}

class _StitchPainter extends BoxPainter {
  _StitchPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size;
    if (size == null) return;
    final rect = (offset & size).deflate(4);
    final path = Path()
      ..addRRect(RRect.fromRectAndCorners(
        Rect.fromLTRB(rect.left, rect.top + 6, rect.right, rect.bottom),
        bottomLeft: const Radius.circular(16),
        bottomRight: const Radius.circular(16),
      ));
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 7) {
        canvas.drawPath(metric.extractPath(d, d + 3.5), paint);
      }
    }
  }
}

/// Tranche d'une page du dessous : bord arrondi, petite ombre portée.
class _PageEdgePainter extends CustomPainter {
  _PageEdgePainter(this.color, {required this.inset});

  final Color color;
  final double inset;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = RRect.fromRectAndCorners(
      Rect.fromLTRB(inset, 0, size.width - inset, size.height),
      bottomLeft: const Radius.circular(12),
      bottomRight: const Radius.circular(12),
    );
    canvas.drawRRect(
      rect.shift(const Offset(0, 1.5)),
      Paint()
        ..color = BookColors.leatherDark.withValues(alpha: 0.22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6),
    );
    canvas.drawRRect(rect, Paint()..color = color);
    // Liseré clair : le bord de la feuille accroche la lumière.
    canvas.drawLine(
      Offset(inset + 10, size.height - 0.8),
      Offset(size.width - inset - 10, size.height - 0.8),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.35)
        ..strokeWidth = 0.8,
    );
  }

  @override
  bool shouldRepaint(_PageEdgePainter oldDelegate) => oldDelegate.color != color || oldDelegate.inset != inset;
}

/// Grand écran (site web sur ordinateur) : les marque-pages dépassent du livre sur la gauche,
/// l'un sous l'autre. Celui de l'onglet ouvert sort un peu plus.
class BookSideTabs extends StatelessWidget {
  const BookSideTabs({
    super.key,
    required this.currentIndex,
    required this.onSelected,
    this.badges = const {},
    this.shakeTick = 0,
  });

  final int currentIndex;
  final ValueChanged<int> onSelected;
  final Set<int> badges;
  final int shakeTick;

  static const width = 118.0;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      color: BookTabs.background,
      child: SafeArea(
        right: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            const SizedBox(height: 40),
            for (final (i, item) in BookTabs.items.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _SideTab(
                  item: item,
                  selected: i == currentIndex,
                  badge: badges.contains(i),
                  shakeTick: i == currentIndex ? shakeTick : 0,
                  onTap: () => onSelected(i),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SideTab extends StatelessWidget {
  const _SideTab({
    required this.item,
    required this.selected,
    required this.badge,
    required this.shakeTick,
    required this.onTap,
  });

  final _TabItem item;
  final bool selected;
  final bool badge;
  final int shakeTick;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? item.color : Color.lerp(item.color, const Color(0xFFE8DCC4), 0.2)!;
    final foreground = Colors.white.withValues(alpha: selected ? 1 : 0.9);
    return Semantics(
      button: true,
      selected: selected,
      label: badge ? '${item.label}, ${tr('du nouveau t\'attend')}' : item.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: TweenAnimationBuilder<double>(
            key: ValueKey(shakeTick),
            tween: Tween(begin: shakeTick == 0 ? 1 : 0, end: 1),
            duration: const Duration(milliseconds: 420),
            builder: (context, t, child) => Transform.rotate(
              angle: BookMotion.full ? math.sin(t * math.pi * 4) * (1 - t) * 0.05 : 0,
              alignment: Alignment.centerRight,
              child: child,
            ),
            child: Stack(
              children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              width: selected ? 106 : 92,
              height: 78,
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.horizontal(left: Radius.circular(20)),
                gradient: LinearGradient(
                  begin: Alignment.centerRight,
                  end: Alignment.centerLeft,
                  colors: [Color.lerp(color, Colors.black, 0.10)!, color, Color.lerp(color, Colors.white, 0.05)!],
                  stops: const [0, 0.3, 1],
                ),
                boxShadow: [
                  BoxShadow(
                    color: BookColors.leatherDark.withValues(alpha: selected ? 0.30 : 0.16),
                    blurRadius: selected ? 7 : 4,
                    offset: const Offset(-2, 1),
                  ),
                ],
              ),
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(item.icon, size: 22, color: foreground),
                  const SizedBox(height: 3),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      item.label.toUpperCase(),
                      maxLines: 1,
                      textScaler: TextScaler.noScaling,
                      style: GoogleFonts.nunito(
                        fontSize: 12.5,
                        fontWeight: selected ? FontWeight.w900 : FontWeight.w800,
                        letterSpacing: 0.4,
                        color: foreground,
                      ),
                    ),
                  ),
                ],
              ),
            ),
                if (badge) const Positioned(top: 8, right: 12, child: _TabBadge()),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
