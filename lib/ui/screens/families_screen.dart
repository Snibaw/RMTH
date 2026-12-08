import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' hide Family;

import '../../core/router/navigation.dart';
import '../../core/services/book_feedback.dart';
import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/library.dart';
import '../../data/models/models.dart';
import '../../state/local_store.dart';
import '../../state/providers.dart';
import '../widgets/book_dialogs.dart';
import 'package:go_router/go_router.dart';

import '../widgets/book_page.dart';
import '../widgets/papy.dart' show PapyMood;
import '../widgets/family_features.dart';
import '../widgets/memory_card.dart';
import '../widgets/ornaments.dart';
import '../widgets/paper.dart';

/// Couleurs proposées pour le dos d'un volume (gardées sur le téléphone).
const spineChoices = [
  Color(0xFF6E2F2A),
  Color(0xFF2F4A3E),
  Color(0xFF2E3F5C),
  Color(0xFF5A3D5C),
  Color(0xFF7A5230),
  Color(0xFF3F3A33),
  Color(0xFF8C4A5B),
  Color(0xFF3D6470),
];

Color spineColorOf(Family family, LocalStore store) {
  final custom = store.spineColor(family.id);
  return custom == null ? BookColors.spine(family.id) : Color(custom);
}

class FamiliesScreen extends ConsumerStatefulWidget {
  const FamiliesScreen({super.key});

  @override
  ConsumerState<FamiliesScreen> createState() => _FamiliesScreenState();
}

class _FamiliesScreenState extends ConsumerState<FamiliesScreen> {
  /// Volumes déjà vus : un livre qui n'y est pas encore « tombe » à sa place sur l'étagère.
  Set<int>? _known;

  Future<void> _createFamily() async {
    final values = await showBookTextInput(
      context,
      title: 'Un nouveau volume',
      message: 'Donne un nom à ta famille. Tu pourras ensuite y inviter tes proches.',
      fields: const [BookField(label: 'Nom de la famille', hint: 'Les Dupont')],
      confirmLabel: 'Créer',
    );
    if (values == null) return;
    await runBookAction(() => ref.read(bookActionsProvider).createFamily(values.first),
        successFallback: 'Famille créée.');
  }

  /// Évènements depuis la dernière visite (hors pages, déjà signalées par le ruban « nouveau »).
  int _newCount(WidgetRef ref) {
    final since = ref.read(localStoreProvider).previousVisit;
    final events = ref.watch(activityProvider).valueOrNull ?? const <ActivityEvent>[];
    return events.where((e) => e.kind != 'page' && (since == null || (e.createdAt?.isAfter(since) ?? false))).length;
  }

  @override
  Widget build(BuildContext context) {
    final invitations = ref.watch(invitationsProvider).valueOrNull ?? const <Invitation>[];
    final store = ref.watch(localStoreProvider);

    return AsyncBook<Library>(
      value: ref.watch(libraryProvider),
      builder: (library) {
        final known = _known;
        final fresh = known == null ? <int>{} : library.families.map((f) => f.id).toSet().difference(known);
        _known = library.families.map((f) => f.id).toSet();

        return BookPage(
          onRefresh: () => refreshBook(ref),
          children: [
            const SectionLabel('Familles', color: BookColors.rose),
            const SizedBox(height: 6),
            Text('Ta bibliothèque', style: BookText.display(size: 33)),
            const SizedBox(height: 6),
            Text('Chaque famille est un volume, écrit à plusieurs mains.', style: BookText.caption(size: 15)),
            // L'étagère d'abord, le reste en dessous.
            const OrnamentDivider(label: 'Sur l\'étagère', padding: EdgeInsets.only(top: 22, bottom: 22)),
            if (library.families.isEmpty)
              const IllustratedEmpty(
                icon: Icons.local_fire_department_outlined,
                papy: PapyMood.curious,
                text: 'Ton étagère est vide, il n\'y a qu\'une bougie. Crée le premier volume de ta famille, '
                    'ou demande à un proche de t\'inviter.',
              ),
            _Bookshelf(library: library, store: store, fresh: fresh, onCreate: _createFamily),
            if (invitations.isNotEmpty) ...[
              const OrnamentDivider(label: 'Courrier', padding: EdgeInsets.only(top: 26, bottom: 16)),
              for (final invitation in invitations) _Envelope(key: ValueKey(invitation.id), invitation: invitation),
            ],
            const SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                FilledButton.tonal(
                  onPressed: () => context.push('/familles/activite'),
                  child: Text(_newCount(ref) == 0 ? 'Quoi de neuf ?' : 'Quoi de neuf ? (${_newCount(ref)})'),
                ),
                OutlinedButton.icon(
                  onPressed: () => joinFamilyWithCode(context, ref),
                  icon: const Icon(Icons.group_add_outlined, size: 19),
                  label: const Text('Rejoindre avec un code'),
                ),
              ],
            ),
            BirthdaysCard(library: library),
            const SizedBox(height: 8),
            _ReaderNumberNote(me: library.me),
          ],
        );
      },
    );
  }
}

