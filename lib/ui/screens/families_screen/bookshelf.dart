part of '../families_screen.dart';

// L'étagère des familles : dos de livres, serre-livres, planche en bois.

/// Les familles rangées comme des livres sur une étagère en bois, avec serre-livres.
class _Bookshelf extends ConsumerWidget {
  const _Bookshelf({required this.library, required this.store, required this.fresh, required this.onCreate});

  final Library library;
  final LocalStore store;
  final Set<int> fresh;
  final VoidCallback onCreate;

  static const _gap = 8.0;

  /// Épaisseur du dos selon le nombre de pages : un volume neuf est fin, un volume riche est gros.
  static double widthFor(int pages) => 44 + math.min(pages, 60) * 0.6;

  List<Family> _ordered() {
    final order = store.shelfOrder;
    final list = [...library.families];
    list.sort((a, b) {
      final ia = order.indexOf(a.id);
      final ib = order.indexOf(b.id);
      return (ia < 0 ? 999 + a.id : ia).compareTo(ib < 0 ? 999 + b.id : ib);
    });
    return list;
  }

  void _move(Family family, int delta) {
    final ids = _ordered().map((f) => f.id).toList();
    final i = ids.indexOf(family.id);
    final j = (i + delta).clamp(0, ids.length - 1);
    if (i == j) return;
    ids
      ..removeAt(i)
      ..insert(j, family.id);
    store.setShelfOrder(ids);
  }

  Future<void> _peek(BuildContext context, Family family) async {
    BookFeedback.light();
    final pages = library.pagesInFamily(family.id);
    final last = library.lastActivityIn(family.id);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: BookColors.paperLight,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 18, 24, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(family.name, style: BookText.display(size: 26)),
              const SizedBox(height: 4),
              Text(
                '${pluralize(family.members.length, 'membre')} · ${pluralize(pages, 'page')}'
                '${last == null ? '' : ' · dernière page ${relativeFrenchDate(last)}'}',
                style: BookText.caption(size: 15),
              ),
              const SizedBox(height: 16),
              Text(tr('Couleur du dos'), style: BookText.label(size: 11.5, color: BookColors.inkSoft)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final (i, c) in spineChoices.indexed)
                    Semantics(
                      button: true,
                      selected: spineColorOf(family, store) == c,
                      label: tr('Couleur {0}', [i + 1]),
                      child: GestureDetector(
                        onTap: () {
                          store.setSpineColor(family.id, c.toARGB32());
                          Navigator.pop(context);
                        },
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: c,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: spineColorOf(family, store) == c ? BookColors.gold : Colors.white,
                              width: 3,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  TextButton.icon(
                    onPressed: () {
                      _move(family, -1);
                      Navigator.pop(context);
                    },
                    icon: const Icon(Icons.chevron_left_rounded),
                    label: Text(tr('Ranger à gauche')),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () {
                      _move(family, 1);
                      Navigator.pop(context);
                    },
                    icon: const Icon(Icons.chevron_right_rounded),
                    label: Text(tr('Ranger à droite')),
                  ),
                ],
              ),
              Center(
                child: FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    context.openFamily(family.id);
                  },
                  icon: const Icon(Icons.menu_book_rounded),
                  label: Text(tr('Ouvrir ce volume')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final families = _ordered();
    final books = <(double, Widget)>[
      for (final family in families)
        (
          widthFor(library.pagesInFamily(family.id)),
          _Spine(
            family: family,
            pages: library.pagesInFamily(family.id),
            color: spineColorOf(family, store),
            hasNews: library
                .latestAnswers(familyId: family.id, limit: 50)
                .any((a) => a.userId != library.me.id && isNewAnswer(a, store)),
            dropIn: fresh.contains(family.id),
            onLongPress: () => _peek(context, family),
          ),
        ),
      (54.0, _NewSpine(onTap: onCreate)),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth - 16 - 40;
        final rows = <List<(double, Widget)>>[[]];
        var used = 0.0;
        for (final book in books) {
          if (used + book.$1 + _gap > available && rows.last.isNotEmpty) {
            rows.add([]);
            used = 0;
          }
          rows.last.add(book);
          used += book.$1 + _gap;
        }
        return Column(
          children: [
            for (var r = 0; r < rows.length; r++) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final book in rows[r]) Padding(padding: const EdgeInsets.only(right: _gap), child: book.$2),
                    const Spacer(),
                    // Serre-livres, et une petite bougie ou une plante quand il reste de la place.
                    if (available - rows[r].fold<double>(0, (s, b) => s + b.$1 + _gap) > 70)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: CustomPaint(
                          size: const Size(36, 46),
                          painter: r.isEven ? const _PlantPainter() : const _CandlePainter(),
                        ),
                      ),
                    const _Bookend(),
                  ],
                ),
              ),
              const ShelfBoard(),
              const SizedBox(height: 26),
            ],
          ],
        );
      },
    );
  }
}

