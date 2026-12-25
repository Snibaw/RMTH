import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/router/navigation.dart';
import '../../core/services/book_feedback.dart';
import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/library.dart';
import '../../data/models/models.dart';
import '../../state/providers.dart';
import 'avatars.dart';
import 'book_dialogs.dart';
import 'media.dart';
import '../../core/i18n/i18n.dart';

/// Petites étiquettes sous une page : année, lieu, personnes citées, confidentialité, capsule.
class AnswerMeta extends StatelessWidget {
  const AnswerMeta({super.key, required this.answer, required this.library});

  final Answer answer;
  final Library library;

  @override
  Widget build(BuildContext context) {
    final chips = <(IconData, String, VoidCallback?)>[
      if (answer.memoryYear != null) (Icons.event_outlined, answer.memoryDate, null),
      if (answer.memoryPlace.isNotEmpty) (Icons.place_outlined, answer.memoryPlace, null),
      for (final id in answer.mentions)
        (Icons.person_outline_rounded, library.person(id).displayName, () => context.openReader(id)),
      if (answer.visibility == PageVisibility.private) (Icons.lock_outline_rounded, tr('Privée'), null),
      if (answer.visibility == PageVisibility.family)
        (Icons.group_outlined, library.family(answer.familyId ?? -1)?.name ?? tr('Une famille'), null),
      if (answer.isSealed) (Icons.hourglass_top_rounded, tr('Capsule jusqu\'au {0}', [formatFrenchDate(answer.sealedUntil)]), null),
      if (answer.recipientId != null) (Icons.mail_outline_rounded, tr('Pour {0}', [library.person(answer.recipientId!).displayName]), null),
    ];
    if (chips.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final (icon, label, onTap) in chips)
            ActionChip(
              avatar: Icon(icon, size: 16, color: BookColors.leather),
              label: Text(label, style: BookText.caption(size: 13, color: BookColors.inkSoft)),
              backgroundColor: BookColors.paperLight,
              side: const BorderSide(color: BookColors.line),
              visualDensity: VisualDensity.compact,
              onPressed: onTap,
            ),
        ],
      ),
    );
  }
}

/// Coller un post-it sous une page, ou répondre à un post-it ([replyTo]).
Future<void> writePostIt(
  BuildContext context,
  WidgetRef ref, {
  required Answer answer,
  required Library library,
  PageComment? replyTo,
}) async {
  final values = await showBookTextInput(
    context,
    title: replyTo == null ? tr('Un post-it') : tr('Répondre à {0}', [library.person(replyTo.userId).displayName]),
    message: replyTo == null
        ? tr('Il sera collé sous la page de {0}, visible par ceux qui peuvent la lire.', [library.person(answer.userId).displayName])
        : '« ${replyTo.text.length > 80 ? '${replyTo.text.substring(0, 80)}…' : replyTo.text} »',
    fields: [BookField(label: replyTo == null ? tr('Ton mot') : tr('Ta réponse'))],
    confirmLabel: replyTo == null ? tr('Coller sous la page') : tr('Répondre'),
  );
  final text = values?.first.trim() ?? '';
  if (text.isEmpty) return;
  await runBookAction(() async {
    await ref.read(bookActionsProvider).addComment(answer.id, text, replyTo: replyTo?.id);
    BookFeedback.play(BookSound.paper);
    return replyTo == null ? tr('Post-it collé.') : tr('Réponse collée.');
  });
}

/// Réactions et post-it sous une page.
class PageSocial extends ConsumerWidget {
  const PageSocial({super.key, required this.answer, required this.library});