/// Une invitation arrive dans une enveloppe fermée. Au toucher, le cachet se brise,
/// le rabat s'ouvre et la lettre glisse vers le haut.
class _Envelope extends ConsumerStatefulWidget {
  const _Envelope({super.key, required this.invitation});

  final Invitation invitation;

  @override
  ConsumerState<_Envelope> createState() => _EnvelopeState();
}

class _EnvelopeState extends ConsumerState<_Envelope> with SingleTickerProviderStateMixin {
  late final AnimationController _open = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  void _unseal() {
    if (_open.value > 0) return;
    BookFeedback.play(BookSound.envelope);
    BookFeedback.light();
    if (BookMotion.none) {
      _open.value = 1;
    } else {
      _open.forward();
    }
  }

  @override
  Widget build(BuildContext context) {
    final actions = ref.read(bookActionsProvider);
    final invitation = widget.invitation;
    final inviter = invitation.inviter.fullName.isEmpty ? 'Un proche' : invitation.inviter.fullName;

    final letter = PaperSheet(
      color: const Color(0xFFFFFCF4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('UNE LETTRE POUR TOI', style: BookText.label(size: 10.5)),
          const SizedBox(height: 6),
          Text.rich(
            TextSpan(
              style: BookText.body(size: 16),
              children: [
                TextSpan(text: inviter, style: const TextStyle(fontWeight: FontWeight.w700)),
                const TextSpan(text: ' t\'invite à rejoindre '),
                TextSpan(text: '« ${invitation.familyName} »', style: const TextStyle(fontStyle: FontStyle.italic)),
                const TextSpan(text: '.'),
              ],
            ),
          ),
          if (invitation.createdAt != null)
            Text('Postée ${relativeFrenchDate(invitation.createdAt)}', style: BookText.caption(size: 13)),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            children: [
              TextButton(
                onPressed: () => runBookAction(() => actions.declineInvitation(invitation.id),
                    successFallback: 'Invitation refusée.'),
                child: const Text('Refuser'),
              ),
              FilledButton(
                onPressed: () async {
                  final ok = await runBookAction(
                    () => actions.acceptInvitation(invitation.id),
                    successFallback: 'Bienvenue dans la famille ! Son livre est sur ton étagère.',
                  );
                  if (ok) BookFeedback.play(BookSound.chime);
                },
                child: const Text('Accepter'),
              ),
            ],
          ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: AnimatedBuilder(
        animation: _open,
        builder: (context, _) {
          final v = _open.value;
          final flap = Curves.easeOut.transform((v / 0.45).clamp(0.0, 1.0));
          final slide = Curves.easeOutBack.transform(((v - 0.4) / 0.6).clamp(0.0, 1.0));
          if (v >= 1) return letter;
          return GestureDetector(
            onTap: _unseal,
            child: SizedBox(
              height: 150 + slide * 80,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.bottomCenter,
                children: [
                  // La lettre qui sort de l'enveloppe.
                  Positioned(
                    left: 18,
                    right: 18,
                    bottom: 40 + slide * 70,
                    child: Opacity(
                      opacity: v > 0.35 ? 1 : 0,
                      child: Container(
                        height: 110,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFCF4),
                          borderRadius: BorderRadius.circular(3),
                          border: Border.all(color: BookColors.line),
                        ),
                        padding: const EdgeInsets.all(12),
                        child: Text('« ${invitation.familyName} »', style: BookText.hand(size: 24)),
                      ),
                    ),
                  ),
                  // Corps de l'enveloppe.
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: 140,
                    child: CustomPaint(painter: _EnvelopePainter(flap)),
                  ),
                  if (v < 0.2)
                    Positioned(
                      bottom: 62,
                      child: Transform.scale(
                        scale: 1 + v * 2,
                        child: Opacity(
                          opacity: 1 - v * 5,
                          child: const WaxSeal(
                              size: 44,
                              color: BookColors.seal,
                              child: Icon(Icons.favorite, size: 18, color: Colors.white)),
                        ),
                      ),
                    ),
                  if (v == 0)
                    Positioned(
                      bottom: 12,
                      child: Text(
                        'Une lettre de ${inviter.split('@').first} · touche pour l\'ouvrir',
                        style: BookText.hand(size: 18, color: BookColors.inkSoft),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _EnvelopePainter extends CustomPainter {
  _EnvelopePainter(this.flap);

  /// 0 = rabat fermé, 1 = rabat ouvert vers le haut.
  final double flap;

  @override
  void paint(Canvas canvas, Size size) {
    const paper = Color(0xFFF2E3C4);
    final shade = Color.lerp(paper, BookColors.leatherDark, 0.12)!;
    final rect = Offset.zero & size;
    canvas.drawShadow(Path()..addRect(rect), Colors.black, 4, false);
    canvas.drawRect(rect, Paint()..color = paper);
    // Plis du dessous.
    final sides = Path()
      ..moveTo(0, size.height)
      ..lineTo(size.width / 2, size.height * 0.45)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(sides, Paint()..color = shade);
    canvas.drawPath(
      sides,
      Paint()
        ..color = BookColors.paperEdge
        ..style = PaintingStyle.stroke,
    );
    // Rabat : pointe vers le bas, puis retourné vers le haut.
    final tipY = size.height * 0.62 * (1 - 2 * flap);
    final top = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width / 2, tipY)
      ..lineTo(size.width, 0)
      ..close();
    canvas.drawPath(top, Paint()..color = flap > 0.5 ? shade : Color.lerp(paper, Colors.white, 0.2)!);
    canvas.drawPath(
      top,
      Paint()
        ..color = BookColors.paperEdge
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_EnvelopePainter oldDelegate) => oldDelegate.flap != flap;
}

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
              Text('Couleur du dos', style: BookText.label(size: 11.5, color: BookColors.inkSoft)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final (i, c) in spineChoices.indexed)
                    Semantics(
                      button: true,
                      selected: spineColorOf(family, store) == c,
                      label: 'Couleur ${i + 1}',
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
                    label: const Text('Ranger à gauche'),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () {
                      _move(family, 1);
                      Navigator.pop(context);
                    },
                    icon: const Icon(Icons.chevron_right_rounded),
                    label: const Text('Ranger à droite'),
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
                  label: const Text('Ouvrir ce volume'),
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
                        child: Text(r.isEven ? '🪴' : '🕯️',
                            style: const TextStyle(fontSize: 34), textScaler: TextScaler.noScaling),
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
      label: 'Famille ${family.name}, ${widget.pages} pages${widget.hasNews ? ', avec des nouveautés' : ''}',
      hint: 'Appui long pour plus d\'options',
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
      label: 'Créer une famille',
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
                        'Nouvelle famille',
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
                  const TextSpan(text: 'Ton code lecteur est '),
                  TextSpan(
                    text: me.readerCode,
                    style: const TextStyle(fontWeight: FontWeight.w700, color: BookColors.ink),
                  ),
                  const TextSpan(text: '. Donne-le à un proche (ou montre-lui ta carte) pour qu\'il t\'invite.'),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: 'Copier le code',
            icon: const Icon(Icons.copy_rounded, size: 20, color: BookColors.inkSoft),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: me.readerCode));
              showBookToast('Code copié.');
            },
          ),
        ],
      ),
    );
  }
}