/// Petite plante en pot, dessinée (et non un emoji) : le pot repose exactement sur la planche,
/// identique sur tous les téléphones et sur le site.
class _PlantPainter extends CustomPainter {
  const _PlantPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    // Feuilles : ovales inclinés qui partent du centre du pot.
    final base = Offset(w / 2, h * 0.58);
    final dark = Paint()..color = const Color(0xFF5E8A57);
    final light = Paint()..color = BookColors.sage;
    void leaf(double angle, double length, Paint paint) {
      canvas.save();
      canvas.translate(base.dx, base.dy);
      canvas.rotate(angle);
      canvas.drawOval(Rect.fromCenter(center: Offset(0, -length / 2), width: length * 0.42, height: length), paint);
      canvas.restore();
    }

    leaf(-1.05, h * 0.42, dark);
    leaf(1.05, h * 0.42, dark);
    leaf(-0.55, h * 0.5, light);
    leaf(0.55, h * 0.5, light);
    leaf(0, h * 0.56, dark);
    // Pot en terre cuite, plus large en haut, avec un rebord.
    final top = h * 0.56;
    final pot = Path()
      ..moveTo(w * 0.2, top)
      ..lineTo(w * 0.8, top)
      ..lineTo(w * 0.7, h)
      ..lineTo(w * 0.3, h)
      ..close();
    canvas.drawPath(pot, Paint()..color = BookColors.terracotta);
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.5, top)
        ..lineTo(w * 0.8, top)
        ..lineTo(w * 0.7, h)
        ..lineTo(w * 0.5, h)
        ..close(),
      Paint()..color = Colors.black.withValues(alpha: 0.08),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.14, top - 2, w * 0.72, h * 0.12), const Radius.circular(2)),
      Paint()..color = const Color(0xFFC07A55),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Petite bougie sur son bougeoir, dessinée elle aussi.
class _CandlePainter extends CustomPainter {
  const _CandlePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    // Bougeoir en laiton (soucoupe), posé sur la planche.
    canvas.drawOval(Rect.fromLTWH(w * 0.12, h - 7, w * 0.76, 7), Paint()..color = BookColors.gold);
    canvas.drawRect(Rect.fromLTWH(w * 0.32, h - 9, w * 0.36, 4), Paint()..color = const Color(0xFFB07F57));
    // Cire.
    final wax = Rect.fromLTWH(w * 0.36, h * 0.34, w * 0.28, h - 9 - h * 0.34);
    canvas.drawRRect(RRect.fromRectAndRadius(wax, const Radius.circular(2)), Paint()..color = BookColors.paperLight);
    canvas.drawRect(Rect.fromLTWH(wax.center.dx, wax.top, wax.width / 2, wax.height),
        Paint()..color = Colors.black.withValues(alpha: 0.06));
    // Mèche et flamme.
    canvas.drawLine(Offset(w / 2, wax.top), Offset(w / 2, wax.top - 3),
        Paint()
          ..color = BookColors.ink
          ..strokeWidth = 1.2);
    final flame = Path()
      ..moveTo(w / 2, h * 0.06)
      ..quadraticBezierTo(w * 0.66, h * 0.2, w / 2, wax.top - 2)
      ..quadraticBezierTo(w * 0.34, h * 0.2, w / 2, h * 0.06)
      ..close();
    canvas.drawCircle(Offset(w / 2, h * 0.2), w * 0.24, Paint()..color = BookColors.ochre.withValues(alpha: 0.18));
    canvas.drawPath(flame, Paint()..color = BookColors.ochre);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _Bookend extends StatelessWidget {
  const _Bookend();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 16,
      height: 70,
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF8E8A84), Color(0xFFBDB8B0), Color(0xFF7C7871)]),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 3, offset: const Offset(-1, 1))],
      ),
    );
  }
}

