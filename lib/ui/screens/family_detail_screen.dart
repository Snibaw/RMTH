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
  bool _showMembers = false;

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
        final memories = library.latestAnswers(familyId: family.id, limit: 20);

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
            const SizedBox(height: 26),
            _IndexTabs(
              showMembers: _showMembers,
              onChanged: (value) => setState(() => _showMembers = value),
            ),
            const SizedBox(height: 18),
            if (!_showMembers) ...[
              if (memories.isEmpty) const EmptyNote('Aucun souvenir pour l\'instant dans ce volume.'),
              for (final answer in memories) MemoryCard(answer: answer, library: library),
            ] else
              for (final member in family.members)
                _MemberRow(
                  member: member,
                  pages: library.pagesWrittenBy(member.id),
                  isFounder: member.id == family.ownerId,
                  onRemove: isOwner && member.id != library.me.id ? () => _remove(family, member) : null,
                ),
            const OrnamentDivider(padding: EdgeInsets.only(top: 22, bottom: 18)),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              runSpacing: 8,
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _invite(family),
                  icon: const Icon(Icons.person_add_alt_1_outlined, size: 19),
                  label: const Text('Inviter un proche'),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: BookColors.seal),
                  onPressed: () => _leave(family),
                  icon: const Icon(Icons.logout_rounded, size: 19),
                  label: const Text('Quitter'),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// Onglets d'index, comme ceux qui dépassent sur la tranche d'un carnet.
class _IndexTabs extends StatelessWidget {
  const _IndexTabs({required this.showMembers, required this.onChanged});

  final bool showMembers;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget tab(String label, IconData icon, bool selected, VoidCallback onTap) {
      return Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(
              color: selected ? BookColors.rose : BookColors.paperLight.withValues(alpha: 0.6),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
              border: Border.all(color: selected ? BookColors.rose : BookColors.line),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 18, color: selected ? BookColors.paperLight : BookColors.inkSoft),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: BookText.body(size: 15.5, color: selected ? BookColors.paperLight : BookColors.inkSoft)
                      .copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        Row(
          children: [
            tab('Souvenirs', Icons.auto_stories_outlined, !showMembers, () => onChanged(false)),
            const SizedBox(width: 6),
            tab('Membres', Icons.people_alt_outlined, showMembers, () => onChanged(true)),
          ],
        ),
        Container(height: 2, color: BookColors.rose),
      ],
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({required this.member, required this.pages, required this.isFounder, this.onRemove});

  final Person member;
  final int pages;
  final bool isFounder;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final joined = member.joinedAt == null ? '' : ' · arrivé·e le ${formatFrenchDate(member.joinedAt)}';
    return InkWell(
      onTap: () => context.openReader(member.id),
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
