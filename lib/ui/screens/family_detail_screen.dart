import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' hide Family;
import 'package:go_router/go_router.dart';

import '../../core/router/navigation.dart';
import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/library.dart';
import '../../data/models/models.dart';
import '../../state/providers.dart';
import '../widgets/avatars.dart';
import '../widgets/book_dialogs.dart';
import '../widgets/book_page.dart';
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
  int? _author;

  Future<void> _invite(Family family) async {
    final values = await showBookTextInput(
      context,
      title: 'Inviter un proche',
      message: 'Saisis son numéro de lecteur : il est inscrit sur sa page Profil.',
      fields: const [BookField(label: 'Numéro de lecteur', hint: 'Ex. 42', numeric: true)],
      confirmLabel: 'Envoyer l\'invitation',
    );
    final targetId = int.tryParse(values?.first ?? '');
    if (targetId == null) return;
    await runBookAction(
      () => ref.read(bookActionsProvider).inviteToFamily(family.id, targetId),
      successFallback: 'Invitation envoyée.',
    );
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

  Future<void> _remove(Family family, Person member) async {
    final confirmed = await showBookConfirm(
      context,
      title: 'Retirer ${member.displayName} ?',
      message: 'Cette personne ne fera plus partie de « ${family.name} ».',
      confirmLabel: 'Retirer',
      destructive: true,
    );
    if (!confirmed) return;
    await runBookAction(
      () => ref.read(bookActionsProvider).removeMember(family.id, member.id),
      successFallback: 'Membre retiré.',
    );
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
          final isOwner = family.ownerId == library.me.id;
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
                      isFounder: member.id == family.ownerId,
                      onOpen: () {
                        Navigator.of(sheetContext).pop();
                        this.context.openReader(member.id);
                      },
                      onRemove: isOwner && member.id != library.me.id ? () => _remove(family, member) : null,
                    ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _invite(family),
                        icon: const Icon(Icons.person_add_alt_1_outlined, size: 19),
                        label: const Text('Inviter un proche'),
                      ),
                      const Spacer(),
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
        final isOwner = family.ownerId == library.me.id;
        final days = daysSince(family.createdAt);
        final author = _author == null ? null : family.members.where((m) => m.id == _author).firstOrNull;
        final memories = library.latestAnswers(familyId: family.id, userId: author?.id, limit: 20);

        return BookPage(
          backLabel: 'Familles',
          onRefresh: () => refreshBook(ref),
          children: [
            const SizedBox(height: 8),
            Center(child: Text('LE LIVRE DE LA FAMILLE', style: BookText.label(color: BookColors.rose))),
            const SizedBox(height: 8),
            Text(family.name, textAlign: TextAlign.center, style: BookText.display(size: 38)),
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
            OrnamentDivider(label: 'Les auteurs', padding: const EdgeInsets.only(top: 26, bottom: 10)),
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
                label: Text(isOwner ? 'Gérer les membres' : 'Voir les membres'),
              ),
            ),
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
          ],
        );
      },
    );
  }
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
  final int? selected;
  final ValueChanged<int> onSelect;
  final VoidCallback onInvite;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 104,
      child: ListView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        children: [
          for (final member in family.members)
            _Portrait(
              label: member.firstname.isNotEmpty ? member.firstname : member.displayName,
              caption: pluralize(library.pagesWrittenBy(member.id), 'page'),
              selected: member.id == selected,
              dimmed: selected != null && member.id != selected,
              onTap: () => onSelect(member.id),
              child: PersonAvatar(person: member, size: 54),
            ),
          _Portrait(
            label: 'Inviter',
            caption: 'un proche',
            selected: false,
            dimmed: false,
            onTap: onInvite,
            child: Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: BookColors.paperLight,
                border: Border.all(color: BookColors.rose.withValues(alpha: 0.7), width: 1.6),
              ),
              child: const Icon(Icons.person_add_alt_1_rounded, color: BookColors.rose, size: 24),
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
  });

  final String label;
  final String caption;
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
          width: 78,
          child: Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: selected ? BookColors.rose : Colors.transparent, width: 2.2),
                ),
                child: child,
              ),
              const SizedBox(height: 4),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: BookText.body(size: 14.5).copyWith(fontWeight: FontWeight.w600)),
              Text(caption, maxLines: 1, style: BookText.caption(size: 12.5)),
            ],
          ),
        ),
      ),
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({required this.member, required this.pages, required this.isFounder, required this.onOpen, this.onRemove});

  final Person member;
  final int pages;
  final bool isFounder;
  final VoidCallback onOpen;
  final VoidCallback? onRemove;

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
                    isFounder ? '${member.displayName}  ·  fondateur' : member.displayName,
                    style: BookText.body(size: 16.5).copyWith(fontWeight: FontWeight.w600),
                  ),
                  Text('${pluralize(pages, 'page')}$joined', style: BookText.caption(size: 13.5)),
                ],
              ),
            ),
            if (onRemove != null)
              IconButton(
                tooltip: 'Retirer de la famille',
                onPressed: onRemove,
                icon: const Icon(Icons.person_remove_outlined, color: BookColors.seal, size: 21),
              )
            else
              const Icon(Icons.chevron_right_rounded, color: BookColors.inkFaint),
          ],
        ),
      ),
    );
  }
}
