import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

/// Profil du lecteur courant ([userId] nul) ou d'un membre de la famille.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key, this.userId});

  final int? userId;

  Future<void> _rename(BuildContext context, WidgetRef ref, Person me) async {
    final values = await showBookTextInput(
      context,
      title: 'Ton nom dans le livre',
      fields: [
        BookField(label: 'Prénom', initialValue: me.firstname),
        BookField(label: 'Nom', initialValue: me.lastname),
      ],
      confirmLabel: 'Enregistrer',
    );
    if (values == null) return;
    await runBookAction(() => ref.read(bookActionsProvider).rename(values[0], values[1]), successFallback: 'Nom mis à jour.');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final backLabel = userId == null ? null : 'Retour';
    return AsyncBook<Library>(
      value: ref.watch(libraryProvider),
      backLabel: backLabel,
      builder: (library) {
        final isMe = userId == null || userId == library.me.id;
        final person = isMe ? library.me : library.person(userId!);
        final families = isMe ? library.families.length : person.circlesCount;
        final days = daysSince(person.createdAt);
        final memories = library.latestAnswers(userId: person.id, limit: 20);

        return BookPage(
          backLabel: backLabel,
          onRefresh: () => refreshBook(ref),
          children: [
            _ExLibris(
              person: person,
              isMe: isMe,
              onRename: isMe ? () => _rename(context, ref, library.me) : null,
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(child: StatTile(label: 'Pages écrites', value: '${library.pagesWrittenBy(person.id)}', color: BookColors.slate)),
                const SizedBox(width: 10),
                Expanded(child: StatTile(label: 'Familles', value: families > 0 ? '$families' : '—', color: BookColors.slate)),
                const SizedBox(width: 10),
                Expanded(child: StatTile(label: 'Jours', value: days?.toString() ?? '—', color: BookColors.slate)),
              ],
            ),
            OrnamentDivider(
              label: isMe ? 'Tes derniers souvenirs' : 'Ses derniers souvenirs',
              padding: const EdgeInsets.only(top: 28, bottom: 18),
            ),
            if (memories.isEmpty)
              EmptyNote(isMe ? 'Tu n\'as encore écrit aucune page.' : 'Aucune page écrite pour l\'instant.'),
            for (final answer in memories) MemoryCard(answer: answer, library: library),
          ],
        );
      },
    );
  }
}

/// Ex-libris : l'étiquette collée à l'intérieur de la couverture, au nom du propriétaire du livre.
class _ExLibris extends StatelessWidget {
  const _ExLibris({required this.person, required this.isMe, this.onRename});

  final Person person;
  final bool isMe;
  final VoidCallback? onRename;

  Future<void> _copyId() async {
    await Clipboard.setData(ClipboardData(text: '${person.id}'));
    showBookToast('Numéro de lecteur copié.');
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        border: Border.all(color: BookColors.gold, width: 1.3),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
        decoration: BoxDecoration(
          color: BookColors.paperLight.withValues(alpha: 0.8),
          border: Border.all(color: BookColors.goldLight, width: 0.8),
          borderRadius: BorderRadius.circular(2),
        ),
        child: Column(
          children: [
            Text('EX  LIBRIS', style: BookText.label(size: 12.5).copyWith(letterSpacing: 6)),
            const OrnamentDivider(padding: EdgeInsets.symmetric(vertical: 10, horizontal: 50)),
            PersonAvatar(person: person, size: 80),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (onRename != null) const SizedBox(width: 40),
                Flexible(
                  child: Text(person.displayName, textAlign: TextAlign.center, style: BookText.display(size: 29)),
                ),
                if (onRename != null)
                  IconButton(
                    tooltip: 'Modifier mon nom',
                    onPressed: onRename,
                    icon: const Icon(Icons.edit_outlined, size: 20, color: BookColors.inkSoft),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            InkWell(
              onTap: _copyId,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Lecteur n°${person.id}', style: BookText.caption(size: 15)),
                    const SizedBox(width: 6),
                    const Icon(Icons.copy_rounded, size: 14, color: BookColors.inkFaint),
                  ],
                ),
              ),
            ),
            if (isMe) ...[
              const SizedBox(height: 6),
              Text(
                'Donne ce numéro à tes proches pour qu\'ils t\'invitent dans leur famille.',
                textAlign: TextAlign.center,
                style: BookText.caption(size: 13, color: BookColors.inkFaint),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
