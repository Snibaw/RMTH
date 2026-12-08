import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' hide Family;
import 'package:go_router/go_router.dart';

import '../../core/router/navigation.dart';
import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/library.dart';
import '../../data/models/models.dart';
import '../../core/services/book_feedback.dart';
import '../../state/local_store.dart';
import '../../state/providers.dart';
import 'families_screen.dart' show spineColorOf;
import 'home_screen.dart' show RibbonProgress;
import '../widgets/avatars.dart';
import '../widgets/book_dialogs.dart';
import '../widgets/book_page.dart';
import '../widgets/family_features.dart';
import '../widgets/memory_card.dart';
import '../widgets/ornaments.dart';

class FamilyDetailScreen extends ConsumerStatefulWidget {
  const FamilyDetailScreen({super.key, required this.familyId});

  final int familyId;

  @override
  ConsumerState<FamilyDetailScreen> createState() => _FamilyDetailScreenState();
}

class _FamilyDetailScreenState extends ConsumerState<FamilyDetailScreen> {
  /// Auteur dont on affiche les souvenirs (null = toute la famille).
  UserId? _author;
  int _limit = 20;

  /// Inviter : scanner la carte de lecteur d'un proche, ou saisir son code.
  Future<void> _invite(Family family) async {
    final how = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      backgroundColor: BookColors.paperLight,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Text('Inviter un proche dans « ${family.name} »', style: BookText.heading(size: 20)),
            ),
            ListTile(
              leading: const Icon(Icons.qr_code_scanner_rounded, color: BookColors.leather),
              title: Text('Scanner sa carte de lecteur', style: BookText.body()),
              subtitle: Text('Le QR code de sa page Réglages › Ma carte', style: BookText.caption(size: 13.5)),
              onTap: () => Navigator.pop(context, 'scan'),
            ),
            ListTile(
              leading: const Icon(Icons.dialpad_rounded, color: BookColors.leather),
              title: Text('Saisir son code lecteur', style: BookText.body()),
              onTap: () => Navigator.pop(context, 'type'),
            ),
            ListTile(
              leading: const Icon(Icons.ios_share_rounded, color: BookColors.leather),
              title: Text('Envoyer le code de la famille', style: BookText.body()),
              subtitle: Text('Par message : il suffit de le saisir dans l\'app', style: BookText.caption(size: 13.5)),
              onTap: () => Navigator.pop(context, 'code'),
            ),
          ],
        ),
      ),
    );
    if (how == null || !mounted) return;
    if (how == 'code') {
      await showFamilyCode(context, ref, family);
      return;
    }
    String? code;
    if (how == 'scan') {
      code = await context.push<String>('/scanner');
    } else {
      code = await _askCode();
    }
    if (code == null || code.isEmpty) return;
    await runBookAction(
      () => ref.read(bookActionsProvider).inviteToFamily(family.id, code!),
      successFallback: 'Invitation envoyée.',
    );
  }

  Future<String?> _askCode() async {
    final values = await showBookTextInput(
      context,
      title: 'Inviter un proche',
      message: 'Saisis son code lecteur : il est inscrit sur sa page Profil.',
      fields: const [BookField(label: 'Code lecteur', hint: 'Ex. K7PM3Q')],
      confirmLabel: 'Envoyer l\'invitation',
    );
    return values?.first.replaceAll(' ', '').toUpperCase();
  }

  Future<void> _leave(Family family) async {
    final confirmed = await showBookConfirm(
      context,
      title: 'Quitter « ${family.name} » ?',
      message: 'Tu ne verras plus les souvenirs écrits par cette famille.',
      confirmLabel: 'Quitter',
      destructive: true,
    );
    if (!confirmed) return;
    final success = await runBookAction(
      () => ref.read(bookActionsProvider).leaveFamily(family.id),
      successFallback: 'Tu as quitté la famille.',
    );
    if (success && mounted) context.pop();
  }

  /// Liste complète des membres (profil, retrait par le fondateur, invitation, départ),
  /// dans une feuille qui remonte du bas plutôt qu'au milieu de la page.
  void _showMembersSheet(int familyId) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: BookColors.paperLight,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (sheetContext) => Consumer(
        builder: (context, ref, _) {
          final library = ref.watch(libraryProvider).valueOrNull;
          final family = library?.family(familyId);
          if (library == null || family == null) return const SizedBox(height: 120);
          final canInvite = family.canInvite(library.me.id);
          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.75),
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(22, 12, 22, 16),
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(color: BookColors.paperEdge, borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text('Membres de « ${family.name} »', style: BookText.heading(size: 22)),
                  const SizedBox(height: 8),
                  for (final member in family.members)
                    _MemberRow(
                      member: member,
                      pages: library.pagesWrittenBy(member.id),
                      role: family.roleOf(member.id) ?? 'member',
                      relation: ref.watch(socialProvider).valueOrNull?.relationOf(library.me.id, member.id),
                      onOpen: () => showMemberActions(context, ref, family, member, library),
                    ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (canInvite)
                        OutlinedButton.icon(
                          onPressed: () => _invite(family),
                          icon: const Icon(Icons.person_add_alt_1_outlined, size: 19),
                          label: const Text('Inviter un proche'),
                        ),
                      if (canInvite)
                        TextButton.icon(
                          onPressed: () {
                            Navigator.of(sheetContext).pop();
                            createManagedBook(this.context, ref, family);
                          },
                          icon: const Icon(Icons.history_edu_rounded, size: 19),
                          label: const Text('Livre d\'un proche'),
                        ),
                      TextButton.icon(
                        style: TextButton.styleFrom(foregroundColor: BookColors.seal),
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          _leave(family);
                        },
                        icon: const Icon(Icons.logout_rounded, size: 19),
                        label: const Text('Quitter'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AsyncBook<Library>(
      value: ref.watch(libraryProvider),
      backLabel: 'Familles',
      builder: (library) {
        final family = library.family(widget.familyId);
        if (family == null) {
          return const BookPage(
            backLabel: 'Familles',
            children: [EmptyNote('Tu ne fais pas (ou plus) partie de cette famille.')],
          );
        }
        final days = daysSince(family.createdAt);
        final author = _author == null ? null : family.members.where((m) => m.id == _author).firstOrNull;
        final all = library.latestAnswers(familyId: family.id, userId: author?.id, limit: 100000);
        final memories = all.take(_limit).toList();
        final store = ref.watch(localStoreProvider);
        final active = library.mostActiveThisMonth(family.id, DateTime.now());
        final unanswered = library.unansweredInFamily(family.id);

        return BookPage(
          backLabel: 'Familles',
          onRefresh: () => refreshBook(ref),
          children: [
            const SizedBox(height: 4),
            _Cover(family: family, color: spineColorOf(family, store)),
            const SizedBox(height: 14),
            Center(
              child: FilledButton.icon(
                onPressed: library.pagesInFamily(family.id) == 0
                    ? null
                    : () {
                        BookFeedback.play(BookSound.bookOpen);
                        context.push('/livre/${family.id}');
                      },
                icon: const Icon(Icons.auto_stories_rounded),
                label: const Text('Ouvrir le livre'),
              ),
            ),
            if (family.createdAt != null) ...[
              const SizedBox(height: 6),
              Text(
                'Premier chapitre ouvert le ${formatFrenchDate(family.createdAt)}',
                textAlign: TextAlign.center,
                style: BookText.caption(),
              ),
            ],
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(child: StatTile(label: 'Membres', value: '${family.members.length}', color: BookColors.rose)),
                const SizedBox(width: 10),
                Expanded(child: StatTile(label: 'Pages', value: '${library.pagesInFamily(family.id)}', color: BookColors.rose)),
                const SizedBox(width: 10),
                Expanded(child: StatTile(label: 'Jours', value: days?.toString() ?? '—', color: BookColors.rose)),
              ],
            ),
            if (active != null) ...[
              const SizedBox(height: 16),
              Transform.rotate(
                angle: -0.015,
                child: Text(
                  '${active.$1.firstname.isNotEmpty ? active.$1.firstname : active.$1.displayName} a écrit ${active.$2} pages ce mois-ci.',
                  textAlign: TextAlign.center,
                  style: BookText.hand(size: 20, color: BookColors.terracotta),
                ),
              ),
            ],
            const OrnamentDivider(label: 'Les auteurs', padding: EdgeInsets.only(top: 26, bottom: 10)),
            _AuthorsStrip(
              family: family,
              library: library,
              selected: _author,
              onSelect: (id) => setState(() => _author = _author == id ? null : id),
              onInvite: () => _invite(family),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => _showMembersSheet(family.id),
                icon: const Icon(Icons.people_alt_outlined, size: 18),
                label: Text(family.canManage(library.me.id) ? 'Gérer les membres' : 'Voir les membres'),
              ),
            ),
            const SizedBox(height: 10),
            WeeklyQuestionCard(family: family, library: library),
            BirthdaysCard(library: library, familyId: family.id),
            const OrnamentDivider(label: 'Où en est le livre', padding: EdgeInsets.only(top: 10, bottom: 12)),
            for (final c in library.categories)
              _FamilyChapterProgress(
                title: c.title,
                done: library.familyAnsweredIn(family.id, c.id),
                total: library.questionsOf(c.id).length,
                color: c.color ?? BookColors.chapter(library.chapterNumber(c.id) - 1),
              ),
            if (unanswered.isNotEmpty) ...[
              const OrnamentDivider(label: 'Personne n\'a encore raconté…', padding: EdgeInsets.only(top: 18, bottom: 10)),
              for (final q in unanswered.take(4))
                InkWell(
                  onTap: () => context.openWriter(q.id),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      children: [
                        const Icon(Icons.edit_outlined, size: 17, color: BookColors.gold),
                        const SizedBox(width: 10),
                        Expanded(child: Text(q.fullTitle, style: BookText.body(size: 15.5))),
                        Text('Écrire', style: BookText.label(size: 11, color: BookColors.leather)),
                      ],
                    ),
                  ),
                ),
              if (unanswered.length > 4)
                Text('… et ${unanswered.length - 4} autres pages blanches.', style: BookText.caption(size: 14)),
            ],
            OrnamentDivider(
              label: author == null ? 'Souvenirs' : 'Souvenirs de ${author.firstname.isNotEmpty ? author.firstname : author.displayName}',
              padding: const EdgeInsets.only(top: 6, bottom: 14),
            ),
            if (author != null)
              Center(
                child: TextButton(
                  onPressed: () => setState(() => _author = null),
                  child: const Text('Voir les souvenirs de toute la famille'),
                ),
              ),
            if (memories.isEmpty)
              EmptyNote(author == null
                  ? 'Aucun souvenir pour l\'instant dans ce volume.'
                  : 'Pas encore de souvenir écrit par cette personne.'),
            for (final answer in memories) MemoryCard(answer: answer, library: library),
            if (all.length > memories.length)
              Center(
                child: OutlinedButton.icon(
                  onPressed: () => setState(() => _limit = all.length),
                  icon: const Icon(Icons.expand_more_rounded),
                  label: Text('Voir tout (${all.length})'),
                ),
              ),
            if (family.members.length > 1) ...[
              const OrnamentDivider(label: 'L\'arbre de la famille', padding: EdgeInsets.only(top: 26, bottom: 12)),
              _FamilyTree(family: family),
            ],
          ],
        );
      },
    );
  }
}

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
                      Text('LE LIVRE DE LA FAMILLE', style: BookText.label(size: 9.5, color: gilt).copyWith(letterSpacing: 2)),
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

