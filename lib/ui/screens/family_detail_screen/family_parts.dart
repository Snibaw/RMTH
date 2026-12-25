part of '../family_detail_screen.dart';

// Morceaux de la page famille : couverture, arbre, étagère des auteurs, membres.

/// La couverture du volume (partagée avec le dos du livre sur l'étagère).
class _Cover extends StatelessWidget {
  const _Cover({required this.family, required this.color});

  final Family family;
  final Color color;

  @override
  Widget build(BuildContext context) {
    const gilt = BookColors.goldLight;
    return Center(
      child: Hero(
        tag: 'family-${family.id}',
        child: Material(
          type: MaterialType.transparency,
          child: Container(
            width: 230,
            height: 150,
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.horizontal(right: Radius.circular(8), left: Radius.circular(3)),
              gradient: LinearGradient(colors: [Color.lerp(color, Colors.black, 0.35)!, color, Color.lerp(color, Colors.white, 0.08)!]),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 10, offset: const Offset(3, 5))],
            ),
            padding: const EdgeInsets.all(10),
            child: DecoratedBox(
              decoration: BoxDecoration(border: Border.all(color: gilt.withValues(alpha: 0.6))),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(tr('LE LIVRE DE LA FAMILLE'), style: BookText.label(size: 9.5, color: gilt).copyWith(letterSpacing: 2)),
                      const SizedBox(height: 8),
                      Text(
                        family.name,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textScaler: TextScaler.noScaling,
                        style: BookText.display(size: 30, color: gilt),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FamilyChapterProgress extends StatelessWidget {
  const _FamilyChapterProgress({required this.title, required this.done, required this.total, required this.color});

  final String title;
  final int done;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(title, style: BookText.body(size: 15))),
              Text('$done/$total', style: BookText.caption(size: 13.5)),
            ],
          ),
          const SizedBox(height: 4),
          RibbonProgress(value: total == 0 ? 0 : done / total, color: color),
        ],
      ),
    );
  }
}

/// Les membres dessinés en branches, du plus ancien au plus récent arrivé.
class _FamilyTree extends StatelessWidget {
  const _FamilyTree({required this.family});

  final Family family;

