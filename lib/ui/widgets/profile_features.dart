import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/router/navigation.dart';
import '../../core/theme/book_theme.dart';
import '../../data/library.dart';
import '../../data/models/models.dart';
import '../../state/providers.dart';
import 'family_features.dart';
import 'memory_card.dart';
import 'ornaments.dart';
import '../../core/i18n/i18n.dart';

/// Bouton sous le profil d'un proche : notre lien de parenté.
class ProfileActions extends ConsumerWidget {
  const ProfileActions({super.key, required this.person, required this.library});

  final Person person;
  final Library library;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final relation = ref.watch(socialProvider).valueOrNull?.relationOf(library.me.id, person.id);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 6,
        children: [
          OutlinedButton.icon(
              onPressed: () => editRelation(context, ref, person, relation),
              icon: const Icon(Icons.family_restroom_rounded, size: 19),
              label: Text(relation ?? tr('Notre lien')),
            ),
        ],
      ),
    );
  }
}

/// Sections ajoutées au profil : questions en attente, ce qu'on raconte sur moi, frise et lieux.
class ProfileExtras extends ConsumerWidget {
  const ProfileExtras({super.key, required this.person, required this.library, required this.isMe});

  final Person person;
  final Library library;
  final bool isMe;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mentions = library.pagesMentioning(person.id);
    final timeline = library.timelineOf(person.id);
    final places = library.placesOf(person.id);
    final asked = isMe ? library.familyQuestionsAskedBy(person.id) : const <Question>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isMe) ...[
          const SizedBox(height: 14),
          Center(
            child: TextButton.icon(
              onPressed: () => askMyOwnQuestion(context, ref, person),
              icon: const Icon(Icons.add_comment_outlined, size: 19),
              label: Text(tr('Me poser ma propre question')),
            ),
          ),
        ],
        if (asked.isNotEmpty) ...[
          OrnamentDivider(label: tr('Mes questions à la famille'), padding: EdgeInsets.only(top: 24, bottom: 10)),
          for (final q in asked)
            _Line(
              icon: library.answersFor(q.id).isNotEmpty ? Icons.mark_chat_read_outlined : Icons.schedule_rounded,
              text: '« ${q.fullTitle} »',
              trailing: switch (library.answersFor(q.id).length) {
                0 => tr('En attente'),
                1 => tr('1 réponse'),
                final n => tr('{0} réponses', [n]),
              },
              onTap: () => context.openQuestion(q.id),
            ),
        ],
        if (mentions.isNotEmpty) ...[
          OrnamentDivider(
            label: isMe ? tr('Ce qu\'on raconte sur moi') : tr('Ce qu\'on raconte sur {0}', [person.firstname.isEmpty ? person.displayName : person.firstname]),
            padding: const EdgeInsets.only(top: 26, bottom: 14),
          ),
          for (final a in mentions.take(5)) MemoryCard(answer: a, library: library),
        ],
        if (timeline.isNotEmpty) ...[
          OrnamentDivider(label: isMe ? tr('Ma vie en dates') : tr('Sa vie en dates'), padding: const EdgeInsets.only(top: 26, bottom: 12)),
          for (final a in timeline)
            _Line(
              icon: Icons.circle,
              iconSize: 10,
              lead: a.memoryDate,
              text: library.question(a.questionId)?.shortTitle ?? '',
              trailing: a.memoryPlace,
              onTap: () => context.openQuestion(a.questionId),
            ),
        ],
        if (places.isNotEmpty) ...[
          OrnamentDivider(label: isMe ? tr('Mes lieux') : tr('Ses lieux'), padding: const EdgeInsets.only(top: 26, bottom: 12)),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final entry in places.entries)
                ActionChip(
                  avatar: const Icon(Icons.place_outlined, size: 16, color: BookColors.leather),
                  label: Text('${entry.key} (${entry.value.length})'),
                  backgroundColor: BookColors.paperLight,
                  side: const BorderSide(color: BookColors.line),
                  onPressed: () => entry.value.length == 1
                      ? context.openQuestion(entry.value.single.questionId)
                      : showModalBottomSheet<void>(
                          context: context,
                          backgroundColor: BookColors.paperLight,
                          builder: (sheet) => SafeArea(
                            child: ListView(
                              shrinkWrap: true,
                              children: [
                                for (final a in entry.value)
                                  ListTile(
                                    title: Text(library.question(a.questionId)?.fullTitle ?? ''),
                                    onTap: () {
                                      Navigator.pop(sheet);
                                      context.openQuestion(a.questionId);
                                    },
                                  ),
                              ],
                            ),
                          ),
                        ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.icon, required this.text, this.lead, this.trailing, this.onTap, this.iconSize = 18});

  final IconData icon;
  final double iconSize;
  final String? lead;
  final String text;
  final String? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Icon(icon, size: iconSize, color: BookColors.gold),
            const SizedBox(width: 10),
            if (lead != null) SizedBox(width: 50, child: Text(lead!, style: BookText.number(size: 17, color: BookColors.leather))),
            Expanded(child: Text(text, style: BookText.body(size: 15))),
            if (trailing != null && trailing!.isNotEmpty) Text(trailing!, style: BookText.caption(size: 13)),
          ],
        ),
      ),
    );
  }
}
