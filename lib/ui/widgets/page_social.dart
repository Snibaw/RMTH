import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/api/api_exception.dart';
import '../../core/router/navigation.dart';
import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/library.dart';
import '../../data/models/models.dart';
import '../../state/providers.dart';
import 'avatars.dart';
import 'book_dialogs.dart';
import 'media.dart';

/// Page web de lecture sans l'app (dossier docs/ du dépôt, publié par GitHub Pages).
const readingPageUrl = 'https://snibaw.github.io/RMTH/lire.html';

String readingLink(String token) => '$readingPageUrl#$token';

/// Crée un lien de lecture (toute la page ou tout le livre) et ouvre le partage.
Future<void> shareReadingLink(WidgetRef ref, {int? answerId, String? title}) async {
  await runBookAction(() async {
    final link = await ref.read(apiProvider).createShareLink(answerId: answerId);
    final url = readingLink(link.token);
    await SharePlus.instance.share(ShareParams(
      text: answerId == null
          ? 'Voici mon livre de souvenirs, à lire sans rien installer : $url'
          : '${title == null ? 'Une page de mon livre' : '« $title »'}, à lire sans rien installer : $url',
    ));
    return null;
  });
}

/// Petites étiquettes sous une page : année, lieu, personnes citées, confidentialité, capsule.
class AnswerMeta extends StatelessWidget {
  const AnswerMeta({super.key, required this.answer, required this.library});

  final Answer answer;
  final Library library;

  @override
  Widget build(BuildContext context) {
    final chips = <(IconData, String, VoidCallback?)>[
      if (answer.memoryYear != null) (Icons.event_outlined, '${answer.memoryYear}', null),
      if (answer.memoryPlace.isNotEmpty) (Icons.place_outlined, answer.memoryPlace, null),
      for (final id in answer.mentions)
        (Icons.person_outline_rounded, library.person(id).displayName, () => context.openReader(id)),
      if (answer.visibility == PageVisibility.private) (Icons.lock_outline_rounded, 'Privée', null),
      if (answer.visibility == PageVisibility.family)
        (Icons.group_outlined, library.family(answer.familyId ?? -1)?.name ?? 'Une famille', null),
      if (answer.isSealed) (Icons.hourglass_top_rounded, 'Capsule jusqu\'au ${formatFrenchDate(answer.sealedUntil)}', null),
      if (answer.recipientId != null) (Icons.mail_outline_rounded, 'Pour ${library.person(answer.recipientId!).displayName}', null),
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

/// Réactions et petits mots sous une page.
class PageSocial extends ConsumerWidget {
  const PageSocial({super.key, required this.answer, required this.library});

  final Answer answer;
  final Library library;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final social = ref.watch(socialProvider).valueOrNull ?? const Social();
    final reactions = social.reactionsOn(answer.id);
    final comments = social.commentsOn(answer.id);
    final me = library.me.id;
    final mine = reactions.where((r) => r.userId == me).firstOrNull;
    final isAuthor = answer.userId == me;
    final counts = <ReactionKind, List<Reaction>>{};
    for (final r in reactions) {
      (counts[r.kind] ??= []).add(r);
    }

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
                    await ref.read(bookActionsProvider).react(answer.id, mine?.kind == kind ? null : kind);
                    return null;
                  }),
                )
            else
              for (final entry in counts.entries)
                Tooltip(
                  message: entry.value.map((r) => library.person(r.userId).displayName).join(', '),
                  triggerMode: TooltipTriggerMode.tap,
                  child: _ReactionChip(kind: entry.key, count: entry.value.length, selected: false, onTap: null),
                ),
            if (isAuthor && reactions.isNotEmpty)
              Text(
                reactions.map((r) => library.person(r.userId).firstname.isEmpty
                    ? library.person(r.userId).displayName
                    : library.person(r.userId).firstname).toSet().join(', '),
                style: BookText.caption(size: 13),
              ),
          ],
        ),
        for (final c in comments) _CommentNote(comment: c, library: library, canDelete: c.userId == me || isAuthor),
        Align(
          alignment: Alignment.centerLeft,
          child: Wrap(
            spacing: 4,
            children: [
              TextButton.icon(
                onPressed: () => _write(context, ref, isVersion: false),
                icon: const Icon(Icons.sticky_note_2_outlined, size: 18),
                label: Text(isAuthor ? 'Ajouter un mot' : 'Laisser un petit mot'),
              ),
              if (!isAuthor)
                TextButton.icon(
                  onPressed: () => _write(context, ref, isVersion: true),
                  icon: const Icon(Icons.record_voice_over_outlined, size: 18),
                  label: const Text('Ma version'),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _write(BuildContext context, WidgetRef ref, {required bool isVersion}) async {
    final author = library.person(answer.userId);
    final values = await showBookTextInput(
      context,
      title: isVersion ? 'Ma version du souvenir' : 'Un petit mot',
      message: isVersion
          ? 'Toi aussi tu te souviens de ce moment ? Raconte-le à ta façon, sous la page de ${author.displayName}.'
          : 'Il sera collé sous la page, visible par ceux qui peuvent la lire.',
      fields: [BookField(label: isVersion ? 'Moi, je me souviens que…' : 'Ton mot')],
      confirmLabel: 'Coller sous la page',
    );
    final text = values?.first.trim() ?? '';
    if (text.isEmpty) return;
    await runBookAction(() async {
      await ref.read(bookActionsProvider).addComment(answer.id, text, isVersion: isVersion);
      return isVersion ? 'Ta version est sous la page.' : 'Petit mot collé.';
    });
  }
}

class _ReactionChip extends StatelessWidget {
  const _ReactionChip({required this.kind, required this.count, required this.selected, required this.onTap});

  final ReactionKind kind;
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
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            child: Text(count == 0 ? kind.emoji : '${kind.emoji} $count', style: const TextStyle(fontSize: 15)),
          ),
        ),
      ),
    );
  }
}