  @override
  Widget build(BuildContext context) {
    final members = [...family.members]
      ..sort((a, b) => (a.joinedAt ?? DateTime(2000)).compareTo(b.joinedAt ?? DateTime(2000)));
    const rowHeight = 64.0;
    return SizedBox(
      height: members.length * rowHeight + 20,
      child: Stack(
        children: [
          Positioned.fill(child: CustomPaint(painter: _TreePainter(members.length, rowHeight))),
          for (var i = 0; i < members.length; i++)
            Positioned(
              top: 10 + i * rowHeight,
              left: i.isEven ? null : 0,
              right: i.isEven ? 0 : null,
              width: MediaQuery.sizeOf(context).width / 2 - 50,
              child: Row(
                mainAxisAlignment: i.isEven ? MainAxisAlignment.start : MainAxisAlignment.end,
                children: [
                  if (i.isEven) PersonAvatar(person: members[i], size: 40),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: i.isEven ? CrossAxisAlignment.start : CrossAxisAlignment.end,
                      children: [
                        Text(members[i].displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: BookText.body(size: 14.5)),
                        if (members[i].joinedAt != null)
                          Text(formatFrenchDate(members[i].joinedAt), style: BookText.caption(size: 12)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (i.isOdd) PersonAvatar(person: members[i], size: 40),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _TreePainter extends CustomPainter {
  _TreePainter(this.count, this.rowHeight);

  final int count;
  final double rowHeight;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final trunk = Paint()
      ..color = const Color(0xFF9A7B5C)
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawLine(Offset(cx, 0), Offset(cx, size.height), trunk);
    final branch = Paint()
      ..color = const Color(0xFF9A7B5C)
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final leaf = Paint()..color = BookColors.sage.withValues(alpha: 0.8);
    for (var i = 0; i < count; i++) {
      final y = 30 + i * rowHeight;
      final dir = i.isEven ? 1 : -1;
      final end = Offset(cx + dir * 40, y);
      canvas.drawPath(Path()..moveTo(cx, y + 14)..quadraticBezierTo(cx + dir * 14, y, end.dx, end.dy), branch);
      canvas.drawOval(Rect.fromCenter(center: Offset(cx + dir * 22, y + 2), width: 12, height: 7), leaf);
    }
  }

  @override
  bool shouldRepaint(_TreePainter oldDelegate) => oldDelegate.count != count;
}

/// Les membres rangés en livres, sur autant de planches que nécessaire. Le dernier volume,
/// en pointillés, sert à inviter un proche.
class _AuthorsStrip extends StatelessWidget {
  const _AuthorsStrip({
    required this.family,
    required this.library,
    required this.selected,
    required this.onSelect,
    required this.onInvite,
    required this.myPagesFrom,
  });

  static const _gap = 5.0;
  static const _side = 10.0;

  final Family family;
  final Library library;

  /// Pages de son propre volume au dernier passage (il s'épaissit en s'animant depuis cette valeur).
  final int myPagesFrom;
  final UserId? selected;
  final ValueChanged<UserId> onSelect;
  final VoidCallback onInvite;

  @override
  Widget build(BuildContext context) {
    // Chaque auteur est un volume sur une petite étagère : plus il a raconté, plus il est épais.
    final members = [...family.members]..sort((a, b) => library.pagesWrittenBy(b.id).compareTo(library.pagesWrittenBy(a.id)));
    // Une grande famille occupe plusieurs planches : personne n'est caché sur le côté.
    final books = <(double, Widget)>[
      for (final member in members)
        (
          _AuthorVolume.widthFor(library.pagesWrittenBy(member.id)) + _gap,
          Padding(
            padding: const EdgeInsets.only(right: _gap),
            child: _AuthorVolume(
              key: ValueKey(member.id),
              member: member,
              pages: library.pagesWrittenBy(member.id),
              pagesFrom: member.id == library.me.id ? myPagesFrom : null,
              selected: member.id == selected,
              dimmed: selected != null && member.id != selected,
              onTap: () => onSelect(member.id),
            ),
          ),
        ),
      (_InviteVolume.width, _InviteVolume(onTap: onInvite)),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        // Un peu de marge en plus : un livre qui s'épaissit dépasse sa largeur un court instant.
        final rows = shelfRows(books, (book) => book.$1, constraints.maxWidth - 2 * _side - 8);
        return Column(
          children: [
            for (final (i, row) in rows.indexed) ...[
              SizedBox(height: i == 0 ? 14 : 28),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: _side),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [for (final book in row) book.$2],
                ),
              ),
              const ShelfBoard(),
            ],
          ],
        );
      },
    );
  }
}

/// Le volume d'un auteur : cuir de sa couleur, filets dorés, son portrait en médaillon,
/// son prénom sur la tranche et son nombre de pages en bas.
class _AuthorVolume extends StatelessWidget {
  const _AuthorVolume({
    super.key,
    required this.member,
    required this.pages,
    this.pagesFrom,
    required this.selected,
    required this.dimmed,
    required this.onTap,
  });

  final Person member;
  final int pages;
  final int? pagesFrom;

  /// Épaisseur du volume : il s'épaissit à chaque page, jusqu'à 150 pages.
  static double widthFor(int pages) => 34 + math.min(pages, 150) * 0.36;
  final bool selected;
  final bool dimmed;
  final VoidCallback onTap;

  static int _hash(String text) {
    var h = 0;
    for (final unit in text.codeUnits) {
      h = (h * 31 + unit) & 0x7fffffff;
    }
    return h;
  }

  @override
  Widget build(BuildContext context) {
    final h = _hash(member.id);
    final color = BookColors.spinePalette[h % BookColors.spinePalette.length];
    final rank = WriterRank.indexFor(pages);
    final height = 158.0 + h % 30;
    const gilt = BookColors.goldLight;
    final name = member.firstname.isNotEmpty ? member.firstname : member.displayName;

    Widget band() => Container(
          margin: const EdgeInsets.symmetric(horizontal: 6),
          height: 5,
          decoration: const BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: gilt, width: 1))),
        );

    return Semantics(
      button: true,
      selected: selected,
      label: '$name, ${pluralize(pages, 'page')}, ${WriterRank.nameFor(pages)}',
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: dimmed ? 0.5 : 1,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: widthFor(pagesFrom ?? pages), end: widthFor(pages)),
            duration: BookMotion.scaled(const Duration(milliseconds: 1400)),
            curve: Curves.elasticOut,
            builder: (context, width, child) => AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            // Le volume choisi sort un peu de l'étagère.
            transform: Matrix4.translationValues(0, selected ? -14 : 0, 0),
            width: width,
            height: height,
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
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
                const SizedBox(height: 10),
                band(),
                const SizedBox(height: 8),
                Container(
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: gilt, width: 1.6)),
                  child: PersonAvatar(person: member, size: 28),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: RotatedBox(
                      quarterTurns: 3,
                      // Un prénom long est écrit plus petit plutôt que coupé.
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          name,
                          maxLines: 1,
                          textScaler: TextScaler.noScaling,
                          style: BookText.heading(size: 17, color: gilt),
                        ),
                      ),
                    ),
                  ),
                ),
                // Une dorure de plus à chaque rang d'écrivain.
                for (var i = 0; i < rank; i++) ...[band(), const SizedBox(height: 3)],
                Text(
                  '$pages p.',
                  textScaler: TextScaler.noScaling,
                  style: BookText.label(size: 9, color: gilt).copyWith(letterSpacing: 0.5),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
          ),
        ),
      ),
    );
  }
}

/// Volume en pointillés au bout de l'étagère : inviter un proche.
class _InviteVolume extends StatelessWidget {
  const _InviteVolume({required this.onTap});

  /// Largeur avec sa marge à gauche.
  static const width = 48.0;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tr('Inviter un proche'),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 130,
          margin: const EdgeInsets.only(left: 4),
          decoration: BoxDecoration(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
            border: Border.all(color: BookColors.gold, width: 1.4),
            color: BookColors.paperLight.withValues(alpha: 0.5),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.person_add_alt_1_rounded, color: BookColors.gold, size: 22),
              SizedBox(height: 6),
              RotatedBox(
                quarterTurns: 3,
                child: Text(tr('Inviter'), style: TextStyle(color: BookColors.gold, fontSize: 13)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({required this.member, required this.pages, required this.role, required this.onOpen, this.relation});

  final Person member;
  final int pages;
  final String role;
  final String? relation;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final joined = member.joinedAt == null ? '' : tr(' · arrivé·e le {0}', [formatFrenchDate(member.joinedAt)]);
    return InkWell(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: [
            PersonAvatar(person: member, size: 42),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    [
                      member.displayName,
                      if (role != 'member') roleLabels[role] ?? role,
                      if (member.isManaged) tr('livre tenu par la famille'),
                      if (relation != null) relation!.toLowerCase(),
                    ].join('  ·  '),
                    style: BookText.body(size: 16.5).copyWith(fontWeight: FontWeight.w600),
                  ),
                  Text('${pluralize(pages, 'page')}$joined', style: BookText.caption(size: 13.5)),
                ],
              ),
            ),
            const Icon(Icons.more_horiz_rounded, color: BookColors.inkFaint),
          ],
        ),
      ),
    );
  }
}