class _Spine extends StatefulWidget {
  const _Spine({
    required this.family,
    required this.pages,
    required this.color,
    required this.hasNews,
    required this.dropIn,
    required this.onLongPress,
  });

  final Family family;
  final int pages;
  final Color color;
  final bool hasNews;
  final bool dropIn;
  final VoidCallback onLongPress;

  @override
  State<_Spine> createState() => _SpineState();
}

class _SpineState extends State<_Spine> with SingleTickerProviderStateMixin {
  /// Le livre glisse vers l'avant puis s'ouvre au toucher.
  late final AnimationController _pull = AnimationController(vsync: this, duration: const Duration(milliseconds: 260));

  @override
  void dispose() {
    _pull.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    BookFeedback.tap();
    if (BookMotion.full) await _pull.forward();
    if (!mounted) return;
    context.openFamily(widget.family.id);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (mounted) _pull.value = 0;
  }

  @override
  Widget build(BuildContext context) {
    final family = widget.family;
    final height = 150.0 + (family.id * 37) % 42;
    final width = _Bookshelf.widthFor(widget.pages);
    // Patine : un volume ancien a un cuir un peu passé et des coins plus arrondis.
    final ageDays = daysSince(family.createdAt) ?? 0;
    final wear = (ageDays / 365).clamp(0.0, 1.0);
    final color = Color.lerp(widget.color, const Color(0xFF8A7B6A), wear * 0.25)!;
    final gilt = Color.lerp(BookColors.goldLight, const Color(0xFFBFAF95), wear * 0.6)!;

    Widget spine = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.vertical(top: Radius.circular(3 + wear * 5)),
        gradient: LinearGradient(
          colors: [
            Color.lerp(color, Colors.black, 0.35)!,
            Color.lerp(color, Colors.white, 0.1)!,
            color,
            Color.lerp(color, Colors.black, 0.4)!,
          ],
          stops: const [0, 0.3, 0.7, 1],
        ),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 4, offset: const Offset(2, 0))],
      ),
      child: Column(
        children: [
          const SizedBox(height: 12),
          _GoldBand(color: gilt),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: RotatedBox(
                quarterTurns: 3,
                child: Center(
                  child: Text(
                    family.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textScaler: TextScaler.noScaling,
                    style: BookText.heading(size: 18, color: gilt),
                  ),
                ),
              ),
            ),
          ),
          _GoldBand(color: gilt),
          const SizedBox(height: 6),
          Text(
            '${widget.pages} p.',
            textScaler: TextScaler.noScaling,
            style: BookText.label(size: 9, color: gilt).copyWith(letterSpacing: 0.5),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );

    spine = Hero(tag: 'family-${family.id}', child: Material(type: MaterialType.transparency, child: spine));

    // Un livre avec des nouveautés dépasse un peu de l'étagère, avec un signet qui pointe.
    final body = Stack(
      clipBehavior: Clip.none,
      children: [
        spine,
        if (widget.hasNews)
          Positioned(top: -16, left: width * 0.6, child: const BookmarkRibbon(height: 26, color: BookColors.rose)),
      ],
    );

    Widget result = AnimatedBuilder(
      animation: _pull,
      child: body,
      builder: (context, child) => Transform.translate(
        offset: Offset(0, -(widget.hasNews ? 8 : 0) - _pull.value * 14),
        child: Transform.scale(scale: 1 + _pull.value * 0.06, child: child),
      ),
    );

    if (widget.dropIn && BookMotion.full) {
      result = TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 700),
        curve: Curves.bounceOut,
        builder: (context, v, child) => Transform.translate(offset: Offset(0, -120 * (1 - v)), child: child),
        child: result,
      );
    }

    return Semantics(
      button: true,
      label: tr('Famille {0}, {1} pages{2}', [family.name, widget.pages, widget.hasNews ? tr(', avec des nouveautés') : '']),
      hint: tr('Appui long pour plus d\'options'),
      child: GestureDetector(onTap: _open, onLongPress: widget.onLongPress, child: result),
    );
  }
}