/// Un petit mot, façon post-it, ou « sa version » du souvenir.
class _CommentNote extends ConsumerWidget {
  const _CommentNote({required this.comment, required this.library, required this.canDelete});

  final PageComment comment;
  final Library library;
  final bool canDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final author = library.person(comment.userId);
    final isMine = comment.userId == library.me.id;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Transform.rotate(
        angle: comment.isVersion ? 0 : (comment.id.isEven ? -0.012 : 0.012),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 4, 8),
          decoration: BoxDecoration(
            color: comment.isVersion ? BookColors.paperLight : const Color(0xFFFFF4B8),
            border: comment.isVersion ? Border(left: BorderSide(color: BookColors.leather.withValues(alpha: 0.6), width: 3)) : null,
            boxShadow: comment.isVersion ? null : const [BoxShadow(color: Color(0x22000000), blurRadius: 3, offset: Offset(1, 2))],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PersonAvatar(person: author, size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      comment.isVersion ? 'La version de ${author.displayName}' : author.displayName,
                      style: BookText.label(size: 11, color: BookColors.inkSoft),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      comment.text,
                      style: comment.isVersion ? BookText.prose(size: 15.5) : BookText.hand(size: 20, color: BookColors.ink),
                    ),
                    Text(relativeFrenchDate(comment.createdAt), style: BookText.caption(size: 12)),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert_rounded, size: 18, color: BookColors.inkFaint),
                onSelected: (choice) async {
                  if (choice == 'delete') {
                    await runBookAction(() async {
                      await ref.read(bookActionsProvider).deleteComment(comment.id);
                      return 'Mot retiré.';
                    });
                  } else if (choice == 'report') {
                    final values = await showBookTextInput(
                      context,
                      title: 'Signaler ce mot',
                      message: 'L\'équipe sera prévenue. Dis-nous en deux mots ce qui ne va pas.',
                      fields: const [BookField(label: 'Raison', optional: true)],
                      confirmLabel: 'Signaler',
                    );
                    if (values == null) return;
                    await runBookAction(() async {
                      await ref.read(apiProvider).report(commentId: comment.id, text: comment.text, reason: values.first);
                      return 'Merci, c\'est signalé.';
                    });
                  } else if (choice == 'copy') {
                    await Clipboard.setData(ClipboardData(text: comment.text));
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(value: 'copy', child: Text('Copier')),
                  if (canDelete) const PopupMenuItem(value: 'delete', child: Text('Retirer')),
                  if (!isMine) const PopupMenuItem(value: 'report', child: Text('Signaler')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Anciennes versions d'une page : relire, et revenir à l'une d'elles.
Future<void> showVersions(BuildContext context, WidgetRef ref, Answer answer) async {
  final List<AnswerVersion> versions;
  try {
    versions = await ref.read(apiProvider).getVersions(answer.id);
  } catch (e) {
    showBookToast(describeError(e), error: true);
    return;
  }
  if (!context.mounted) return;
  if (versions.isEmpty) {
    showBookToast('Pas encore d\'ancienne version : elles apparaissent quand tu réécris la page.');
    return;
  }
  final chosen = await showModalBottomSheet<AnswerVersion>(
    context: context,
    backgroundColor: BookColors.paperLight,
    isScrollControlled: true,
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 24),
        children: [
          Text('Versions précédentes', style: BookText.heading(size: 21)),
          const SizedBox(height: 4),
          Text('Les 10 dernières versions sont gardées.', style: BookText.caption(size: 13.5)),
          for (final v in versions) ...[
            const Divider(height: 28),
            Text(formatFrenchDate(v.createdAt), style: BookText.label(size: 11, color: BookColors.leather)),
            const SizedBox(height: 6),
            Text(v.text, style: BookText.prose(size: 15), maxLines: 8, overflow: TextOverflow.ellipsis),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => Navigator.pop(context, v),
                icon: const Icon(Icons.restore_rounded, size: 18),
                label: const Text('Revenir à cette version'),
              ),
            ),
          ],
        ],
      ),
    ),
  );
  if (chosen == null) return;
  await runBookAction(() async {
    await ref.read(bookActionsProvider).restoreVersion(answer.id, chosen.text);
    return 'Page revenue à la version du ${formatFrenchDate(chosen.createdAt)}.';
  });
}

/// Affiche les fichiers d'une page à partir du cache social.
class AnswerMedia extends ConsumerWidget {
  const AnswerMedia({super.key, required this.answerId});

  final int answerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(socialProvider).valueOrNull?.mediaOf(answerId) ?? const [];
    return PageMedia(items: items);
  }
}