/// Bandeau horizontal des membres, comme une rangée de portraits : toucher un portrait
/// filtre les souvenirs sur cette personne, le dernier rond sert à inviter un proche.
class _AuthorsStrip extends StatelessWidget {
  const _AuthorsStrip({
    required this.family,
    required this.library,
    required this.selected,
    required this.onSelect,
    required this.onInvite,
  });

  final Family family;
  final Library library;
  final UserId? selected;
  final ValueChanged<UserId> onSelect;
  final VoidCallback onInvite;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 160,
      child: ListView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        children: [
          for (final member in family.members)
            _Portrait(
              label: member.firstname.isNotEmpty ? member.firstname : member.displayName,
              caption: pluralize(library.pagesWrittenBy(member.id), 'page'),
              pages: library.pagesWrittenBy(member.id),
              selected: member.id == selected,
              dimmed: selected != null && member.id != selected,
              onTap: () => onSelect(member.id),
              child: PersonAvatar(person: member, size: 68),
            ),
          _Portrait(
            label: 'Inviter',
            caption: 'un proche',
            selected: false,
            dimmed: false,
            onTap: onInvite,
            child: Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: BookColors.paperLight,
                border: Border.all(color: BookColors.rose.withValues(alpha: 0.7), width: 1.6),
              ),
              child: const Icon(Icons.person_add_alt_1_rounded, color: BookColors.rose, size: 28),
            ),
          ),
        ],
      ),
    );
  }
}