class _GoldBand extends StatelessWidget {
  const _GoldBand({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(height: 1.2, color: color.withValues(alpha: 0.8)),
        const SizedBox(height: 3),
        Container(height: 1.2, color: color.withValues(alpha: 0.8)),
      ],
    );
  }
}

class _NewSpine extends StatelessWidget {
  const _NewSpine({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tr('Créer une famille'),
      child: GestureDetector(
        onTap: onTap,
        child: CustomPaint(
          painter: _DashedBorderPainter(),
          child: SizedBox(
            width: 54,
            height: 160,
            child: Column(
              children: [
                const SizedBox(height: 14),
                const Icon(Icons.add_rounded, color: BookColors.inkSoft),
                Expanded(
                  child: RotatedBox(
                    quarterTurns: 3,
                    child: Center(
                      child: Text(
                        tr('Nouvelle famille'),
                        maxLines: 1,
                        textScaler: TextScaler.noScaling,
                        style: BookText.caption(size: 15),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = BookColors.inkFaint
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(3)));
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 9) {
        canvas.drawPath(metric.extractPath(d, d + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter oldDelegate) => false;
}

/// Planche de l'étagère, avec son veinage (aussi sous les auteurs d'une famille).
class ShelfBoard extends StatelessWidget {
  const ShelfBoard();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 14,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(2),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.28), blurRadius: 8, offset: const Offset(0, 5))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: CustomPaint(painter: _WoodPainter(), size: const Size(double.infinity, 14)),
      ),
    );
  }
}

class _WoodPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF9A6B45), Color(0xFF6E4429), Color(0xFF4F2F1C)],
        ).createShader(rect),
    );
    final random = math.Random(5);
    final grain = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7;
    for (var i = 0; i < 9; i++) {
      final y = random.nextDouble() * size.height;
      grain.color = const Color(0xFF3E2414).withValues(alpha: 0.18 + random.nextDouble() * 0.15);
      final path = Path()..moveTo(0, y);
      for (var x = 0.0; x < size.width; x += 40) {
        path.quadraticBezierTo(
            x + 20, y + (random.nextDouble() - 0.5) * 3, x + 40, y + (random.nextDouble() - 0.5) * 2);
      }
      canvas.drawPath(path, grain);
    }
  }

  @override
  bool shouldRepaint(_WoodPainter oldDelegate) => false;
}

class _ReaderNumberNote extends StatelessWidget {
  const _ReaderNumberNote({required this.me});

  final Person me;

  @override
  Widget build(BuildContext context) {
    return PaperSheet(
      padding: const EdgeInsets.fromLTRB(18, 12, 8, 12),
      child: Row(
        children: [
          const Icon(Icons.badge_outlined, color: BookColors.gold),
          const SizedBox(width: 12),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: BookText.body(size: 15, color: BookColors.inkSoft),
                children: [
                  TextSpan(text: tr('Ton code lecteur est ')),
                  TextSpan(
                    text: me.readerCode,
                    style: const TextStyle(fontWeight: FontWeight.w700, color: BookColors.ink),
                  ),
                  TextSpan(text: tr('. Donne-le à un proche (ou montre-lui ta carte) pour qu\'il t\'invite.')),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: tr('Copier le code'),
            icon: const Icon(Icons.copy_rounded, size: 20, color: BookColors.inkSoft),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: me.readerCode));
              showBookToast(tr('Code copié.'));
            },
          ),
        ],
      ),
    );
  }
}