  final Answer answer;
  final Library library;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final extras = ref.watch(pageExtrasProvider(answer.id));
    final reactions = extras.reactions;
    final comments = extras.comments;
    final me = library.me.id;
    final mine = reactions.where((r) => r.userId == me).firstOrNull;
    final isAuthor = answer.userId == me;
    final counts = <ReactionKind, List<Reaction>>{};
    for (final r in reactions) {
      (counts[r.kind] ??= []).add(r);
    }
    // Du plus ancien au plus récent, comme une conversation ; les réponses sous leur post-it.
    final roots = comments.where((c) => c.replyTo == null || !comments.any((p) => p.id == c.replyTo)).toList();
    final replies = <int, List<PageComment>>{};
    for (final c in comments) {
      if (c.replyTo != null && roots.every((r) => r.id != c.id)) (replies[c.replyTo!] ??= []).add(c);
    }
    void showReactors() => _showReactors(context, [for (final r in reactions) (r.userId, r.kind)], library);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (!isAuthor)
              for (final kind in ReactionKind.values)
                _ReactionChip(
                  kind: kind,
                  count: counts[kind]?.length ?? 0,
                  selected: mine?.kind == kind,
                  onTap: () => runBookAction(() async {
                    final removing = mine?.kind == kind;
                    await ref.read(bookActionsProvider).react(answer.id, removing ? null : kind);
                    if (!removing) BookFeedback.play(BookSound.paper);
                    return null;
                  }),
                )
            else
              for (final entry in counts.entries)
                _ReactionChip(kind: entry.key, count: entry.value.length, selected: false, onTap: showReactors),
            if (reactions.isNotEmpty)
              _Reactors(people: [for (final r in reactions) library.person(r.userId)], onTap: showReactors),
          ],
        ),
        for (final c in roots) ...[
          _CommentNote(
            comment: c,
            library: library,
            canDelete: c.userId == me || isAuthor,
            replyCount: replies[c.id]?.length ?? 0,
            onTap: () => writePostIt(context, ref, answer: answer, library: library, replyTo: c),
          ),
          for (final r in replies[c.id] ?? const <PageComment>[])
            Padding(
              padding: const EdgeInsets.only(left: 30),
              child: _CommentNote(
                comment: r,
                library: library,
                canDelete: r.userId == me || isAuthor,
                small: true,
                onTap: () => writePostIt(context, ref, answer: answer, library: library, replyTo: c),
              ),
            ),
        ],
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => writePostIt(context, ref, answer: answer, library: library),
            icon: const Icon(Icons.sticky_note_2_outlined, size: 18),
            label: Text(tr('Laisser un post-it')),
          ),
        ),
      ],
    );
  }
}

/// La liste de ceux qui ont réagi : photo, nom et réaction.
void _showReactors(BuildContext context, List<(UserId, ReactionKind)> reactions, Library library) {
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    backgroundColor: BookColors.paperLight,
    builder: (context) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Text(tr('Réactions'), style: BookText.heading(size: 20)),
          ),
          for (final (userId, kind) in reactions)
            ListTile(
              leading: PersonAvatar(person: library.person(userId), size: 38),
              title: Text(library.person(userId).displayName, style: BookText.body()),
              trailing: Text(kind.emoji, style: const TextStyle(fontSize: 22)),
              onTap: () {
                Navigator.pop(context);
                context.openReader(userId);
              },
            ),
        ],
      ),
    ),
  );
}

/// Les photos de ceux qui ont réagi (trois au plus, puis « +N »).
class _Reactors extends StatelessWidget {
  const _Reactors({required this.people, required this.onTap});

  final List<Person> people;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final unique = <String, Person>{for (final p in people) p.id: p}.values.toList();
    final extra = unique.length - 3;
    return Tooltip(
      message: tr('Voir qui a réagi'),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AvatarStack(people: unique.take(3).toList(), max: 3, size: 24),
              if (extra > 0) ...[
                const SizedBox(width: 4),
                Text('+$extra', style: BookText.caption(size: 13)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ReactionChip extends StatelessWidget {
  const _ReactionChip({required this.kind, required this.count, required this.selected, required this.onTap, this.small = false});

  final ReactionKind kind;
  final bool small;
  final int count;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: kind.label,
      child: Material(
        color: selected ? BookColors.rose.withValues(alpha: 0.2) : BookColors.paperLight,
        shape: StadiumBorder(side: BorderSide(color: selected ? BookColors.rose : BookColors.line)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: small
                ? const EdgeInsets.symmetric(horizontal: 8, vertical: 3)
                : const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            child: Text(count == 0 ? kind.emoji : '${kind.emoji} $count', style: TextStyle(fontSize: small ? 13 : 15)),
          ),
        ),
      ),
    );
  }
}

/// Réactions sur un post-it : celles déjà posées, et un bouton pour ajouter la sienne.
/// Comme sous une page, on ne réagit pas à son propre post-it.
class _CommentReactions extends ConsumerWidget {
  const _CommentReactions({required this.comment, required this.library});