class _Portrait extends StatelessWidget {
  const _Portrait({
    required this.label,
    required this.caption,
    required this.selected,
    required this.dimmed,
    required this.onTap,
    required this.child,
    this.pages,
  });

  final String label;
  final String caption;

  /// Pages écrites : une pile de feuillets sous le portrait, qui s'épaissit avec elles.
  /// (Pas de « livre » par personne : le livre, c'est celui de la famille.)
  final int? pages;
  final bool selected;
  final bool dimmed;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: dimmed ? 0.45 : 1,
        child: SizedBox(
          width: 86,
          child: Column(
            children: [
              // Le rond seul, entouré de rose quand il est choisi.
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: selected ? BookColors.rose : Colors.transparent, width: 2.5),
                ),
                child: child,
              ),
              SizedBox(
                height: 30,
                child: pages == null
                    ? null
                    : Align(
                        alignment: Alignment.bottomCenter,
                        child: CustomPaint(size: const Size(56, 30), painter: _SheetStackPainter(pages!)),
                      ),
              ),
              const SizedBox(height: 2),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: BookText.body(size: 14.5).copyWith(fontWeight: FontWeight.w600)),
              Text(caption, maxLines: 1, style: BookText.caption(size: 12.5)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pile de feuillets : une feuille pour environ trois pages écrites (14 au plus), posées un peu
/// de travers, la plus haute en dernier.
class _SheetStackPainter extends CustomPainter {
  _SheetStackPainter(this.pages);

  final int pages;

  @override
  void paint(Canvas canvas, Size size) {
    final sheets = pages == 0 ? 0 : (pages / 3).ceil().clamp(1, 14);
    final fill = Paint()..color = BookColors.paperLight;
    final edge = Paint()
      ..color = BookColors.leather.withValues(alpha: 0.6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    if (sheets == 0) {
      // Personne n'a encore écrit : une seule feuille en pointillés.
      final y = size.height - 3;
      for (var x = 8.0; x < size.width - 8; x += 5) {
        canvas.drawLine(Offset(x, y), Offset(x + 2.5, y), edge);
      }
      return;
    }
    for (var i = 0; i < sheets; i++) {
      final y = size.height - 3 - i * 2.0;
      final shift = (i % 3 - 1) * 1.6;
      final rect = RRect.fromLTRBR(6 + shift, y - 2.2, size.width - 6 + shift, y, const Radius.circular(0.8));
      canvas.drawRRect(rect, fill);
      canvas.drawRRect(rect, edge);
    }
    // Un petit trait d'encre sur la feuille du dessus.
    final top = size.height - 3 - (sheets - 1) * 2.0;
    canvas.drawLine(Offset(14, top - 1.1), Offset(size.width - 18, top - 1.1),
        Paint()..color = BookColors.inkFaint.withValues(alpha: 0.6)..strokeWidth = 0.8);
  }

  @override
  bool shouldRepaint(_SheetStackPainter old) => old.pages != pages;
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
    final joined = member.joinedAt == null ? '' : ' · arrivé·e le ${formatFrenchDate(member.joinedAt)}';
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
                      if (member.isManaged) 'livre tenu par la famille',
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