  final PageComment comment;
  final Library library;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reactions = ref.watch(socialProvider).valueOrNull?.reactionsToComment(comment.id) ?? const <CommentReaction>[];
    final me = library.me.id;
    final isMine = comment.userId == me;
    if (isMine && reactions.isEmpty) return const SizedBox(height: 4);
    final mine = reactions.where((r) => r.userId == me).firstOrNull?.kind;
    final counts = <ReactionKind, int>{};
    for (final r in reactions) {
      counts[r.kind] = (counts[r.kind] ?? 0) + 1;
    }
    void showReactors() => _showReactors(context, [for (final r in reactions) (r.userId, r.kind)], library);
    void react(ReactionKind kind) => runBookAction(() async {
          final removing = mine == kind;
          await ref.read(bookActionsProvider).reactToComment(comment.id, removing ? null : kind);
          if (!removing) BookFeedback.play(BookSound.paper);
          return null;
        });

    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 4),
      child: Wrap(
        spacing: 5,
        runSpacing: 5,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final kind in ReactionKind.values)
            if (counts[kind] != null)
              _ReactionChip(
                kind: kind,
                count: counts[kind]!,
                selected: mine == kind,
                small: true,
                onTap: isMine ? showReactors : () => react(kind),
              ),
          if (!isMine)
            PopupMenuButton<ReactionKind>(
              tooltip: tr('Réagir'),
              padding: EdgeInsets.zero,
              color: BookColors.paperLight,
              onSelected: react,
              itemBuilder: (context) => [
                for (final kind in ReactionKind.values)
                  PopupMenuItem(
                    value: kind,
                    height: 42,
                    child: Text('${kind.emoji}  ${kind.label}', style: BookText.body(size: 15)),
                  ),
              ],
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                child: Icon(Icons.add_reaction_outlined, size: 19, color: BookColors.leather),
              ),
            ),
          if (reactions.isNotEmpty)
            _Reactors(people: [for (final r in reactions) library.person(r.userId)], onTap: showReactors),
        ],
      ),
    );
  }
}

/// Un post-it collé sous la page. Le toucher permet d'y répondre.
class _CommentNote extends ConsumerWidget {
  const _CommentNote({
    required this.comment,
    required this.library,
    required this.canDelete,
    required this.onTap,
    this.replyCount = 0,
    this.small = false,
  });

  final PageComment comment;
  final Library library;
  final bool canDelete;
  final VoidCallback onTap;
  final int replyCount;
  final bool small;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final author = library.person(comment.userId);
    final isMine = comment.userId == library.me.id;
    return Padding(
      padding: EdgeInsets.only(top: small ? 6 : 10),
      child: Transform.rotate(
        angle: comment.id.isEven ? -0.012 : 0.012,
        child: Material(
          color: small ? const Color(0xFFFFF9D9) : const Color(0xFFFFF4B8),
          elevation: 0,
          child: InkWell(
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 4, 6),
              decoration: const BoxDecoration(
                boxShadow: [BoxShadow(color: Color(0x1A000000), blurRadius: 3, offset: Offset(1, 2))],
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PersonAvatar(person: author, size: small ? 20 : 24, onTap: () => context.openReader(author.id)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(author.displayName, style: BookText.label(size: 11, color: BookColors.inkSoft)),
                        const SizedBox(height: 2),
                        Text(comment.text, style: BookText.hand(size: small ? 18 : 20, color: BookColors.ink)),
                        Row(
                          children: [
                            Text(formatWrittenOn(comment.createdAt), style: BookText.caption(size: 12)),
                            const SizedBox(width: 10),
                            Text(
                              replyCount == 0 ? tr('Répondre') : (replyCount > 1 ? tr('Répondre · {0} réponses', [replyCount]) : tr('Répondre · 1 réponse')),
                              style: BookText.caption(size: 12, color: BookColors.leather).copyWith(fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                        _CommentReactions(comment: comment, library: library),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert_rounded, size: 18, color: BookColors.inkFaint),
                    onSelected: (choice) async {
                      if (choice == 'delete') {
                        await runBookAction(() async {
                          await ref.read(bookActionsProvider).deleteComment(comment.id);
                          return tr('Post-it retiré.');
                        });
                      } else if (choice == 'report') {
                        final values = await showBookTextInput(
                          context,
                          title: tr('Signaler ce post-it'),
                          message: tr('L\'équipe sera prévenue. Dis-nous en deux mots ce qui ne va pas.'),
                          fields: [BookField(label: tr('Raison'), optional: true)],
                          confirmLabel: tr('Signaler'),
                        );
                        if (values == null) return;
                        await runBookAction(() async {
                          await ref.read(apiProvider).report(commentId: comment.id, text: comment.text, reason: values.first);
                          // Le post-it disparaît aussitôt pour la personne qui l'a signalé.
                          ref.invalidate(socialProvider);
                          return tr('Merci, c\'est signalé.');
                        });
                      } else if (choice == 'copy') {
                        await Clipboard.setData(ClipboardData(text: comment.text));
                      }
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(value: 'copy', child: Text(tr('Copier'))),
                      if (canDelete) PopupMenuItem(value: 'delete', child: Text(tr('Retirer'))),
                      if (!isMine) PopupMenuItem(value: 'report', child: Text(tr('Signaler'))),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Affiche les fichiers d'une page à partir du cache social.
class AnswerMedia extends ConsumerWidget {
  const AnswerMedia({super.key, required this.answerId});

  final int answerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(pageExtrasProvider(answerId)).media;
    return PageMedia(items: items);
  }
}
